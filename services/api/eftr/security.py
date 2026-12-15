import hashlib
import secrets
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException
from pwdlib import PasswordHash
from sqlalchemy import case, select, update

from .models import EmailVerification, LoginAttempt, LoginSession, ProfilePhoto, SessionDevice, User, timestamp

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
    verified = db.get(EmailVerification, user.id)
    result["email_verified"] = bool(verified and verified.email == user.email)
    return result


def new_session(db, user, platform=None):
    token = secrets.token_urlsafe(32)
    token_hash = digest(token)
    end = expires()
    supported = {"android", "ios", "windows", "macos", "linux", "web"}
    device = platform if platform in supported else "unknown"
    db.add(LoginSession(token_hash=token_hash, user_id=user.id, expires_at=end))
    db.flush()
    db.add(SessionDevice(token_hash=token_hash, platform=device))
    return {"token": token, "expires_at": end, "user": public_user(user, db)}


def authenticate(db, authorization: str | None):
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "Oturum açmanız gerekiyor.")
    session = db.get(LoginSession, digest(authorization[7:]))
    if not session or session.expires_at <= timestamp():
        raise HTTPException(401, "Oturum sona erdi. Yeniden giriş yapın.")
    return db.get(User, session.user_id)


def insert_for(db):
    dialect = db.bind.dialect.name
    if dialect == "sqlite":
        from sqlalchemy.dialects.sqlite import insert
    elif dialect == "postgresql":
        from sqlalchemy.dialects.postgresql import insert
    else:
        raise RuntimeError("Desteklenmeyen kimlik veritabanı.")
    return insert


def count_attempts(db, keys, limits):
    now = datetime.now(timezone.utc)
    cutoff = (now - timedelta(minutes=15)).isoformat()
    insert = insert_for(db)
    limited = False
    for key, limit in zip(keys, limits, strict=True):
        expired = LoginAttempt.window_start <= cutoff
        statement = insert(LoginAttempt).values(key=key, count=1, window_start=now.isoformat()).on_conflict_do_update(
            index_elements=[LoginAttempt.key], set_={
                "count": case((expired, 1), else_=LoginAttempt.count + 1),
                "window_start": case((expired, now.isoformat()), else_=LoginAttempt.window_start),
            },
        ).returning(LoginAttempt.count)
        limited = db.scalar(statement) > limit or limited
    db.commit()
    return limited


def check_login(db, email: str, password: str, ip: str):
    keys = [digest(f"email:{email}"), digest(f"ip:{ip}")]
    limited = count_attempts(db, keys, (8, 60))
    if limited:
        raise HTTPException(429, "Çok fazla deneme yapıldı. 15 dakika sonra tekrar deneyin.")
    user = db.scalar(select(User).where(User.email == email))
    valid = passwords.verify(password, user.password_hash if user else dummy_hash)
    if not valid or not user:
        raise HTTPException(401, "E-posta veya parola hatalı.")
    unchanged = db.execute(update(User).where(
        User.id == user.id, User.password_hash == user.password_hash,
    ).values(password_hash=user.password_hash)).rowcount
    if not unchanged:
        raise HTTPException(401, "Parola değişti. Yeniden giriş yapın.")
    db.get(LoginAttempt, keys[0]).count = 0
    return user
