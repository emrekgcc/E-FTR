from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from . import models as m
from .security import digest


def session_id(token_hash):
    return digest(f"session:{token_hash}")


def session_routes(database, current_user):
    router = APIRouter(prefix="/v1/auth/sessions")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]

    @router.get("")
    def sessions(request: Request, user: User, db: Db):
        current = digest(request.headers["authorization"][7:])
        rows = db.execute(select(m.LoginSession, m.SessionDevice).outerjoin(
            m.SessionDevice, m.SessionDevice.token_hash == m.LoginSession.token_hash,
        ).where(
            m.LoginSession.user_id == user.id, m.LoginSession.expires_at > m.timestamp(),
        ).order_by(m.LoginSession.expires_at.desc()))
        return [{
            "id": session_id(session.token_hash),
            "current": session.token_hash == current,
            "platform": device.platform if device else "unknown",
            "created_at": device.created_at if device else None,
            "expires_at": session.expires_at,
        } for session, device in rows]

    @router.delete("/others")
    def revoke_others(request: Request, user: User, db: Db):
        current = digest(request.headers["authorization"][7:])
        revoked = db.execute(delete(m.LoginSession).where(
            m.LoginSession.user_id == user.id,
            m.LoginSession.token_hash != current,
        )).rowcount
        if revoked:
            db.add(m.AuditEntry(actor_id=user.id, entity_id=user.id, action="account.sessions_revoked"))
        db.commit()
        return {"ok": True}

    @router.delete("/{other_id}")
    def revoke_session(other_id: str, request: Request, user: User, db: Db):
        current = digest(request.headers["authorization"][7:])
        if session_id(current) == other_id:
            raise HTTPException(409, "Bu oturumu kapatmak için Çıkış yap seçeneğini kullanın.")
        hashes = db.scalars(select(m.LoginSession.token_hash).where(
            m.LoginSession.user_id == user.id, m.LoginSession.expires_at > m.timestamp(),
        ))
        target = next((token_hash for token_hash in hashes if session_id(token_hash) == other_id), None)
        if target is None:
            raise HTTPException(404, "Oturum bulunamadı.")
        revoked = db.execute(delete(m.LoginSession).where(
            m.LoginSession.user_id == user.id, m.LoginSession.token_hash == target,
        )).rowcount
        if revoked:
            db.add(m.AuditEntry(actor_id=user.id, entity_id=user.id, action="account.session_revoked"))
        db.commit()
        return {"ok": True}

    return router
