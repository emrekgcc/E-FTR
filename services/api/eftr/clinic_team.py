import secrets
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from . import models as m, schemas as s
from .access import clinic_for_expert
from .security import digest, expires


def team_clinic(db, user, clinic_id, *, owner_only=False):
    clinic = clinic_for_expert(db, user, clinic_id)
    if clinic.specialty != "physiotherapy" or (owner_only and clinic.owner_id != user.id):
        raise HTTPException(404, "Klinik ekibi bulunamadı.")
    return clinic


def claim_invitation(db, email, token_hash):
    invite = db.scalar(select(m.ClinicTeamInvitation).where(
        m.ClinicTeamInvitation.token_hash == token_hash,
        m.ClinicTeamInvitation.email == email,
        m.ClinicTeamInvitation.expires_at > m.timestamp(),
    ))
    if not invite:
        raise HTTPException(400, "Davet geçersiz veya süresi dolmuş.")
    clinic_id = invite.clinic_id
    claimed = db.execute(delete(m.ClinicTeamInvitation).where(
        m.ClinicTeamInvitation.token_hash == token_hash,
        m.ClinicTeamInvitation.expires_at > m.timestamp(),
    )).rowcount
    if not claimed:
        raise HTTPException(409, "Davet daha önce kullanıldı veya yenilendi.")
    return clinic_id


def team_routes(database, current_user):
    router = APIRouter(prefix="/v1/clinics/{clinic_id}")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]

    @router.get("/team")
    def team(clinic_id: str, user: User, db: Db):
        team_clinic(db, user, clinic_id, owner_only=True)
        members = db.scalars(select(m.User).join(
            m.ClinicMember, m.ClinicMember.expert_id == m.User.id,
        ).where(m.ClinicMember.clinic_id == clinic_id).order_by(m.User.name)).all()
        return [{"name": member.name, "email": member.email} for member in members]

    @router.post("/team/invitations", status_code=201)
    def invite(clinic_id: str, data: s.TeamInvite, user: User, db: Db):
        team_clinic(db, user, clinic_id, owner_only=True)
        email = str(data.email).lower()
        if db.scalar(select(m.User.id).where(m.User.email == email)):
            raise HTTPException(409, "Bu e-posta mevcut bir hesaba bağlı.")
        token = secrets.token_urlsafe(32)
        invitation = db.get(m.ClinicTeamInvitation, (clinic_id, email))
        if invitation is None:
            invitation = m.ClinicTeamInvitation(clinic_id=clinic_id, email=email)
            db.add(invitation)
        invitation.token_hash = digest(token)
        invitation.expires_at = expires(72)
        db.add(m.AuditEntry(actor_id=user.id, entity_id=clinic_id, action="clinic.team_invited"))
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Davet başka bir işlemde değişti. Tekrar deneyin.")
        return {"code": token, "expires_at": invitation.expires_at}

    @router.post("/join-code")
    def rotate_code(clinic_id: str, user: User, db: Db):
        clinic = team_clinic(db, user, clinic_id)
        code = secrets.token_hex(8).upper()
        if clinic.owner_id == user.id:
            clinic.invite_hash = digest(code)
        else:
            code = f"UZ-{code}"
            member = db.get(m.ClinicMember, (clinic_id, user.id))
            member.join_code_hash = digest(code)
        db.add(m.AuditEntry(actor_id=user.id, entity_id=clinic_id, action="clinic.join_code_rotated"))
        db.commit()
        return {"code": code}

    return router
