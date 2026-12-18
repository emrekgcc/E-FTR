"""Deliver generic message notifications from the transactional queue."""
import logging
import os
import re
import time
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime

from sqlalchemy import delete, or_, select, update
from sqlalchemy.exc import SQLAlchemyError

from . import models as m
from .access import is_clinic_expert
from .database import create_database
from .deployment import require_postgres
from .schema import prepare_schema

logger = logging.getLogger(__name__)
MAX_ATTEMPTS = 6


def available(now):
    delivery = m.PushDelivery
    return (delivery.attempts < MAX_ATTEMPTS, delivery.available_at <= now,
            or_(delivery.lease_until.is_(None), delivery.lease_until <= now))


def claim(sessions):
    now = m.timestamp()
    lease = (datetime.now(timezone.utc) + timedelta(minutes=2)).isoformat()
    delivery = m.PushDelivery
    with sessions() as db:
        identifier = db.scalar(select(delivery.id).where(*available(now))
                               .order_by(delivery.available_at, delivery.id).limit(1))
        if identifier is None:
            return None
        changed = db.execute(update(delivery).where(
            delivery.id == identifier, *available(now),
        ).values(lease_until=lease, attempts=delivery.attempts + 1)).rowcount
        db.commit()
        return (identifier, lease) if changed else None


def eligible_installation(db, delivery):
    device = db.get(m.PushDevice, delivery.token_hash)
    session = db.get(m.LoginSession, delivery.token_hash)
    message = db.get(m.Message, delivery.message_id)
    if not device or not session or session.expires_at <= m.timestamp() or not message:
        return None
    care = db.get(m.CareRelationship, message.relationship_id)
    if not care or care.status != "approved":
        return None
    clinic = db.get(m.Clinic, care.clinic_id)
    expert = db.get(m.User, care.expert_id)
    if not clinic or clinic.specialty != "physiotherapy" or not is_clinic_expert(db, expert, clinic):
        return None
    if message.sender_id == care.patient_id:
        recipient = care.expert_id
        seen_at = care.expert_seen_at
    elif message.sender_id == care.expert_id:
        recipient = care.patient_id
        seen_at = care.patient_seen_at
    else:
        return None
    return device.installation_id if recipient == session.user_id and message.created_at > seen_at else None


def deliver_one(sessions, send):
    claimed = claim(sessions)
    if not claimed:
        return False
    identifier, lease = claimed
    with sessions() as db:
        delivery = db.get(m.PushDelivery, identifier)
        if not delivery or delivery.lease_until != lease:
            return True
        installation_id = eligible_installation(db, delivery)

    result, retry_after = "discard", 0
    if installation_id:
        try:
            result, retry_after = send(installation_id)
        except Exception:
            # Provider exceptions may contain the registration token.
            logger.warning("E-FTR bildirim sağlayıcısı yanıt vermedi.")
            result = "retry"

    with sessions() as db:
        delivery = db.scalar(select(m.PushDelivery).where(
            m.PushDelivery.id == identifier, m.PushDelivery.lease_until == lease,
        ).with_for_update())
        if not delivery:
            return True
        if result == "unregistered":
            removed = db.execute(delete(m.PushDevice).where(
                m.PushDevice.token_hash == delivery.token_hash,
                m.PushDevice.installation_id == installation_id,
            )).rowcount
            if removed:
                db.commit()
                return True
            # The device refreshed its token while this notification was sent.
            result = "retry"
        if result == "retry" and delivery.attempts < MAX_ATTEMPTS:
            delay = max(retry_after, min(900, 60 * 2 ** (delivery.attempts - 1)))
            delivery.available_at = (datetime.now(timezone.utc) + timedelta(seconds=delay)).isoformat()
            delivery.lease_until = None
        else:
            if result == "retry":
                logger.warning("E-FTR bildirimi yeniden deneme sınırına ulaştı.")
            db.delete(delivery)
        db.commit()
    return True


def fcm_sender(project_id, client):
    if not re.fullmatch(r"[a-z0-9-]+", project_id):
        raise ValueError("FCM proje kimliği geçersiz.")
    url = f"https://fcm.googleapis.com/v1/projects/{project_id}/messages:send"

    def send(installation_id):
        response = client.post(url, json={"message": {
            "fid": installation_id,
            "notification": {"title": "E-FTR", "body": "Yeni mesajınız var."},
            "android": {"collapse_key": "eftr-messages", "priority": "HIGH", "ttl": "900s", "notification": {
                "tag": "eftr-messages", "visibility": "PRIVATE", "sound": "default",
            }},
            "apns": {
                "headers": {"apns-collapse-id": "eftr-messages",
                            "apns-expiration": str(int(time.time()) + 900),
                            "apns-priority": "10", "apns-push-type": "alert"},
                "payload": {"aps": {"sound": "default"}},
            },
        }}, timeout=15, max_allowed_time=60, allow_redirects=False)
        if 200 <= response.status_code < 300:
            return "sent", 0
        try:
            details = response.json().get("error", {}).get("details", [])
        except ValueError:
            details = []
        if any(item.get("@type") == "type.googleapis.com/google.firebase.fcm.v1.FcmError"
               and item.get("errorCode") == "UNREGISTERED" for item in details if isinstance(item, dict)):
            return "unregistered", 0
        logger.warning("E-FTR bildirimi sağlayıcıdan başarı yanıtı alamadı (HTTP %s).", response.status_code)
        return "retry", retry_delay(response.headers.get("Retry-After"))

    return send


def retry_delay(header):
    if not header:
        return 0
    try:
        return max(0, int(header))
    except ValueError:
        try:
            deadline = parsedate_to_datetime(header)
            if deadline.tzinfo is None:
                deadline = deadline.replace(tzinfo=timezone.utc)
            return max(0, int((deadline - datetime.now(timezone.utc)).total_seconds()))
        except (TypeError, ValueError, OverflowError):
            return 0


def prune_expired_devices(sessions):
    with sessions() as db:
        db.execute(delete(m.PushDelivery).where(
            m.PushDelivery.attempts >= MAX_ATTEMPTS,
            or_(m.PushDelivery.lease_until.is_(None), m.PushDelivery.lease_until <= m.timestamp()),
        ))
        db.execute(delete(m.PushDevice).where(m.PushDevice.token_hash.in_(
            select(m.LoginSession.token_hash).where(m.LoginSession.expires_at <= m.timestamp()),
        )))
        db.commit()


def main():
    import google.auth
    from google.auth.transport.requests import AuthorizedSession

    project_id = os.environ.get("EFTR_FCM_PROJECT", "")
    if not project_id:
        raise SystemExit("EFTR_FCM_PROJECT ayarı gerekli.")
    require_postgres()
    credentials, _ = google.auth.default(scopes=["https://www.googleapis.com/auth/firebase.messaging"])
    engine, sessions = create_database()
    try:
        prepare_schema(engine)
        with AuthorizedSession(credentials, max_refresh_attempts=1, refresh_timeout=15) as client:
            send = fcm_sender(project_id, client)
            next_cleanup = 0
            while True:
                try:
                    if time.monotonic() >= next_cleanup:
                        prune_expired_devices(sessions)
                        next_cleanup = time.monotonic() + 60
                    if not deliver_one(sessions, send):
                        time.sleep(1)
                except SQLAlchemyError:
                    logger.warning("E-FTR bildirim kuyruğuna ulaşılamadı. Tekrar denenecek.")
                    time.sleep(5)
    finally:
        engine.dispose()


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    main()
