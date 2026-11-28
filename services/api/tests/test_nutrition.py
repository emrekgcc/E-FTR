from datetime import date, timedelta
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from eftr import models as m
from eftr.app import create_app
from eftr.nutrition import food_catalog, plan_summary
from eftr.security import digest, passwords


@pytest.fixture
def nutrition_context(tmp_path, monkeypatch):
    monkeypatch.setenv('EFTR_DATA_DIR', str(tmp_path))
    app = create_app(f'sqlite:///{tmp_path / "nutrition.db"}', tmp_path)
    password = uuid4().hex
    with app.state.sessions() as db:
        users = [m.User(email=f'{name}@example.com', name=name, role=role, password_hash=passwords.hash(password)) for name, role in [('dietitian', 'expert'), ('other', 'expert'), ('patient', 'patient')]]
        db.add_all(users)
        db.flush()
        clinics = [m.Clinic(name=f'Beslenme {index}', specialty='nutrition', owner_id=owner.id, invite_hash=digest(uuid4().hex)) for index, owner in enumerate(users[:2])]
        db.add_all(clinics)
        db.flush()
        care = m.CareRelationship(patient_id=users[2].id, expert_id=users[0].id, clinic_id=clinics[0].id, status='approved')
        db.add(care)
        db.commit()
        ids = [clinic.id for clinic in clinics]
        care_id = care.id
    with TestClient(app) as client:
        auth = {}
        for user in users:
            response = client.post('/v1/auth/login', json={'email': user.email, 'password': password})
            assert response.status_code == 200
            auth[user.name] = {'Authorization': 'Bearer ' + response.json()['token']}
        yield client, auth, ids, care_id
    app.state.engine.dispose()


def write(client, path, body, auth, method='post', key=None):
    return getattr(client, method)(path, json=body, headers={**auth, 'Idempotency-Key': key or str(uuid4())})


def plan_body():
    monday = date.today() - timedelta(days=date.today().weekday())
    return {'title': 'Örnek haftalık plan', 'week_start': monday.isoformat(),
        'energy': {'method': 'manual', 'maintenance_kcal': 2000},
        'days': [{'day': day, 'complete': True, 'entries': [
            {'food_id': 'usda-173424', 'grams': 50, 'meal': 'breakfast', 'note': 'Yalnızca bu hasta için not'},
            {'food_id': 'usda-170287', 'grams': 150, 'meal': 'lunch'}]} for day in range(7)]}


def test_catalog_has_500_distinct_official_rows_and_turkish_search(nutrition_context):
    client, auth, clinics, _ = nutrition_context
    response = client.get('/v1/foods', params={'clinic_id': clinics[0], 'limit': 1000}, headers=auth['dietitian'])
    assert response.status_code == 200
    data = response.json()
    assert data['total'] == len({food['id'] for food in data['items']}) == 500
    assert all(food['source_kind'] == 'usda' and food['source_id'] in food['source_url'] for food in data['items'])
    egg = next(food for food in data['items'] if food['id'] == 'usda-173424')
    assert egg['nutrients']['protein_g'] == 12.58
    assert egg['nutrients']['fiber_g'] == 0
    assert any(food['nutrients']['fiber_g'] is None for food in data['items'])
    found = client.get('/v1/foods', params={'clinic_id': clinics[0], 'q': 'haslanmis yumurta'}, headers=auth['dietitian']).json()
    assert egg['id'] in {food['id'] for food in found['items']}
    assert client.get('/v1/foods', params={'clinic_id': clinics[0]}, headers=auth['other']).status_code == 404
    assert client.get('/v1/foods', params={'clinic_id': clinics[0]}, headers=auth['patient']).status_code == 404


def test_recipe_normalization_provenance_idempotency_and_scope(nutrition_context):
    client, auth, clinics, care = nutrition_context
    body = {'name': 'Örnek tarif', 'basis_grams': 400, 'recipe': 'Hazırlama açıklaması.',
            'nutrients': {'protein_g': 40, 'carbohydrate_g': 60, 'fat_g': 20, 'fiber_g': 8}}
    path = f'/v1/clinics/{clinics[0]}/foods'
    key = str(uuid4())
    response = write(client, path, body, auth['dietitian'], key=key)
    assert response.status_code == 201, response.text
    food = response.json()
    assert food['source_kind'] == 'expert' and food['energy_method'] == 'macro_4_4_9'
    assert food['nutrients'] == {'kcal': 145, 'protein_g': 10, 'carbohydrate_g': 15, 'fat_g': 5, 'fiber_g': 2}
    assert write(client, path, body, auth['dietitian'], key=key).json()['id'] == food['id']
    assert write(client, path, body, auth['patient']).status_code == 404
    bad = {**body, 'basis_grams': 10}
    assert write(client, path, bad, auth['dietitian']).status_code == 422
    foreign = {'title': 'Başka klinik', 'days': [{'day': 0, 'entries': [{'food_id': food['id'], 'grams': 100, 'meal': 'lunch'}]}]}
    assert write(client, f'/v1/clinics/{clinics[1]}/meal-templates', foreign, auth['other']).status_code == 422


