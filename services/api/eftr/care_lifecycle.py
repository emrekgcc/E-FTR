from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from . import models as m, records as out, schemas as s
from .access import care_for_user
from .care_transfers import cancel_on_close


def lifecycle_routes(database, current_user, mutation):
    router = APIRouter(prefix="/v1/relationships/{care_id}")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias="Idempotency-Key")]

    @router.post("/status")
    def change_status(care_id: str, data: s.CareStateInput, request: Request,
                      db: Db, user: User, idempotency_key: Key = None):
        care = care_for_user(db, user, care_id, expert_only=True, approved=False, write=True)
        previous_status = "approved" if data.status == "closed" else "closed"

        def save():
            event = db.scalar(select(m.CareStateEvent).where(
                m.CareStateEvent.relationship_id == care_id,
            ).order_by(m.CareStateEvent.revision.desc()).limit(1))
            revision = event.revision if event else 0
            if revision != data.expected_revision or care.status != previous_status:
                raise HTTPException(409, "Takip durumu değişti. Kaydı yenileyin.")
            changed = db.execute(update(m.CareRelationship).where(
                m.CareRelationship.id == care_id, m.CareRelationship.status == previous_status,
                m.CareRelationship.expert_id == user.id,
            ).values(status=data.status)).rowcount
            if not changed:
                raise HTTPException(409, "Takip durumu değişti. Kaydı yenileyin.")
            if data.status == "closed":
                cancel_on_close(db, care, user)
            db.add(m.CareStateEvent(
                relationship_id=care_id, revision=revision + 1, expert_id=user.id,
                status=data.status, reason=data.reason,
            ))
            db.add(m.AuditEntry(
                actor_id=user.id, entity_id=care_id,
                action="care.closed" if data.status == "closed" else "care.reopened",
            ))
            return {"id": care_id, "status": data.status, "status_revision": revision + 1}

        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @router.get("/status-history")
    def status_history(care_id: str, db: Db, user: User):
        care_for_user(db, user, care_id, expert_only=True, allow_closed=True)
        events = db.execute(select(m.CareStateEvent, m.User.name).join(
            m.User, m.CareStateEvent.expert_id == m.User.id,
        ).where(m.CareStateEvent.relationship_id == care_id).order_by(m.CareStateEvent.revision.desc()))
        return [{**out.fields(event, "revision status changed_at"), "expert_name": name,
                 "reason": event.reason if event.expert_id == user.id else None}
                for event, name in events]

    return router
