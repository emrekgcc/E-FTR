import asyncio
import json
from time import monotonic
from typing import Annotated

from fastapi import APIRouter, Header, Query, Request, Response
from sqlalchemy import case, func, select
from starlette.concurrency import run_in_threadpool

from . import models as m
from .access import expert_clinic_ids
from .security import authenticate, digest

WAIT_SECONDS = 20
CHECK_INTERVAL = 1


def message_cursor(sessions, authorization, ftr_only):
    with sessions() as db:
        user = authenticate(db, authorization)
        care = m.CareRelationship
        scope = (
            (care.expert_id == user.id) & care.clinic_id.in_(expert_clinic_ids(user.id))
            if user.role == "expert" else care.patient_id == user.id
        )
        if ftr_only:
            scope &= care.clinic_id.in_(select(m.Clinic.id).where(m.Clinic.specialty == "physiotherapy"))
        approved = care.status == "approved"

        def aggregate(model, value):
            query = select(value).where(model.relationship_id == care.id).correlate(care)
            return case((approved, query.scalar_subquery()), else_=0)

        messages = aggregate(m.Message, func.count(m.Message.id))
        programs = aggregate(m.Program, func.coalesce(func.sum(m.Program.revision), 0))
        feedback = aggregate(m.Completion, func.coalesce(func.sum(m.Completion.revision), 0))
        assessments = aggregate(m.Assessment, func.count(m.Assessment.id))
        corrections = select(func.coalesce(func.sum(m.AssessmentCorrection.revision), 0)).join(
            m.Assessment, m.AssessmentCorrection.assessment_id == m.Assessment.id,
        ).where(m.Assessment.relationship_id == care.id).correlate(care).scalar_subquery()
        seen = care.expert_seen_at if user.role == "expert" else care.patient_seen_at
        rows = db.execute(select(
            care.id, care.expert_id, care.status, messages, programs, feedback,
            assessments, case((approved, corrections), else_=0),
            case((approved, seen), else_=""),
        ).where(scope).order_by(care.id))
        # Revision sums cover edits, while counts also cover inserts committed out of timestamp order.
        return digest(json.dumps([user.id, [tuple(row) for row in rows]], separators=(",", ":")))


def message_update_routes(sessions, *, ftr_only=False):
    router = APIRouter(prefix="/v1")

    @router.get("/message-updates")
    async def message_updates(
        request: Request,
        authorization: Annotated[str | None, Header()] = None,
        cursor: Annotated[str | None, Query(pattern=r"^[a-f0-9]{64}$")] = None,
    ):
        deadline = monotonic() + WAIT_SECONDS
        while True:
            if await request.is_disconnected():
                return Response(status_code=204)
            current = await run_in_threadpool(message_cursor, sessions, authorization, ftr_only)
            if current != cursor or monotonic() >= deadline:
                return {"cursor": current}
            # Each check uses a fresh session. A waiting client holds no database connection.
            await asyncio.sleep(CHECK_INTERVAL)

    return router
