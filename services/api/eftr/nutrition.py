import json
import unicodedata
from functools import lru_cache
from pathlib import Path

from fastapi import HTTPException
from sqlalchemy import select

from . import models as m
from .nutrition_schemas import EnergyInput

NUTRIENTS = ('kcal', 'protein_g', 'carbohydrate_g', 'fat_g', 'fiber_g')


@lru_cache(maxsize=1)
def food_catalog():
    content = json.loads((Path(__file__).parent / 'data/foods_tr_500.json').read_text(encoding='utf-8'))
    return content, {food['id']: food for food in content['foods']}


def searchable(value):
    return ''.join(character for character in unicodedata.normalize('NFKD', value.casefold().replace('ı', 'i')) if not unicodedata.combining(character))


def custom_food(row):
    return {'id': row.id, 'name': row.name, 'category': row.category, 'basis_grams': 100,
        'nutrients': row.nutrients, 'portions': [{'label': 'tarifin tamamı', 'grams': row.yield_grams}] if row.recipe else [], 'recipe': row.recipe,
        'source_kind': 'expert', 'source_id': row.id, 'source_url': '',
        'source_description': 'Uzman tarafından girilen ürün/tarif. Resmî besin analizi değildir.',
        'source_version': row.created_at, 'license': '', 'energy_method': row.energy_method,
        'carbohydrate_basis': 'Uzmanın girdiği toplam karbonhidrat'}


def resolve_food(db, clinic_id, identifier):
    global_food = food_catalog()[1].get(identifier)
    if global_food:
        return global_food
    row = db.get(m.ClinicFood, identifier)
    if row is None or row.clinic_id != clinic_id:
        raise HTTPException(422, 'Besin bu kliniğin kütüphanesinde bulunamadı.')
    return custom_food(row)


def totals(entries):
    if not entries:
        return {field: None for field in NUTRIENTS}
    return {field: None if any(entry['food']['nutrients'].get(field) is None for entry in entries)
            else round(sum(entry['food']['nutrients'][field] * entry['grams'] / 100 for entry in entries), 2)
            for field in NUTRIENTS}


def snapshot_days(db, clinic_id, days, *, template=False):
    return [{'day': day.day, 'complete': False if template else day.complete,
        'entries': [{'food_id': entry.food_id, 'food': resolve_food(db, clinic_id, entry.food_id),
                     'grams': entry.grams, 'meal': entry.meal, 'note': '' if template else entry.note}
                    for entry in day.entries]}
        for day in sorted(days, key=lambda day: day.day)]


def estimate_energy(data: EnergyInput | None):
    if data is None:
        return None
    if data.method == 'manual':
        return {'method': 'manual', 'maintenance_kcal': data.maintenance_kcal, 'note': data.note,
                'source': 'Uzmanın belirlediği kilo koruma enerjisi'}
    resting = 10 * data.weight_kg + 6.25 * data.height_cm - 5 * data.age + (5 if data.sex_coefficient == 'male' else -161)
    return {**data.model_dump(exclude={'maintenance_kcal'}), 'resting_kcal': round(resting, 1),
        'maintenance_kcal': round(resting * data.activity_factor, 1),
        'source': 'Mifflin–St Jeor, 1990; yuvarlanmış denklem × uzmanın aktivite katsayısı',
        'source_url': 'https://pubmed.ncbi.nlm.nih.gov/2305711/'}


def plan_summary(days, energy):
    daily = [{'day': day['day'], 'complete': day['complete'], 'totals': totals(day['entries'])} for day in days]
    completed = sum(day['complete'] and bool(day['entries']) for day in days)
    full_week = len(daily) == 7 and completed == 7 and all(day['totals']['kcal'] is not None for day in daily)
    week_kcal = round(sum(day['totals']['kcal'] for day in daily), 2) if full_week else None
    return {'days': daily, 'complete_days': completed, 'week_kcal': week_kcal,
        'weekly_deficit_kcal': round(energy['maintenance_kcal'] * 7 - week_kcal, 1) if full_week and energy else None}


def serialize_plan(row):
    result = {field: getattr(row, field) for field in ('id', 'title', 'week_start', 'days', 'energy', 'revision', 'created_at', 'updated_at')}
    result['summary'] = plan_summary(row.days, row.energy)
    return result


def plans_for_care(db, care_id):
    return [serialize_plan(row) for row in db.scalars(select(m.NutritionPlan).where(m.NutritionPlan.relationship_id == care_id).order_by(m.NutritionPlan.week_start.desc())).all()]
