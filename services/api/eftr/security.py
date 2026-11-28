import hashlib
import secrets
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException
from pwdlib import PasswordHash
from sqlalchemy import case, select

from .models import LoginAttempt, LoginSession, ProfilePhoto, User, timestamp

passwords = PasswordHash.recommended()
dummy_hash = passwords.hash(secrets.token_urlsafe(32))


def digest(value: str) -> str:
    return hashlib.sha256(value.encode()).hexdigest()


def expires(hours: int = 12) -> str:
    return (datetime.now(timezone.utc) + timedelta(hours=hours)).isoformat()


def public_user(user: User, db) -> dict:
    result = {name: getattr(user, name) for name in ("id", "email", "name", "role", "avatar", "height_cm")}
    photo = db.get(ProfilePhoto, user.id)
    result["photo_version"] = photo.updated_at if photo else None
    return result


def new_session(db, user):
    token = secrets.token_urlsafe(32)
    end = expires()
    db.add(LoginSession(token_hash=digest(token), user_id=user.id, expires_at=end))
    return {"token": token, "expires_at": end, "user": public_user(user, db)}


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
    cutoff = (now - timedelta(minutes=15)).isoformat()
    dialect = db.bind.dialect.name
    if dialect == "sqlite":
        from sqlalchemy.dialects.sqlite import insert
    elif dialect == "postgresql":
        from sqlalchemy.dialects.postgresql import insert
    else:
        raise RuntimeError("Desteklenmeyen kimlik veritabanı.")
    limited = False
    for key, limit in zip(keys, (8, 60)):
        expired = LoginAttempt.window_start <= cutoff
        statement = insert(LoginAttempt).values(key=key, count=1, window_start=now.isoformat()).on_conflict_do_update(
            index_elements=[LoginAttempt.key], set_={
                "count": case((expired, 1), else_=LoginAttempt.count + 1),
                "window_start": case((expired, now.isoformat()), else_=LoginAttempt.window_start),
            },
        ).returning(LoginAttempt.count)
        limited = db.scalar(statement) > limit or limited
    db.commit()
    if limited:
        raise HTTPException(429, "Çok fazla deneme yapıldı. 15 dakika sonra tekrar deneyin.")
    user = db.scalar(select(User).where(User.email == email))
    valid = passwords.verify(password, user.password_hash if user else dummy_hash)
    if not valid or not user:
        raise HTTPException(401, "E-posta veya parola hatalı.")
    db.get(LoginAttempt, keys[0]).count = 0
    return user
