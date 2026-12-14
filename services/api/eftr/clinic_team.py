import secrets
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request
from pydantic import Field
from sqlalchemy import delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from . import models as m, schemas as s
from .access import clinic_for_expert, is_clinic_expert
from .clinic_membership import lock_member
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


class AcceptTeamInvite(s.Input):
    invitation: str = Field(min_length=20, max_length=200)


class RevokeTeamInvite(s.TeamInvite):
    expires_at: str = Field(min_length=1, max_length=40)


def team_routes(database, current_user, mutation):
    router = APIRouter(prefix="/v1/clinics")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias="Idempotency-Key")]

    @router.get("/{clinic_id}/team")
    def team(clinic_id: str, user: User, db: Db):
        team_clinic(db, user, clinic_id, owner_only=True)
        members = db.scalars(select(m.User).join(
            m.ClinicMember, m.ClinicMember.expert_id == m.User.id,
        ).where(m.ClinicMember.clinic_id == clinic_id).order_by(m.User.name)).all()
        return [{"id": member.id, "name": member.name, "email": member.email} for member in members]

    @router.get("/{clinic_id}/team/invitations")
    def pending_invites(clinic_id: str, user: User, db: Db):
        team_clinic(db, user, clinic_id, owner_only=True)
        rows = db.scalars(select(m.ClinicTeamInvitation).where(
            m.ClinicTeamInvitation.clinic_id == clinic_id,
            m.ClinicTeamInvitation.expires_at > m.timestamp(),
        ).order_by(m.ClinicTeamInvitation.expires_at.desc(), m.ClinicTeamInvitation.email))
        return [{"email": row.email, "expires_at": row.expires_at} for row in rows]

    @router.post("/{clinic_id}/team/invitations/revoke")
    def revoke(clinic_id: str, data: RevokeTeamInvite, request: Request,
               user: User, db: Db, idempotency_key: Key = None):
        team_clinic(db, user, clinic_id, owner_only=True)

        def save():
            removed = db.execute(delete(m.ClinicTeamInvitation).where(
                m.ClinicTeamInvitation.clinic_id == clinic_id,
                m.ClinicTeamInvitation.email == str(data.email).lower(),
                m.ClinicTeamInvitation.expires_at == data.expires_at,
                m.ClinicTeamInvitation.expires_at > m.timestamp(),
            )).rowcount
            if not removed:
                raise HTTPException(409, "Davet değişti, kullanıldı veya süresi doldu. Listeyi yenileyin.")
            db.add(m.AuditEntry(actor_id=user.id, entity_id=clinic_id, action="clinic.team_invite_revoked"))
            return {"ok": True}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @router.post("/{clinic_id}/team/invitations", status_code=201)
    def invite(clinic_id: str, data: s.TeamInvite, user: User, db: Db):
        clinic = team_clinic(db, user, clinic_id, owner_only=True)
        email = str(data.email).lower()
        invited = db.scalar(select(m.User).where(m.User.email == email))
        if invited and is_clinic_expert(db, invited, clinic):
            raise HTTPException(409, "Bu uzman zaten klinik ekibinde.")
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

    @router.post("/team/accept")
    def accept(data: AcceptTeamInvite, request: Request, user: User, db: Db, idempotency_key: Key = None):
        if user.role != "expert":
            raise HTTPException(403, "Klinik ekip daveti uzman hesabıyla kabul edilir.")

        def save():
            clinic_id = claim_invitation(db, user.email, digest(data.invitation))
            clinic = db.get(m.Clinic, clinic_id)
            if not clinic or clinic.specialty != "physiotherapy" or not clinic.owner_id:
                raise HTTPException(400, "Davet geçersiz veya süresi dolmuş.")
            if is_clinic_expert(db, user, clinic):
                raise HTTPException(409, "Zaten bu klinik ekibindesiniz.")
            db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=user.id))
            db.add(m.AuditEntry(actor_id=user.id, entity_id=clinic_id, action="clinic.team_joined"))
            return {"id": clinic_id, "name": clinic.name}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @router.post("/{clinic_id}/join-code")
    def rotate_code(clinic_id: str, user: User, db: Db):
        clinic = team_clinic(db, user, clinic_id)
        code = secrets.token_hex(8).upper()
        if clinic.owner_id == user.id:
            clinic.invite_hash = digest(code)
        else:
            if not lock_member(db, clinic_id, user.id):
                raise HTTPException(404, "Klinik üyeliği bulunamadı.")
            code = f"UZ-{code}"
            member = db.get(m.ClinicMember, (clinic_id, user.id))
            member.join_code_hash = digest(code)
        db.add(m.AuditEntry(actor_id=user.id, entity_id=clinic_id, action="clinic.join_code_rotated"))
        db.commit()
        return {"code": code}

    return router
