from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from eftr import models as m
from eftr.app import create_app
from eftr.cli import create_clinic
from eftr.security import digest, passwords


@pytest.fixture
def context(tmp_path, monkeypatch):
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    app = create_app(f"sqlite:///{tmp_path / 'test.db'}", tmp_path)
    password = uuid4().hex
    with app.state.sessions() as db:
        users = [m.User(email=f"{name}@example.com", name=name, role=role, password_hash=passwords.hash(password)) for name, role in [("expert", "expert"), ("other", "expert"), ("patient", "patient")]]
        db.add_all(users)
        db.flush()
        codes = [create_clinic(db, name, "physiotherapy", user.email) for name, user in zip(["Denge", "Rota"], users)]
        for code, user in zip(codes, users):
            db.get(m.Clinic, code["clinic_id"]).owner_id = user.id
        db.commit()
    client = TestClient(app)
    auth = {}
    for user in users:
        result = client.post("/v1/auth/login", json={"email": user.email, "password": password})
        assert result.status_code == 200
        auth[user.name] = {"Authorization": "Bearer " + result.json()["token"]}
    yield client, app, auth, codes
    client.close()
    app.state.engine.dispose()


def approved(context):
    client, app, auth, codes = context
    result = client.post("/v1/relationships/join", json={"code": codes[0]["join_code"]}, headers=auth["patient"])
    assert result.status_code == 200
    care = result.json()["id"]
    assert client.post(f"/v1/relationships/{care}/decision", json={"decision": "approved"}, headers=auth["expert"]).status_code == 200
    return care


def post(client, path, body, headers, key=None):
    return client.post(path, json=body, headers={**headers, "Idempotency-Key": key or str(uuid4())})


def program_body():
    return {"title": "Ev programı", "starts_on": (datetime.now(timezone.utc) - timedelta(days=7)).date().isoformat(), "weekdays": list(range(1, 8)), "items": [{"name": "Örnek hareket", "sets": 2, "repetitions": 8}]}


def test_join_approval_and_clinic_isolation(context):
    client, _, auth, codes = context
    care = client.post("/v1/relationships/join", json={"code": codes[0]["join_code"]}, headers=auth["patient"]).json()["id"]
    assert client.get(f"/v1/relationships/{care}", headers=auth["patient"]).status_code == 403
    assert client.post(f"/v1/relationships/{care}/decision", json={"decision": "approved"}, headers=auth["patient"]).status_code == 403
    assert client.post(f"/v1/relationships/{care}/decision", json={"decision": "approved"}, headers=auth["other"]).status_code == 404
    assert client.post(f"/v1/relationships/{care}/decision", json={"decision": "approved"}, headers=auth["expert"]).status_code == 200
    other_care = client.post("/v1/relationships/join", json={"code": codes[1]["join_code"]}, headers=auth["patient"]).json()["id"]
    assert len(client.get("/v1/relationships", headers=auth["patient"]).json()) == 2
    assert client.get(f"/v1/relationships/{care}", headers=auth["other"]).status_code == 404
    assert client.get(f"/v1/relationships/{other_care}", headers=auth["expert"]).status_code == 404


def test_program_feedback_zero_idempotency_and_revisions(context):
    client, app, auth, _ = context
    care = approved(context)
    body = program_body()
    key = str(uuid4())
    result = post(client, f"/v1/relationships/{care}/programs", body, auth["expert"], key)
    assert result.status_code == 201, result.text
    program = result.json()
    assert post(client, f"/v1/relationships/{care}/programs", body, auth["expert"], key).json()["id"] == program["id"]
    assert post(client, f"/v1/relationships/{care}/programs", {**body, "title": "Farklı"}, auth["expert"], key).status_code == 409
    assert post(client, f"/v1/relationships/{care}/programs", body, auth["patient"]).status_code == 403
    feedback = {"scheduled_on": (datetime.now(timezone.utc) - timedelta(days=1)).date().isoformat(), "item_id": program["items"][0]["id"], "program_revision": 1, "state": "partial", "pain": 0}
    path = f"/v1/programs/{program['id']}/completions"
    saved = post(client, path, feedback, auth["patient"])
    assert saved.status_code == 200, saved.text
    assert saved.json()["pain"] == 0
    assert post(client, path, feedback, auth["patient"]).status_code == 409
    assert post(client, path, {**feedback, "expected_revision": 1, "pain": None}, auth["patient"]).json()["pain"] is None
    assert post(client, path, {**feedback, "item_id": str(uuid4())}, auth["patient"]).status_code == 422
    revision_body = {**body, "items": program["items"], "expected_revision": 1}
    revised = client.put(f"/v1/programs/{program['id']}", json=revision_body, headers={**auth["expert"], "Idempotency-Key": str(uuid4())})
    assert revised.status_code == 200, revised.text
    assert revised.json()["revision"] == 2
    assert client.put(f"/v1/programs/{program['id']}", json=revision_body, headers={**auth["expert"], "Idempotency-Key": str(uuid4())}).status_code == 409
    with app.state.sessions() as db:
        assert len(db.scalars(select(m.ProgramRevision)).all()) == 2


