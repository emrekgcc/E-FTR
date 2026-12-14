from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request, Response
from sqlalchemy import select
from sqlalchemy.orm import Session

from . import models as m
from .access import clinic_for_expert
from .exercise_catalog import exercise_reference
from .schemas import ExerciseTemplateInput
from .search import searchable

PAGE_SIZE = 25


def template_routes(database, current_user, mutation):
    router = APIRouter(prefix="/v1/clinics/{clinic_id}/exercise-templates")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias="Idempotency-Key")]

    def template_clinic(db, user, clinic_id):
        clinic = clinic_for_expert(db, user, clinic_id)
        if clinic.specialty != "physiotherapy":
            raise HTTPException(404, "Egzersiz şablonları FTR kliniklerinde kullanılabilir.")
        return clinic

    def find_template(db, clinic_id, template_id):
        row = db.get(m.ExerciseProgramTemplate, template_id)
        if not row or row.clinic_id != clinic_id:
            raise HTTPException(404, "Egzersiz şablonu bulunamadı.")
        return row

    def can_delete(row, clinic, user):
        return user.id in (clinic.owner_id, row.author_id)

    @router.get("")
    def templates(clinic_id: str, db: Db, user: User,
                  q: str = Query(default="", max_length=150), offset: int = Query(default=0, ge=0)):
        clinic = template_clinic(db, user, clinic_id)
        query = select(m.ExerciseProgramTemplate).where(m.ExerciseProgramTemplate.clinic_id == clinic_id)
        for word in searchable(q).split():
            query = query.where(m.ExerciseProgramTemplate.search_title.contains(word, autoescape=True))
        rows = db.scalars(query.order_by(
            m.ExerciseProgramTemplate.created_at.desc(), m.ExerciseProgramTemplate.id,
        ).offset(offset).limit(PAGE_SIZE + 1)).all()
        return {
            "items": [{"id": row.id, "title": row.title, "item_count": len(row.items),
                       "can_delete": can_delete(row, clinic, user)} for row in rows[:PAGE_SIZE]],
            "next_offset": offset + PAGE_SIZE if len(rows) > PAGE_SIZE else None,
        }

    @router.post("", status_code=201)
    def create_template(clinic_id: str, data: ExerciseTemplateInput, request: Request,
                        db: Db, user: User, idempotency_key: Key = None):
        template_clinic(db, user, clinic_id)
        payload = data.model_dump(mode="json")

        def save():
            for item in data.items:
                exercise_reference(db, clinic_id, item.exercise_id)
            row = m.ExerciseProgramTemplate(
                clinic_id=clinic_id, author_id=user.id, search_title=searchable(data.title), **payload,
            )
            db.add(row)
            db.flush()
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action="exercise_template.created"))
            return {"id": row.id, "title": row.title}

        return mutation(db, user, request, payload, idempotency_key, save)

    @router.get("/{template_id}")
    def template_detail(clinic_id: str, template_id: str, db: Db, user: User):
        template_clinic(db, user, clinic_id)
        row = find_template(db, clinic_id, template_id)
        items = []
        for item in row.items:
            reference = exercise_reference(db, clinic_id, item["exercise_id"])
            link = db.get(m.ExerciseMedia, item["exercise_id"])
            media = db.get(m.LibraryMedia, link.media_id) if link else None
            items.append({
                **item,
                **{field: reference.get(field) for field in ("name", "description", "diagram_key", "video_url", "source_url")},
                "media_id": media.id if media and media.clinic_id == clinic_id else None,
            })
        return {"id": row.id, "title": row.title, "weekdays": row.weekdays, "items": items}

    @router.delete("/{template_id}", status_code=204)
    def delete_template(clinic_id: str, template_id: str, db: Db, user: User):
        clinic = template_clinic(db, user, clinic_id)
        row = find_template(db, clinic_id, template_id)
        if not can_delete(row, clinic, user):
            raise HTTPException(403, "Şablonu yalnızca oluşturan uzman veya klinik sahibi silebilir.")
        db.delete(row)
        db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action="exercise_template.deleted"))
        db.commit()
        return Response(status_code=204)

    return router
