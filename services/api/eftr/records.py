from datetime import datetime
from zoneinfo import ZoneInfo

from sqlalchemy import case, func, or_, select

from . import models as m


def fields(row, names):
    return {name: getattr(row, name) for name in names.split()}


def program(row):
    return fields(row, "id title kind starts_on ends_on weekdays items note revision active created_at")


def completion(row):
    return fields(row, "id program_id scheduled_on item_id program_revision state pain body_area note revision updated_at")


def metric(row):
    return fields(row, "id name unit body_area side minimum maximum")


def assessment(row, expert):
    result = fields(row, "id occurred_at values shared_note diagnosis created_at")
    if expert:
        result["private_note"] = row.private_note
    return result


def attachment(row):
    return fields(row, "id filename mime_type size uploader_id")


def message(row):
    return fields(row, "id sender_id body attachment_id created_at")


def relationship(db, care, user):
    clinic = db.get(m.Clinic, care.clinic_id)
    patient = db.get(m.User, care.patient_id)
    expert = db.get(m.User, care.expert_id)
    seen = care.expert_seen_at if user.role == "expert" else care.patient_seen_at
    unread = db.scalar(select(func.count(m.Message.id)).where(
        m.Message.relationship_id == care.id, m.Message.sender_id != user.id,
        m.Message.created_at > seen,
    )) if care.status == "approved" else 0
    result = fields(care, "id status clinic_id patient_id expert_id requested_at")
    result.update(clinic_name=clinic.name, specialty=clinic.specialty,
                  patient_name=patient.name, expert_name=expert.name,
                  avatar=patient.avatar, unread=unread)
    if care.status in ("approved", "closed"):
        latest_message = db.scalar(select(m.Message).where(
            m.Message.relationship_id == care.id,
        ).order_by(m.Message.created_at.desc(), m.Message.id.desc()).limit(1))
        result["last_message_at"] = latest_message.created_at if latest_message else None
        result["last_message_kind"] = (
            "file" if latest_message.attachment_id else "text"
        ) if latest_message else None
        result["last_message_from_self"] = bool(latest_message and latest_message.sender_id == user.id)
        result["attachment_count"] = db.scalar(select(func.count(m.Attachment.id)).where(
            m.Attachment.relationship_id == care.id,
        ))
        latest = db.scalar(select(m.Assessment).where(
            m.Assessment.relationship_id == care.id,
        ).order_by(m.Assessment.occurred_at.desc()).limit(1))
        result["last_assessment_at"] = latest.occurred_at if latest else None
        result["diagnosis"] = latest.diagnosis if latest else ""
        today = datetime.now(ZoneInfo("Europe/Istanbul")).date().isoformat()
        current_exercise = case((
            (m.Program.kind == "exercise") & (m.Program.starts_on <= today) &
            or_(m.Program.ends_on.is_(None), m.Program.ends_on >= today), 1
        ), else_=None)
        active, current = db.execute(select(func.count(m.Program.id), func.count(current_exercise)).where(
            m.Program.relationship_id == care.id, m.Program.active.is_(True),
        )).one()
        result["active_program_count"] = active
        result["current_exercise_count"] = current if care.status == "approved" else 0
        result['nutrition_plan_count'] = db.scalar(select(func.count()).select_from(m.NutritionPlan).where(m.NutritionPlan.relationship_id == care.id))
        if care.status == "approved":
            result["height_cm"] = patient.height_cm
            for role, person in (("patient", patient), ("expert", expert)):
                photo = db.get(m.ProfilePhoto, person.id)
                result[role + "_photo_version"] = photo.updated_at if photo else None
    return result


def detail(db, care, user):
    def rows(model, order=None):
        query = select(model).where(model.relationship_id == care.id)
        return db.scalars(query.order_by(order) if order is not None else query).all()
    programs = []
    for row in rows(m.Program, m.Program.created_at):
        serialized = program(row)
        serialized["history"] = [version.content for version in db.scalars(select(m.ProgramRevision).where(m.ProgramRevision.program_id == row.id).order_by(m.ProgramRevision.revision)).all()]
        programs.append(serialized)
    assessments = rows(m.Assessment, m.Assessment.occurred_at)
    revisions = {}
    if user.role == "expert" and assessments:
        correction = m.AssessmentCorrection
        revisions = dict(db.execute(select(correction.assessment_id, func.max(correction.revision)).join(
            m.Assessment, correction.assessment_id == m.Assessment.id,
        ).where(m.Assessment.relationship_id == care.id).group_by(correction.assessment_id)).all())
    result = relationship(db, care, user)
    event = db.scalar(select(m.CareStateEvent).where(
        m.CareStateEvent.relationship_id == care.id,
    ).order_by(m.CareStateEvent.revision.desc()).limit(1))
    if user.role == "expert":
        result["status_revision"] = event.revision if event else 0
    if event and care.status == "closed":
        result["closed_at"] = event.changed_at
        if event.expert_id == user.id:
            result["closed_reason"] = event.reason
    messages = db.execute(select(m.Message, m.User.name).join(
        m.User, m.Message.sender_id == m.User.id,
    ).where(m.Message.relationship_id == care.id).order_by(m.Message.created_at))
    result.update(
        programs=programs,
        completions=[completion(row) for row in rows(m.Completion, m.Completion.scheduled_on)],
        metrics=[metric(row) for row in db.scalars(select(m.MetricDefinition).where(m.MetricDefinition.clinic_id == care.clinic_id)).all()],
        assessments=[
            {**assessment(row, True), "revision": revisions.get(row.id, 1), "can_correct": True}
            if row.expert_id == user.id else assessment(row, False) for row in assessments
        ],
        messages=[{**message(row), "sender_name": name} for row, name in messages],
        attachments=[attachment(row) for row in rows(m.Attachment)],
    )
    from .nutrition import plans_for_care
    result['nutrition_plans'] = plans_for_care(db, care.id)
    return result
