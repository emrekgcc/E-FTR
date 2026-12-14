import logging
import os
import secrets
import smtplib
import ssl
from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Request
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from . import models as m, schemas as s
from .security import count_attempts, digest, insert_for, passwords, public_user

logger = logging.getLogger(__name__)


def configured_sender():
    host = os.environ.get("EFTR_SMTP_HOST")
    sender = os.environ.get("EFTR_SMTP_FROM")
    if not host and not sender:
        return None
    user = os.environ.get("EFTR_SMTP_USER")
    password = os.environ.get("EFTR_SMTP_PASSWORD")
    if not host or not sender or bool(user) != bool(password):
        raise RuntimeError("E-FTR SMTP adresi, göndereni ve varsa giriş bilgileri birlikte tanımlanmalı.")
    port = int(os.environ.get("EFTR_SMTP_PORT", "465"))
    context = ssl.create_default_context()

    def send(recipient: str, subject: str, body: str):
        message = EmailMessage()
        message["From"] = sender
        message["To"] = recipient
        message["Subject"] = subject
        message.set_content(body)
        with smtplib.SMTP_SSL(host, port, context=context, timeout=10) as smtp:
            if user:
                smtp.login(user, password)
            smtp.send_message(message)

    return send


def deliver(send, recipient, subject, body):
    try:
        send(recipient, subject, body)
    except (OSError, ValueError):
        # Sunucu yanıtı adres veya ileti içeriği barındırabilir.
        logger.warning("E-FTR hesap e-postası gönderilemedi.")


def issue_code(sessions, send, email, purpose):
    with sessions() as db:
        account = db.scalar(select(m.User).where(m.User.email == email))
        if not account:
            return
        verified = db.get(m.EmailVerification, account.id)
        if purpose == "verify" and verified and verified.email == email:
            return

        code = secrets.token_urlsafe(24)
        deadline = (datetime.now(timezone.utc) + timedelta(minutes=20)).isoformat()
        values = {"code_hash": digest(code), "expires_at": deadline}
        statement = insert_for(db)(m.AccountEmailCode).values(user_id=account.id, purpose=purpose, **values)
        db.execute(statement.on_conflict_do_update(
            index_elements=[m.AccountEmailCode.user_id, m.AccountEmailCode.purpose], set_=values,
        ))
        db.commit()

    action = "parola sıfırlama" if purpose == "reset" else "e-posta doğrulama"
    deliver(send, email, f"E-FTR {action} kodu",
            f"E-FTR {action} kodunuz:\n\n{code}\n\n"
            "Kod 20 dakika geçerlidir. Bu isteği siz yapmadıysanız bu iletiyi yok sayabilirsiniz.")


def consume_code(db, code, purpose, user_id=None):
    conditions = [
        m.AccountEmailCode.purpose == purpose,
        m.AccountEmailCode.code_hash == digest(code),
        m.AccountEmailCode.expires_at > m.timestamp(),
    ]
    if user_id is not None:
        conditions.append(m.AccountEmailCode.user_id == user_id)
    owner = db.scalar(delete(m.AccountEmailCode).where(*conditions).returning(m.AccountEmailCode.user_id))
    if not owner:
        raise HTTPException(400, "Kod geçersiz veya süresi dolmuş. Yeni kod isteyin.")
    return owner


def mark_verified(db, account):
    values = {"email": account.email, "verified_at": m.timestamp()}
    statement = insert_for(db)(m.EmailVerification).values(user_id=account.id, **values)
    db.execute(statement.on_conflict_do_update(index_elements=[m.EmailVerification.user_id], set_=values))


def account_email_routes(database, sessions, current_user, send):
    router = APIRouter(prefix="/v1/auth")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]

    def rate_limit(db, request, action, email=None):
        host = request.client.host if request.client else "local"
        keys = [digest(f"account-email:{action}:ip:{host}")]
        limits = [25]
        if email is not None:
            keys.insert(0, digest(f"account-email:{action}:email:{email}"))
            limits.insert(0, 4)
        if count_attempts(db, keys, limits):
            raise HTTPException(429, "Çok fazla deneme yapıldı. 15 dakika sonra tekrar deneyin.")

    def queue_code(db, request, tasks, email, purpose):
        if send is None:
            raise HTTPException(503, "Bu sunucuda hesap e-postası henüz yapılandırılmadı.")
        rate_limit(db, request, f"issue-{purpose}", email)
        tasks.add_task(issue_code, sessions, send, email, purpose)
        return {"ok": True}

    @router.get("/email-actions")
    def available():
        return {"available": send is not None}

    @router.post("/password-reset/request", status_code=202)
    def request_reset(data: s.AccountEmail, request: Request, tasks: BackgroundTasks, db: Db):
        return queue_code(db, request, tasks, str(data.email).lower(), "reset")

    @router.post("/password-reset/confirm")
    def reset(data: s.PasswordReset, request: Request, tasks: BackgroundTasks, db: Db):
        rate_limit(db, request, "confirm-reset")
        owner = consume_code(db, data.code, "reset")
        account = db.get(m.User, owner)
        account.password_hash = passwords.hash(data.password)
        db.flush()
        db.execute(delete(m.LoginSession).where(m.LoginSession.user_id == owner))
        db.execute(delete(m.AccountEmailCode).where(m.AccountEmailCode.user_id == owner))
        mark_verified(db, account)
        db.add(m.AuditEntry(actor_id=owner, entity_id=owner, action="account.password_reset"))
        db.commit()
        if send is not None:
            tasks.add_task(deliver, send, account.email, "E-FTR parolanız değiştirildi",
                           "E-FTR parolanız değiştirildi ve önceki oturumlar kapatıldı.")
        return {"ok": True}

    @router.post("/email-verification/request", status_code=202)
    def request_verification(request: Request, tasks: BackgroundTasks, user: User, db: Db):
        return queue_code(db, request, tasks, user.email, "verify")

    @router.post("/email-verification/confirm")
    def verify(data: s.EmailCode, request: Request, user: User, db: Db):
        rate_limit(db, request, "confirm-verify", user.email)
        consume_code(db, data.code, "verify", user.id)
        mark_verified(db, user)
        db.add(m.AuditEntry(actor_id=user.id, entity_id=user.id, action="account.email_verified"))
        db.commit()
        return public_user(user, db)

    return router
