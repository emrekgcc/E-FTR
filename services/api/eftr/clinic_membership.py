from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request
from pydantic import Field
from sqlalchemy import delete, select, update
from sqlalchemy.orm import Session

from . import models as m, schemas as s


def lock_member(db, clinic_id, expert_id, *, code_hash=None):
    member = m.ClinicMember
    filters = [member.clinic_id == clinic_id, member.expert_id == expert_id]
    if code_hash is not None:
        filters.append(member.join_code_hash == code_hash)
    # The no-op write serializes membership changes on SQLite and PostgreSQL.
    return db.execute(update(member).where(*filters).values(
        join_code_hash=member.join_code_hash,
    )).rowcount == 1


class DepartureInput(s.Input):
    expert_id: str = Field(min_length=1, max_length=36)
    reason: str = Field(min_length=3, max_length=1000)


def membership_routes(database, current_user, mutation):
    router = APIRouter(prefix="/v1/clinics")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias="Idempotency-Key")]

    @router.post("/{clinic_id}/team/remove")
    def remove_member(clinic_id: str, data: DepartureInput, request: Request,
                      user: User, db: Db, idempotency_key: Key = None):
        clinic = db.get(m.Clinic, clinic_id)
        if (not clinic or clinic.specialty != "physiotherapy" or user.role != "expert"
                or user.id not in (clinic.owner_id, data.expert_id)):
            raise HTTPException(404, "Klinik üyeliği bulunamadı.")

        def save():
            if data.expert_id == clinic.owner_id:
                raise HTTPException(409, "Klinik sahibi bu işlemle ekipten ayrılamaz.")
            if not lock_member(db, clinic_id, data.expert_id):
                raise HTTPException(404, "Klinik üyeliği bulunamadı.")
            care = m.CareRelationship
            assigned = db.scalar(select(care.id).where(
                care.clinic_id == clinic_id, care.expert_id == data.expert_id,
                care.status != "rejected",
            ).limit(1))
            if assigned:
                raise HTTPException(409, "Bu uzmana bağlı takip veya katılım isteği var. Önce kayıtların sorumlusunu belirleyin.")
            transfer = m.CareTransfer
            clinic_care = select(care.id).where(care.clinic_id == clinic_id)
            pending = db.scalars(select(transfer.id).where(
                transfer.relationship_id.in_(clinic_care),
                transfer.target_id == data.expert_id, transfer.open_slot == 1,
            )).all()
            for transfer_id in pending:
                cancelled = db.execute(update(transfer).where(
                    transfer.id == transfer_id, transfer.open_slot == 1,
                ).values(status="cancelled", open_slot=None, resolved_at=m.timestamp(),
                         resolved_by=user.id)).rowcount
                if cancelled:
                    db.add(m.AuditEntry(actor_id=user.id, entity_id=transfer_id,
                                        action="transfer.cancelled"))
            db.execute(delete(m.ClinicMember).where(
                m.ClinicMember.clinic_id == clinic_id,
                m.ClinicMember.expert_id == data.expert_id,
            ))
            db.add(m.ClinicMemberDeparture(
                clinic_id=clinic_id, expert_id=data.expert_id,
                actor_id=user.id, reason=data.reason,
            ))
            db.add(m.AuditEntry(actor_id=user.id, entity_id=clinic_id, action="clinic.team_departure"))
            return {"ok": True}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    return router
