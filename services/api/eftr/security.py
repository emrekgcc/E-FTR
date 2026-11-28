import hashlib
import secrets
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException
from pwdlib import PasswordHash
from sqlalchemy import select

from .models import LoginAttempt, LoginSession, User, timestamp

passwords = PasswordHash.recommended()
dummy_hash = passwords.hash(secrets.token_urlsafe(32))


def digest(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()


def expires(hours: int = 12) -> str:
    return (datetime.now(timezone.utc) + timedelta(hours=hours)).isoformat()


def public_user(user: User) -> dict:
    return {name: getattr(user, name) for name in ("id", "email", "name", "role", "avatar", "height_cm")}


def new_session(db, user):
    token = secrets.token_urlsafe(32)
    end = expires()
    db.add(LoginSession(token_hash=digest(token), user_id=user.id, expires_at=end))
    return {"token": token, "expires_at": end, "user": public_user(user)}


def authenticate(db, authorization: str | None):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "Oturum açmanız gerekiyor.")
    session = db.get(LoginSession, digest(authorization[7:]))
    if not session or session.expires_at <= timestamp():
        raise HTTPException(401, "Oturum sona erdi. Yeniden giriş yapın.")
    return db.get(User, session.user_id)


def check_login(db, email: str, password: str, ip: str):
    now = datetime.now(timezone.utc)
    # Hem hesap hem kaynak bazında; saldırıda e-posta değiştirmek sınırsız deneme sağlamaz.
    keys = [digest(f"email:{email}"), digest(f"ip:{ip}")]
    attempts = []
    for key, limit in zip(keys, (8, 60)):
        row = db.get(LoginAttempt, key)
        if row and (now - datetime.fromisoformat(row.window_start)).total_seconds() >= 900:
            row.count, row.window_start = 0, now.isoformat()
        if row and row.count >= limit:
            raise HTTPException(429, "Çok fazla deneme yapıldı. 15 dakika sonra tekrar deneyin.")
        if not row:
            row = LoginAttempt(key=key, count=0, window_start=now.isoformat())
            db.add(row)
        attempts.append(row)
    user = db.scalar(select(User).where(User.email == email))
    valid = passwords.verify(password, user.password_hash if user else dummy_hash)
    if not valid or not user:
        for row in attempts:
            row.count += 1
        db.commit()
        raise HTTPException(401, "E-posta veya parola hatalı.")
    attempts[0].count = 0
    return user
