from datetime import datetime, timezone
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from . import models as m, records as out, schemas as s
from .access import care_for_user


def assessment_values(db, care, data):
    for value in data.values:
        definition = db.get(m.MetricDefinition, value.metric_id)
        if not definition or definition.clinic_id != care.clinic_id:
            raise HTTPException(422, "Ölçüt bu kliniğe ait değil.")
        n = value.value
        if n is not None and (
            (definition.minimum is not None and n < definition.minimum)
            or (definition.maximum is not None and n > definition.maximum)
        ):
            raise HTTPException(422, f"{definition.name}: değer tanımlanan aralık dışında.")
    if data.occurred_at > datetime.now(timezone.utc):
        raise HTTPException(422, "İleri tarihli muayene kaydedilemez.")
    values = data.model_dump(mode="json", exclude={"expected_revision", "reason"})
    values["occurred_at"] = data.occurred_at.astimezone(timezone.utc).isoformat()
    return values


def assessment_routes(database, current_user, mutation):
    router = APIRouter(prefix="/v1")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias="Idempotency-Key")]

    def authorized_assessment(db, user, assessment_id, *, lock=False):
        query = select(m.Assessment).where(m.Assessment.id == assessment_id)
        row = db.scalar(query)
        if not row:
            raise HTTPException(404, "Muayene bulunamadı.")
        care = care_for_user(db, user, row.relationship_id, expert_only=True, allow_closed=not lock, write=lock)
        if row.expert_id != user.id:
            raise HTTPException(403, "Önceki uzmanın muayene düzeltmeleri ve özel notları paylaşılamaz.")
        if lock:
            db.refresh(row, with_for_update=True)
        return row, care

    @router.post("/relationships/{care_id}/assessments", status_code=201)
    def add_assessment(care_id: str, data: s.AssessmentInput, request: Request,
                       user: User, db: Db, idempotency_key: Key = None):
        care = care_for_user(db, user, care_id, expert_only=True, write=True)
        values = assessment_values(db, care, data)

        def save():
            row = m.Assessment(relationship_id=care.id, expert_id=user.id, **values)
            db.add(row)
            db.flush()
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action="assessment.created"))
            return {**out.assessment(row, True), "revision": 1}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @router.put("/assessments/{assessment_id}")
    def correct_assessment(assessment_id: str, data: s.AssessmentCorrectionInput, request: Request,
                           user: User, db: Db, idempotency_key: Key = None):
        row, care = authorized_assessment(db, user, assessment_id, lock=True)
        values = assessment_values(db, care, data)

        def save():
            latest = db.scalar(select(func.max(m.AssessmentCorrection.revision)).where(
                m.AssessmentCorrection.assessment_id == row.id,
            )) or 1
            if data.expected_revision != latest:
                raise HTTPException(409, "Muayene başka bir cihazda değişti. Kaydı yenileyin.")
            previous = out.assessment(row, True)
            if all(previous[field] == value for field, value in values.items()):
                raise HTTPException(422, "Düzeltme için en az bir alanı değiştirin.")
            revision = latest + 1
            db.add(m.AssessmentCorrection(
                assessment_id=row.id, revision=revision, expert_id=user.id,
                reason=data.reason, previous=previous,
            ))
            for field, value in values.items():
                setattr(row, field, value)
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action="assessment.corrected"))
            return {**out.assessment(row, True), "revision": revision}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @router.get("/assessments/{assessment_id}/corrections")
    def corrections(assessment_id: str, user: User, db: Db):
        authorized_assessment(db, user, assessment_id)
        rows = db.execute(select(m.AssessmentCorrection, m.User.name).join(
            m.User, m.AssessmentCorrection.expert_id == m.User.id,
        ).where(m.AssessmentCorrection.assessment_id == assessment_id).order_by(
            m.AssessmentCorrection.revision.desc(),
        ))
        return [{
            **out.fields(row, "revision expert_id reason previous corrected_at"),
            "expert_name": name,
        } for row, name in rows]

    return router
