from fastapi import HTTPException
from sqlalchemy import select, update

from .models import CareRelationship, Clinic, ClinicMember


def is_clinic_expert(db, user, clinic):
    return user.role == "expert" and (
        clinic.owner_id == user.id or db.get(ClinicMember, (clinic.id, user.id)) is not None
    )


def clinic_for_expert(db, user, clinic_id):
    clinic = db.get(Clinic, clinic_id)
    if not clinic or not is_clinic_expert(db, user, clinic):
        raise HTTPException(404, "Klinik bulunamadı.")
    return clinic


def lock_care(db, care):
    # SQLite needs a write to serialize changes; PostgreSQL locks the updated row.
    locked = db.execute(update(CareRelationship).where(
        CareRelationship.id == care.id,
        CareRelationship.expert_id == care.expert_id,
        CareRelationship.status == care.status,
    ).values(status=CareRelationship.status)).rowcount
    if not locked:
        raise HTTPException(409, "Takip değişti. Kaydı yenileyin.")
    return db.scalar(select(CareRelationship).where(
        CareRelationship.id == care.id,
    ).execution_options(populate_existing=True))


def care_for_user(db, user, relationship_id, *, expert_only=False, approved=True, allow_closed=False, write=False):
    care = db.get(CareRelationship, relationship_id)
    if not care or user.id not in (care.patient_id, care.expert_id):
        raise HTTPException(404, "Takip kaydı bulunamadı.")
    if expert_only and (user.role != "expert" or care.expert_id != user.id):
        raise HTTPException(403, "Bu işlem uzman yetkisi gerektirir.")
    if approved and care.status != "approved":
        if care.status != "closed":
            raise HTTPException(403, "Katılım henüz onaylanmadı.")
        if not allow_closed:
            raise HTTPException(409, "Bu takip kapalı. Kayıtlar yalnızca görüntülenebilir.")
    return lock_care(db, care) if write else care