def test_plan_totals_week_completeness_and_revision_history(nutrition_context):
    client, auth, _, care = nutrition_context
    body = plan_body()
    path = f'/v1/relationships/{care}/nutrition-plans'
    key = str(uuid4())
    response = write(client, path, body, auth['dietitian'], key=key)
    assert response.status_code == 201, response.text
    plan = response.json()
    assert plan['summary']['days'][0]['totals']['kcal'] == 202
    assert plan['summary']['days'][0]['totals']['protein_g'] == pytest.approx(10.91)
    assert plan['summary']['week_kcal'] == 1414
    assert plan['summary']['weekly_deficit_kcal'] == 12586
    assert write(client, path, body, auth['dietitian'], key=key).json()['id'] == plan['id']
    assert write(client, path, body, auth['dietitian']).status_code == 409
    assert write(client, path, body, auth['patient']).status_code == 403
    assert write(client, path, body, auth['other']).status_code == 404
    revised = {**body, 'expected_revision': 1, 'days': [{**day, 'complete': day['day'] != 6} for day in body['days']]}
    changed = write(client, f'/v1/nutrition-plans/{plan["id"]}', revised, auth['dietitian'], method='put')
    assert changed.status_code == 200, changed.text
    assert changed.json()['summary']['weekly_deficit_kcal'] is None
    assert changed.json()['summary']['complete_days'] == 6
    assert write(client, f'/v1/nutrition-plans/{plan["id"]}', revised, auth['dietitian'], method='put').status_code == 409
    history = client.get(f'/v1/nutrition-plans/{plan["id"]}/history', headers=auth['patient']).json()
    assert len(history) == 2 and history[-1]['summary']['weekly_deficit_kcal'] == 12586
    detail = client.get(f'/v1/relationships/{care}', headers=auth['patient']).json()
    assert detail['nutrition_plans'][0]['revision'] == 2
    assert client.get(f'/v1/nutrition-plans/{plan["id"]}/history', headers=auth['other']).status_code == 404


def test_templates_do_not_copy_patient_notes_energy_or_completed_flags(nutrition_context):
    client, auth, clinics, _ = nutrition_context
    body = plan_body()
    template = write(client, f'/v1/clinics/{clinics[0]}/meal-templates', {key: body[key] for key in ['title', 'days']}, auth['dietitian'])
    assert template.status_code == 201
    result = template.json()
    assert 'energy' not in result
    assert all(not day['complete'] for day in result['days'])
    assert all(entry['note'] == '' for day in result['days'] for entry in day['entries'])
    assert client.get(f'/v1/clinics/{clinics[0]}/meal-templates', headers=auth['other']).status_code == 404


def test_energy_estimate_is_explicit_and_server_computed(nutrition_context):
    client, auth, _, care = nutrition_context
    path = f'/v1/relationships/{care}/energy-estimate'
    body = {'method': 'mifflin_st_jeor', 'weight_kg': 70, 'height_cm': 170, 'age': 30,
            'sex_coefficient': 'female', 'activity_factor': 1.5, 'eligibility_confirmed': True,
            'maintenance_kcal': 9999}
    result = client.post(path, json=body, headers=auth['dietitian'])
    assert result.status_code == 200, result.text
    assert result.json()['resting_kcal'] == 1451.5
    assert result.json()['maintenance_kcal'] == 2177.2
    assert client.post(path, json={**body, 'eligibility_confirmed': False}, headers=auth['dietitian']).status_code == 422
    assert client.post(path, json={**body, 'age': 18}, headers=auth['dietitian']).status_code == 422
    assert client.post(path, json=body, headers=auth['patient']).status_code == 403


def test_missing_values_and_unplanned_days_never_become_zero():
    food = food_catalog()[1]['usda-173424']
    unknown = {**food, 'nutrients': {**food['nutrients'], 'fiber_g': None}}
    days = [{'day': day, 'complete': True, 'entries': [{'food': unknown, 'grams': 50}]} for day in range(6)]
    result = plan_summary(days, {'maintenance_kcal': 2000})
    assert result['days'][0]['totals']['fiber_g'] is None
    assert result['weekly_deficit_kcal'] is None
    assert result['week_kcal'] is None
    assert plan_summary([{'day': 0, 'complete': False, 'entries': []}], None)['days'][0]['totals']['kcal'] is None
