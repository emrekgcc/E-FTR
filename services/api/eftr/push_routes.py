import os
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request
from pydantic import Field
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from . import models as m, schemas as s
from .security import digest, insert_for


def push_enabled():
    value = os.environ.get("EFTR_PUSH_ENABLED", "0")
    if value not in ("0", "1"):
        raise RuntimeError("EFTR_PUSH_ENABLED değeri 0 veya 1 olmalı.")
    return value == "1"


class Registration(s.Input):
    installation_id: str = Field(min_length=20, max_length=1024, pattern=r"^[!-~]+$")


def enqueue_message(db, care, message, sender):
    recipient = care.patient_id if sender.id == care.expert_id else care.expert_id
    tokens = db.scalars(select(m.PushDevice.token_hash).join(m.LoginSession).where(
        m.LoginSession.user_id == recipient,
        m.LoginSession.expires_at > m.timestamp(),
    ).with_for_update(of=m.PushDevice, read=True, key_share=True)).all()
    db.add_all(m.PushDelivery(message_id=message.id, token_hash=token) for token in tokens)


def push_routes(database, current_user, enabled):
    router = APIRouter(prefix="/v1/push-device")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]

    def session_hash(request):
        return digest(request.headers["authorization"][7:])

    @router.get("")
    def status(request: Request, user: User, db: Db):
        token_hash = session_hash(request)
        device = db.get(m.SessionDevice, token_hash)
        available = enabled and device is not None and device.platform in ("android", "ios")
        return {"available": available, "registered": available and db.get(m.PushDevice, token_hash) is not None}

    @router.put("")
    def register(data: Registration, request: Request, user: User, db: Db):
        token_hash = session_hash(request)
        device = db.get(m.SessionDevice, token_hash)
        if not enabled or device is None or device.platform not in ("android", "ios"):
            raise HTTPException(403, "Bu oturumda telefon bildirimleri kullanılamıyor.")
        # A Firebase installation belongs to only one current login session.
        db.execute(delete(m.PushDevice).where(
            m.PushDevice.installation_id == data.installation_id, m.PushDevice.token_hash != token_hash,
        ))
        statement = insert_for(db)(m.PushDevice).values(
            token_hash=token_hash, installation_id=data.installation_id,
        ).on_conflict_do_update(
            index_elements=[m.PushDevice.token_hash],
            set_={"installation_id": data.installation_id},
        )
        try:
            db.execute(statement)
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Cihaz kaydı değişti. Tekrar deneyin.") from None
        return {"ok": True}

    @router.delete("")
    def unregister(request: Request, user: User, db: Db):
        db.execute(delete(m.PushDevice).where(m.PushDevice.token_hash == session_hash(request)))
        db.commit()
        return {"ok": True}

    return router