def test_assessment_private_note_zero_missing_and_foreign_metric(context):
    client, _, auth, _ = context
    care = approved(context)
    metric = client.post(f"/v1/relationships/{care}/metrics", json={"name": "Ağrı", "unit": "/10", "minimum": 0, "maximum": 10}, headers=auth["expert"]).json()
    angle = client.post(f"/v1/relationships/{care}/metrics", json={"name": "Rotasyon", "unit": "°"}, headers=auth["expert"]).json()
    body = {"occurred_at": (datetime.now(timezone.utc) - timedelta(minutes=1)).isoformat(), "values": [{"metric_id": metric["id"], "value": 0, "method": "Hasta bildirimi"}, {"metric_id": angle["id"], "value": None, "method": "Gonyometre"}], "private_note": "Uzman için gizli örnek not", "shared_note": "Hastayla paylaşılan"}
    path = f"/v1/relationships/{care}/assessments"
    assert post(client, path, body, auth["expert"]).status_code == 201
    patient = client.get(f"/v1/relationships/{care}", headers=auth["patient"]).json()
    assert "private_note" not in patient["assessments"][0]
    assert patient["assessments"][0]["values"][0]["value"] == 0
    assert patient["assessments"][0]["values"][1]["value"] is None
    assert post(client, path, {**body, "values": [{"metric_id": metric["id"], "value": 11, "method": "Hasta bildirimi"}]}, auth["expert"]).status_code == 422
    assert post(client, path, {**body, "values": [{"metric_id": str(uuid4()), "value": 4, "method": "Test"}]}, auth["expert"]).status_code == 422
    assert post(client, path, body, auth["patient"]).status_code == 403


def test_messages_unread_files_and_cross_clinic_access(context):
    client, _, auth, _ = context
    care = approved(context)
    file = client.post(f"/v1/relationships/{care}/attachments", files={"file": ("../../rapor.pdf", b"%PDF-1.7\nexample", "application/pdf")}, headers=auth["expert"])
    assert file.status_code == 201, file.text
    assert file.json()["filename"] == "rapor.pdf"
    file_path = "/v1/attachments/" + file.json()["id"]
    assert client.get(file_path, headers=auth["patient"]).content.startswith(b"%PDF-")
    assert client.get(file_path, headers=auth["other"]).status_code == 404
    assert client.get(file_path).status_code == 401
    body = {"body": "Örnek ileti", "attachment_id": file.json()["id"]}
    assert post(client, f"/v1/relationships/{care}/messages", body, auth["expert"]).status_code == 201
    assert client.get("/v1/relationships", headers=auth["patient"]).json()[0]["unread"] == 1
    client.post(f"/v1/relationships/{care}/seen", headers=auth["patient"])
    assert client.get("/v1/relationships", headers=auth["patient"]).json()[0]["unread"] == 0
    assert post(client, f"/v1/relationships/{care}/messages", body, auth["patient"]).status_code == 422
    assert client.post(f"/v1/relationships/{care}/attachments", files={"file": ("x.html", b"<script>bad()</script>", "text/html")}, headers=auth["patient"]).status_code == 415


def test_auth_role_escalation_expiry_logout_and_throttle(context):
    client, app, auth, _ = context
    assert client.post("/v1/auth/register", json={"name": "Test Kişi", "email": "new@example.com", "password": uuid4().hex, "role": "expert"}).status_code == 422
    assert client.post("/v1/auth/logout", headers=auth["patient"]).status_code == 200
    assert client.get("/v1/auth/me", headers=auth["patient"]).status_code == 401
    for _ in range(8):
        assert client.post("/v1/auth/login", json={"email": "no@example.com", "password": "wrong"}).status_code == 401
    assert client.post("/v1/auth/login", json={"email": "no@example.com", "password": "wrong"}).status_code == 429
    token = auth["expert"]["Authorization"][7:]
    with app.state.sessions() as db:
        db.get(m.LoginSession, digest(token)).expires_at = "2000-01-01T00:00:00+00:00"
        db.commit()
    assert client.get("/v1/auth/me", headers=auth["expert"]).status_code == 401


def test_concurrent_retry_creates_single_record(context):
    client, app, auth, _ = context
    care = approved(context)
    key = str(uuid4())
    def submit(_):
        return post(client, f"/v1/relationships/{care}/messages", {"body": "Bir kez"}, auth["patient"], key)
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(submit, range(2)))
    assert all(result.status_code == 201 for result in results)
    assert results[0].json()["id"] == results[1].json()["id"]
    with app.state.sessions() as db:
        assert len(db.scalars(select(m.Message)).all()) == 1


def test_one_use_expert_activation(context):
    client, app, _, _ = context
    with app.state.sessions() as db:
        invitation = create_clinic(db, "Yeni klinik", "nutrition", "newexpert@example.com")
        db.commit()
    body = {"name": "Yeni Uzman", "email": "newexpert@example.com", "password": uuid4().hex, "invitation": invitation["invitation"]}
    response = client.post("/v1/auth/activate", json=body)
    assert response.status_code == 200, response.text
    assert response.json()["user"]["role"] == "expert"
    assert client.post("/v1/auth/activate", json=body).status_code == 400
