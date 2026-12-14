from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Query, Request
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from . import models as m
from .access import care_for_user, clinic_for_expert
from .nutrition import custom_food, estimate_energy, food_catalog, serialize_plan, snapshot_days
from .nutrition_schemas import EnergyInput, FoodInput, NutritionPlanInput, TemplateInput
from .search import searchable


def nutrition_routes(database, current_user, mutation):
    router = APIRouter()
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]
    Key = Annotated[str | None, Header(alias='Idempotency-Key')]

    def nutrition_clinic(db, user, clinic_id):
        clinic = clinic_for_expert(db, user, clinic_id)
        if clinic.specialty != 'nutrition':
            raise HTTPException(422, 'Bu işlem beslenme kliniğinde kullanılabilir.')
        return clinic

    def nutrition_care(db, user, care_id):
        care = care_for_user(db, user, care_id, expert_only=True, write=True)
        nutrition_clinic(db, user, care.clinic_id)
        return care

    @router.get('/v1/foods')
    def foods(clinic_id: str, user: User, db: Db, q: str = Query(default='', max_length=150), category: str = Query(default='', max_length=80), offset: int = Query(default=0, ge=0), limit: int = Query(default=100, ge=1, le=1000)):
        nutrition_clinic(db, user, clinic_id)
        catalog, _ = food_catalog()
        all_foods = catalog['foods'] + [custom_food(row) for row in db.scalars(select(m.ClinicFood).where(m.ClinicFood.clinic_id == clinic_id)).all()]
        query = searchable(q)
        filtered = [food for food in all_foods if (not category or food['category'] == category)
                    and all(part in searchable(food['name'] + ' ' + food['source_description']) for part in query.split())]
        return {'items': filtered[offset:offset + limit], 'total': len(filtered),
                'categories': sorted({food['category'] for food in all_foods}),
                'dataset': {key: catalog[key] for key in ('version', 'count', 'source', 'note')}}

    @router.post('/v1/clinics/{clinic_id}/foods', status_code=201)
    def add_food(clinic_id: str, data: FoodInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        nutrition_clinic(db, user, clinic_id)
        def save():
            nutrients = data.nutrients.model_dump()
            method = 'declared'
            if nutrients['kcal'] is None:
                nutrients['kcal'] = 4 * nutrients['protein_g'] + 4 * nutrients['carbohydrate_g'] + 9 * nutrients['fat_g']
                method = 'macro_4_4_9'
            nutrients = {key: None if value is None else round(value * 100 / data.basis_grams, 5) for key, value in nutrients.items()}
            row = m.ClinicFood(clinic_id=clinic_id, author_id=user.id, name=data.name,
                category=data.category, recipe=data.recipe, nutrients=nutrients,
                energy_method=method, yield_grams=data.basis_grams)
            db.add(row)
            db.flush()
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action='nutrition.food.created'))
            return custom_food(row)
        return mutation(db, user, request, data.model_dump(mode='json'), idempotency_key, save)

    @router.get('/v1/clinics/{clinic_id}/meal-templates')
    def templates(clinic_id: str, user: User, db: Db):
        nutrition_clinic(db, user, clinic_id)
        return [{'id': row.id, 'title': row.title, 'days': row.days} for row in db.scalars(select(m.MealTemplate).where(m.MealTemplate.clinic_id == clinic_id).order_by(m.MealTemplate.created_at.desc())).all()]

    @router.post('/v1/clinics/{clinic_id}/meal-templates', status_code=201)
    def add_template(clinic_id: str, data: TemplateInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        nutrition_clinic(db, user, clinic_id)
        def save():
            row = m.MealTemplate(clinic_id=clinic_id, author_id=user.id, title=data.title,
                                 days=snapshot_days(db, clinic_id, data.days, template=True))
            db.add(row)
            db.flush()
            return {'id': row.id, 'title': row.title, 'days': row.days}
        return mutation(db, user, request, data.model_dump(mode='json'), idempotency_key, save)

    @router.post('/v1/relationships/{care_id}/energy-estimate')
    def energy(care_id: str, data: EnergyInput, user: User, db: Db):
        nutrition_care(db, user, care_id)
        return estimate_energy(data)

    @router.post('/v1/relationships/{care_id}/nutrition-plans', status_code=201)
    def add_plan(care_id: str, data: NutritionPlanInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        care = nutrition_care(db, user, care_id)
        if data.expected_revision != 0:
            raise HTTPException(409, 'Yeni planın önceki sürümü olamaz.')
        def save():
            if db.scalar(select(m.NutritionPlan.id).where(m.NutritionPlan.relationship_id == care_id, m.NutritionPlan.week_start == data.week_start.isoformat())):
                raise HTTPException(409, 'Bu hafta için bir plan var. Var olan planı düzenleyin.')
            row = m.NutritionPlan(relationship_id=care_id, title=data.title,
                week_start=data.week_start.isoformat(), days=snapshot_days(db, care.clinic_id, data.days), energy=estimate_energy(data.energy))
            db.add(row)
            db.flush()
            result = serialize_plan(row)
            db.add(m.NutritionRevision(plan_id=row.id, revision=1, content=result))
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action='nutrition.plan.created'))
            return result
        return mutation(db, user, request, data.model_dump(mode='json'), idempotency_key, save)

    @router.put('/v1/nutrition-plans/{plan_id}')
    def revise_plan(plan_id: str, data: NutritionPlanInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        row = db.get(m.NutritionPlan, plan_id)
        if row is None:
            raise HTTPException(404, 'Öğün planı bulunamadı.')
        care = nutrition_care(db, user, row.relationship_id)
        if row.week_start != data.week_start.isoformat():
            raise HTTPException(422, 'Var olan planın haftası değiştirilemez. Başka hafta için yeni plan oluşturun.')
        def save():
            days = snapshot_days(db, care.clinic_id, data.days)
            changed = db.execute(update(m.NutritionPlan).where(m.NutritionPlan.id == plan_id, m.NutritionPlan.revision == data.expected_revision).values(
                title=data.title, days=days, energy=estimate_energy(data.energy), revision=data.expected_revision + 1, updated_at=m.timestamp())).rowcount
            if not changed:
                raise HTTPException(409, 'Plan başka bir cihazda değişti. Yenileyip tekrar deneyin.')
            db.refresh(row)
            result = serialize_plan(row)
            db.add(m.NutritionRevision(plan_id=row.id, revision=row.revision, content=result))
            db.add(m.AuditEntry(actor_id=user.id, entity_id=row.id, action='nutrition.plan.revised'))
            return result
        return mutation(db, user, request, data.model_dump(mode='json'), idempotency_key, save)

    @router.get('/v1/nutrition-plans/{plan_id}/history')
    def history(plan_id: str, user: User, db: Db):
        row = db.get(m.NutritionPlan, plan_id)
        if row is None:
            raise HTTPException(404, 'Öğün planı bulunamadı.')
        care_for_user(db, user, row.relationship_id, allow_closed=True)
        return [version.content for version in db.scalars(select(m.NutritionRevision).where(m.NutritionRevision.plan_id == plan_id).order_by(m.NutritionRevision.revision.desc())).all()]

    return router
