import asyncio
import json
from time import monotonic
from typing import Annotated

from fastapi import APIRouter, Header, Query, Request, Response
from sqlalchemy import func, select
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
        rows = db.execute(select(care.id, care.expert_id, care.status, func.count(m.Message.id)).outerjoin(
            m.Message, (m.Message.relationship_id == care.id) & (care.status == "approved"),
        ).where(scope).group_by(care.id, care.expert_id, care.status).order_by(care.id))
        # Include the count so a message committed out of timestamp order still changes the cursor.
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
