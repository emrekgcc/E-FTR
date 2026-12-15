from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Header, HTTPException, Request
from pydantic import Field
from sqlalchemy import case, or_, select, update
from sqlalchemy.orm import Session

from . import models as m, schemas as s
from .access import care_for_user, is_clinic_expert, lock_care
from .clinic_membership import lock_member


class TransferInput(s.Input):
    target_id: str = Field(min_length=1, max_length=36)


class TransferDecision(s.Input):
    decision: Literal["accept", "reject", "cancel"]


def close_transfer(db, row, user, status):
    row.status, row.open_slot = status, None
    row.resolved_at, row.resolved_by = m.timestamp(), user.id
    db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action=f"transfer.{status}"))


def cancel_pending_transfer(db, care, user):
    row = db.scalar(select(m.CareTransfer).where(
        m.CareTransfer.relationship_id == care.id, m.CareTransfer.open_slot == 1,
    ))
    if row:
        close_transfer(db, row, user, "cancelled")


def active_members(db, clinic):
    memberships = select(m.ClinicMember.expert_id).where(m.ClinicMember.clinic_id == clinic.id)
    return db.scalars(select(m.User).where(
        m.User.role == "expert",
        or_(m.User.id == clinic.owner_id, m.User.id.in_(memberships)),
    ).order_by(m.User.name)).all()


def lock_target(db, target, clinic):
    return bool(target and is_clinic_expert(db, target, clinic) and
                (clinic.owner_id == target.id or lock_member(db, clinic.id, target.id)))


def permitted_actions(transfer, care, user):
    if transfer.open_slot != 1 or care.status not in ("approved", "closed") or care.expert_id != transfer.source_id:
        return []
    if user.id == transfer.source_id:
        return ["cancel"]
    if user.id == care.patient_id:
        return ["accept", "reject"] if transfer.status == "pending_patient" else ["reject"]
    if user.id == transfer.target_id and transfer.status == "pending_expert":
        return ["accept", "reject"]
    return []


def transfer_routes(database, current_user, mutation):
    router = APIRouter(prefix="/v1")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias="Idempotency-Key")]

    def current_clinic(db, care, user):
        clinic = db.get(m.Clinic, care.clinic_id)
        if clinic.specialty != "physiotherapy" or not is_clinic_expert(db, user, clinic):
            raise HTTPException(404, "Klinik bulunamadı.")
        return clinic

    @router.get("/relationships/{care_id}/transfer-targets")
    def transfer_targets(care_id: str, user: User, db: Db):
        care = care_for_user(db, user, care_id, expert_only=True, allow_closed=True)
        clinic = current_clinic(db, care, user)
        return [{"id": member.id, "name": member.name} for member in active_members(db, clinic)
                if member.id != user.id]

    @router.post("/relationships/{care_id}/transfers", status_code=201)
    def request_transfer(care_id: str, data: TransferInput, request: Request,
                         user: User, db: Db, idempotency_key: Key = None):
        care = care_for_user(db, user, care_id, expert_only=True, allow_closed=True, write=True)
        clinic = current_clinic(db, care, user)

        def save():
            target = db.get(m.User, data.target_id)
            if not target or target.id == user.id or not lock_target(db, target, clinic):
                raise HTTPException(422, "Aynı klinikten etkin bir uzman seçin.")
            pending = db.scalar(select(m.CareTransfer.id).where(
                m.CareTransfer.relationship_id == care.id, m.CareTransfer.open_slot == 1,
            ))
            if pending:
                raise HTTPException(409, "Bu takipte bekleyen bir devir isteği var.")
            row = m.CareTransfer(id=m.identifier(), relationship_id=care.id,
                                 source_id=user.id, target_id=target.id,
                                 status="pending_patient", open_slot=1)
            db.add(row)
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action="transfer.requested"))
            return {"id": row.id, "status": row.status}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @router.get("/care-transfers")
    def transfers(user: User, db: Db):
        items = db.execute(select(m.CareTransfer, m.CareRelationship).join(
            m.CareRelationship, m.CareRelationship.id == m.CareTransfer.relationship_id,
        ).where(or_(
            m.CareRelationship.patient_id == user.id, m.CareTransfer.source_id == user.id,
            (m.CareTransfer.target_id == user.id) & m.CareTransfer.patient_accepted_at.is_not(None),
        )).order_by(case((m.CareTransfer.open_slot == 1, 0), else_=1),
                    m.CareTransfer.created_at.desc(), m.CareTransfer.id).limit(100))
        result = []
        for row, care in items:
            clinic = db.get(m.Clinic, care.clinic_id)
            if clinic.specialty != "physiotherapy" or (user.role == "expert" and not is_clinic_expert(db, user, clinic)):
                continue
            result.append({
                "id": row.id,
                "status": row.status,
                "care_closed": care.status == "closed",
                "clinic_name": clinic.name,
                "source_name": db.get(m.User, row.source_id).name,
                "target_name": db.get(m.User, row.target_id).name,
                "patient_name": (db.get(m.User, care.patient_id).name
                                 if user.id in (care.expert_id, care.patient_id) else None),
                "created_at": row.created_at,
                "patient_accepted_at": row.patient_accepted_at,
                "resolved_at": row.resolved_at,
                "actions": permitted_actions(row, care, user),
            })
        return result

    @router.post("/care-transfers/{transfer_id}/decision")
    def decide(transfer_id: str, data: TransferDecision, request: Request,
               user: User, db: Db, idempotency_key: Key = None):
        row = db.get(m.CareTransfer, transfer_id)
        care = db.get(m.CareRelationship, row.relationship_id) if row else None
        if (not care or user.id not in (care.patient_id, row.source_id, row.target_id)
                or db.get(m.Clinic, care.clinic_id).specialty != "physiotherapy"):
            raise HTTPException(404, "Devir isteği bulunamadı.")
        if user.id == row.target_id and not row.patient_accepted_at:
            raise HTTPException(404, "Devir isteği bulunamadı.")
        if user.role == "expert":
            current_clinic(db, care, user)
        care = lock_care(db, care)
        if user.id == row.target_id or (user.id == care.patient_id and data.decision == "accept"):
            if not lock_target(db, db.get(m.User, row.target_id), db.get(m.Clinic, care.clinic_id)):
                raise HTTPException(404, "Hedef uzmanın klinik üyeliği bulunamadı.")
        db.refresh(row, with_for_update=True)

        def save():
            if row.open_slot != 1 or care.status not in ("approved", "closed") or care.expert_id != row.source_id:
                raise HTTPException(409, "Devir isteği artık beklemiyor.")
            if data.decision not in permitted_actions(row, care, user):
                raise HTTPException(403, "Bu devir işlemi için yetkiniz yok.")
            if data.decision == "cancel":
                close_transfer(db, row, user, "cancelled")
            elif data.decision == "reject":
                close_transfer(db, row, user, "rejected")
            else:
                if user.id == care.patient_id:
                    row.status = "pending_expert"
                    row.patient_accepted_at = m.timestamp()
                    db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action="transfer.patient_accepted"))
                else:
                    db.execute(update(m.CareRelationship).where(m.CareRelationship.id == care.id).values(
                        expert_id=row.target_id, expert_seen_at=m.timestamp(),
                    ))
                    close_transfer(db, row, user, "completed")
            return {"id": row.id, "status": row.status}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    return router
