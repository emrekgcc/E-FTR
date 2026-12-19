import json
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
from io import BytesIO
from threading import Event
from uuid import uuid4
from zipfile import ZipFile
from zoneinfo import ZoneInfo

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from eftr import message_updates as live
from eftr import models as m
from eftr.app import create_app
from eftr.cli import create_clinic
from eftr.database import create_database
from eftr.schema import upgrade_schema
from eftr.security import digest, passwords


@pytest.fixture
def context(tmp_path, monkeypatch, request):
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    url = f"sqlite:///{tmp_path / 'test.db'}"
    if getattr(request, "param", None) == "postgresql":
        url = request.getfixturevalue("isolated_postgres")
        engine, _ = create_database(url)
        try:
            upgrade_schema(engine)
        finally:
            engine.dispose()
    app = create_app(url, tmp_path)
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


@pytest.mark.parametrize("context", ["sqlite", "postgresql"], indirect=True)
def test_live_updates_include_join_and_approval_without_notifying_another_clinic(context):
    client, app, auth, codes = context
    route = "/v1/message-updates"
    before = {name: client.get(route, headers=headers).json()["cursor"] for name, headers in auth.items()}
    result = client.post("/v1/relationships/join", json={"code": codes[0]["join_code"]}, headers=auth["patient"])
    assert result.status_code == 200
    pending = {name: client.get(route, headers=headers).json()["cursor"] for name, headers in auth.items()}
    assert pending["patient"] != before["patient"]
    assert pending["expert"] != before["expert"]
    assert pending["other"] == before["other"]
    path = f"/v1/relationships/{result.json()['id']}"
    assert client.post(path + "/decision", json={"decision": "approved"}, headers=auth["expert"]).status_code == 200
    after = {name: client.get(route, headers=headers).json()["cursor"] for name, headers in auth.items()}
    assert after["patient"] != pending["patient"]
    assert after["expert"] != pending["expert"]
    assert after["other"] == before["other"]

@pytest.mark.parametrize("context", ["sqlite", "postgresql"], indirect=True)
def test_live_updates_include_clinical_changes_and_only_own_seen_state(context):
    client, app, auth, codes = context
    care_id = approved(context)
    path = f"/v1/relationships/{care_id}"
    route = "/v1/message-updates"

    def cursors():
        return {name: client.get(route, headers=headers).raise_for_status().json()["cursor"]
                for name, headers in auth.items()}

    before = cursors()

    def changed(*expected):
        nonlocal before
        after = cursors()
        assert {name for name in before if before[name] != after[name]} == set(expected)
        before = after

    body = program_body()
    program = post(client, path + "/programs", body, auth["expert"]).raise_for_status().json()
    changed("patient", "expert")
    revised = client.put(f"/v1/programs/{program['id']}", json={
        **body, "title": "Güncellenen örnek program", "items": program["items"], "expected_revision": 1,
    }, headers={**auth["expert"], "Idempotency-Key": str(uuid4())}).raise_for_status().json()
    changed("patient", "expert")
    feedback_path = f"/v1/programs/{program['id']}/completions"
    feedback = {
        "scheduled_on": datetime.now(timezone.utc).date().isoformat(),
        "item_id": revised["items"][0]["id"],
        "program_revision": revised["revision"], "state": "completed", "pain": 0,
    }
    post(client, feedback_path, feedback, auth["patient"]).raise_for_status()
    changed("patient", "expert")
    post(client, feedback_path, {**feedback, "expected_revision": 1, "pain": 2},
         auth["patient"]).raise_for_status()
    changed("patient", "expert")

    metric = client.post(path + "/metrics", json={"name": "Örnek açı", "unit": "°"},
                         headers=auth["expert"]).raise_for_status().json()
    assessment = {
        "occurred_at": (datetime.now(timezone.utc) - timedelta(minutes=1)).isoformat(),
        "values": [{"metric_id": metric["id"], "value": 0, "method": "Kurmaca ölçüm"}],
    }
    visit = post(client, path + "/assessments", assessment, auth["expert"]).raise_for_status().json()
    changed("patient", "expert")
    client.put(f"/v1/assessments/{visit['id']}", json={
        **assessment, "shared_note": "Güncellenen örnek not",
        "reason": "Kurmaca düzeltme", "expected_revision": 1,
    }, headers={**auth["expert"], "Idempotency-Key": str(uuid4())}).raise_for_status()
    changed("patient", "expert")

    message = post(client, path + "/messages", {"body": "Kurmaca mesaj"},
                   auth["expert"]).raise_for_status().json()
    changed("patient", "expert")
    client.post(path + "/seen", json={"message_id": message["id"]}, headers=auth["patient"]).raise_for_status()
    changed("patient")
    client.post(path + "/seen", json={"message_id": message["id"]}, headers=auth["patient"]).raise_for_status()
    changed()


@pytest.mark.parametrize("context", ["sqlite", "postgresql"], indirect=True)
def test_message_wait_rechecks_access_and_wakes_only_for_visible_changes(context, monkeypatch):
    client, app, auth, codes = context
    care_id = approved(context)
    updates = "/v1/message-updates"
    path = f"/v1/relationships/{care_id}"
    assert client.get(updates).status_code == 401
    cursors = {name: client.get(updates, headers=headers).json()["cursor"] for name, headers in auth.items()}

    checked = Event()
    cursor_for_user = live.message_cursor

    def observe(sessions, authorization, ftr_only):
        cursor = cursor_for_user(sessions, authorization, ftr_only)
        if authorization == auth["patient"]["Authorization"]:
            checked.set()
        return cursor

    monkeypatch.setattr(live, "message_cursor", observe)
    monkeypatch.setattr(live, "CHECK_INTERVAL", .02)
    monkeypatch.setattr(live, "WAIT_SECONDS", 4)

    def wait():
        return client.get(updates, params={"cursor": cursors["patient"]}, headers=auth["patient"])

    body = {"body": "Kurmaca canlı mesaj"}
    key = str(uuid4())
    with ThreadPoolExecutor(max_workers=1) as worker:
        pending = worker.submit(wait)
        assert checked.wait(3)
        sent = post(client, path + "/messages", body, auth["expert"], key)
        assert sent.status_code == 201
        result = pending.result(timeout=3)
        assert result.status_code == 200 and result.json()["cursor"] != cursors["patient"]
        assert set(result.json()) == {"cursor"}
        assert result.headers["cache-control"] == "no-store"
        cursors["patient"] = result.json()["cursor"]

        assert post(client, path + "/messages", body, auth["expert"], key).json()["id"] == sent.json()["id"]
        assert client.get(updates, headers=auth["patient"]).json()["cursor"] == cursors["patient"]
        assert client.get(updates, headers=auth["other"]).json()["cursor"] == cursors["other"]
        assert client.get(path, headers=auth["other"]).status_code == 404
        rows = client.get("/v1/relationships", headers=auth["patient"]).json()
        assert rows[0]["unread"] == 1

        with app.state.sessions() as db:
            target = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
            db.add(m.ClinicMember(clinic_id=codes[0]["clinic_id"], expert_id=target))
            db.commit()
        assert client.get(updates, headers=auth["other"]).json()["cursor"] == cursors["other"]
        transfer = post(client, path + "/transfers", {"target_id": target}, auth["expert"])
        assert transfer.status_code == 201
        decision = f"/v1/care-transfers/{transfer.json()['id']}/decision"
        assert post(client, decision, {"decision": "accept"}, auth["patient"]).status_code == 200
        assert post(client, decision, {"decision": "accept"}, auth["other"]).status_code == 200
        assert client.get(updates, headers=auth["other"]).json()["cursor"] != cursors["other"]
        previous = client.get(updates, headers=auth["expert"]).json()["cursor"]
        assert post(client, path + "/messages", {"body": "Devirden sonraki kurmaca mesaj"}, auth["other"]).status_code == 201
        assert client.get(updates, headers=auth["expert"]).json()["cursor"] == previous
        assert client.get(path, headers=auth["expert"]).status_code == 404
        cursors["patient"] = client.get(updates, headers=auth["patient"]).json()["cursor"]

        checked.clear()
        pending = worker.submit(wait)
        assert checked.wait(3)
        assert client.post("/v1/auth/logout", headers=auth["patient"]).status_code == 200
        assert pending.result(timeout=3).status_code == 401


def test_followup_export_preserves_scope_and_works_after_closure(context):
    client, app, auth, codes = context
    care_id = approved(context)
    path = f"/v1/relationships/{care_id}"
    metric = client.post(path + "/metrics", json={"name": "Örnek açı", "unit": "°"}, headers=auth["expert"]).json()
    client.post(path + "/metrics", json={"name": "Kullanılmamış ölçüt", "unit": "°"}, headers=auth["expert"])
    assessed = post(client, path + "/assessments", {
        "occurred_at": (datetime.now(timezone.utc) - timedelta(minutes=1)).isoformat(),
        "values": [{"metric_id": metric["id"], "value": 0, "method": "Kurmaca ölçüm"}],
        "shared_note": "Paylaşılabilir not", "private_note": "Dosyaya girmeyen özel not",
    }, auth["expert"])
    assert assessed.status_code == 201
    assert post(client, path + "/programs", program_body(), auth["expert"]).status_code == 201
    pdf = b"%PDF-1.7\nKurmaca rapor"
    uploaded = client.post(path + "/attachments", files={
        "file": ("../ornek.pdf", pdf, "application/pdf"),
    }, headers=auth["expert"])
    assert uploaded.status_code == 201
    attachment_id = uploaded.json()["id"]

    with app.state.sessions() as db:
        other_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
        db.add(m.ClinicMember(clinic_id=codes[0]["clinic_id"], expert_id=other_id))
        db.commit()
    assert client.post(path + "/export", json={}, headers=auth["other"]).status_code == 404
    assert post(client, path + "/status", {
        "status": "closed", "reason": "Dosyaya girmeyen kapatma gerekçesi", "expected_revision": 0,
    }, auth["expert"]).status_code == 200

    for user in ("patient", "expert"):
        result = client.post(path + "/export", json={"include_attachments": user == "patient"}, headers=auth[user])
        assert result.status_code == 200
        assert result.headers["content-type"] == "application/zip"
        assert result.headers["cache-control"] == "no-store"
        with ZipFile(BytesIO(result.content)) as archive:
            report = json.loads(archive.read("takip.json"))
            assert report["followup"]["id"] == care_id and report["followup"]["status"] == "closed"
            assert report["assessments"][0]["shared_note"] == "Paylaşılabilir not"
            assert report["assessments"][0]["values"][0]["value"] == 0
            assert [entry["id"] for entry in report["metrics"]] == [metric["id"]]
            assert report["programs"][0]["history"]
            serialized = json.dumps(report, ensure_ascii=False)
            assert all(key not in serialized for key in ("private_note", "closed_reason", "storage_key", "Dosyaya girmeyen"))
            if user == "patient":
                entry = f"ekler/{attachment_id}.pdf"
                assert archive.namelist() == ["takip.json", entry]
                assert report["attachments"][0]["archive_path"] == entry
                assert archive.read(entry) == pdf
            else:
                assert archive.namelist() == ["takip.json"]
                assert report["attachments"][0]["filename"] == "ornek.pdf"

    with app.state.sessions() as db:
        actions = db.scalars(select(m.AuditEntry).where(m.AuditEntry.action == "care.exported")).all()
        assert len(actions) == 2 and all(row.entity_id == care_id for row in actions)


@pytest.mark.parametrize("with_team", [False, True], ids=["tek-uzman", "ekipli-klinik"])
def test_ftr_pilot_from_join_to_closed_export(context, with_team):
    client, _, auth, codes = context
    clinic_id = codes[0]["clinic_id"]
    clinic = f"/v1/clinics/{clinic_id}"
    responsible = auth["expert"]
    care_id = approved(context)
    path = f"/v1/relationships/{care_id}"
    today = datetime.now(ZoneInfo("Europe/Istanbul")).date()

    template = post(client, clinic + "/exercise-templates", {
        "title": "Kurmaca FTR programı", "weekdays": [today.isoweekday()],
        "items": [{"exercise_id": "eftr-neck-rotation", "sets": 2, "repetitions": 8}],
    }, responsible)
    assert template.status_code == 201, template.text
    draft = client.get(
        clinic + "/exercise-templates/" + template.json()["id"], headers=responsible,
    ).json()
    assigned = post(client, path + "/programs", {
        "title": draft["title"], "weekdays": draft["weekdays"],
        "items": draft["items"], "starts_on": today.isoformat(),
    }, responsible)
    assert assigned.status_code == 201, assigned.text
    program = assigned.json()
    feedback = {"scheduled_on": today.isoformat(), "program_revision": 1,
                "item_id": program["items"][0]["id"], "state": "completed", "pain": 0}
    feedback_path = f"/v1/programs/{program['id']}/completions"
    assert post(client, feedback_path, feedback, auth["patient"]).status_code == 200

    if with_team:
        invitation = client.post(clinic + "/team/invitations", json={
            "email": "other@example.com",
        }, headers=responsible)
        assert invitation.status_code == 201
        assert post(client, "/v1/clinics/team/accept", {
            "invitation": invitation.json()["code"],
        }, auth["other"]).status_code == 200
        assert client.get(path, headers=auth["other"]).status_code == 404
        target = client.get(path + "/transfer-targets", headers=responsible).json()[0]["id"]
        transfer = post(client, path + "/transfers", {"target_id": target}, responsible)
        assert transfer.status_code == 201
        decision = f"/v1/care-transfers/{transfer.json()['id']}/decision"
        assert post(client, decision, {"decision": "accept"}, auth["patient"]).status_code == 200
        assert client.get(path, headers=auth["other"]).status_code == 404
        assert post(client, decision, {"decision": "accept"}, auth["other"]).status_code == 200
        assert client.get(path, headers=responsible).status_code == 404
        responsible = auth["other"]

    closed = post(client, path + "/status", {
        "status": "closed", "reason": "Kurmaca pilot takibi tamamlandı", "expected_revision": 0,
    }, responsible)
    assert closed.status_code == 200
    assert post(client, feedback_path, feedback, auth["patient"]).status_code == 409
    result = client.post(path + "/export", json={}, headers=responsible)
    assert result.status_code == 200
    with ZipFile(BytesIO(result.content)) as archive:
        report = json.loads(archive.read("takip.json"))
        assert report["followup"]["status"] == "closed"
        assert report["programs"][0]["id"] == program["id"]
        assert report["feedback"][0]["pain"] == 0


def test_care_transfer_requires_both_approvals_and_hides_previous_private_notes(context):
    client, app, auth, codes = context
    care_id = approved(context)
    path = f"/v1/relationships/{care_id}"
    with app.state.sessions() as db:
        target_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))

    assert client.get(path + "/transfer-targets", headers=auth["expert"]).json() == []
    assert post(client, path + "/transfers", {"target_id": target_id}, auth["expert"]).status_code == 422
    with app.state.sessions() as db:
        db.add(m.ClinicMember(clinic_id=codes[0]["clinic_id"], expert_id=target_id))
        db.commit()
    assert client.get(path + "/transfer-targets", headers=auth["expert"]).json() == [{"id": target_id, "name": "other"}]
    assert post(client, path + "/transfers", {"target_id": target_id}, auth["patient"]).status_code == 403

    reading = client.post(path + "/metrics", json={"name": "Diz açısı", "unit": "°"}, headers=auth["expert"]).json()
    assessment = {
        "occurred_at": (datetime.now(timezone.utc) - timedelta(minutes=1)).isoformat(),
        "values": [{"metric_id": reading["id"], "value": 40, "method": "Örnek ölçüm"}],
        "shared_note": "Örnek paylaşım", "private_note": "Örnek özel not",
    }
    assessment_id = post(client, path + "/assessments", assessment, auth["expert"]).json()["id"]
    item = f"/v1/assessments/{assessment_id}"
    revision = {**assessment, "private_note": "Düzeltilmiş özel not", "reason": "Kurmaca neden", "expected_revision": 1}
    assert client.put(item, json=revision, headers={**auth["expert"], "Idempotency-Key": str(uuid4())}).status_code == 200
    message = post(client, path + "/messages", {"body": "Kurmaca mesaj"}, auth["expert"]).json()
    plan = post(client, path + "/programs", program_body(), auth["expert"]).json()

    key = str(uuid4())
    requested = post(client, path + "/transfers", {"target_id": target_id}, auth["expert"], key)
    assert requested.status_code == 201
    assert post(client, path + "/transfers", {"target_id": target_id}, auth["expert"], key).json() == requested.json()
    assert post(client, path + "/transfers", {"target_id": target_id}, auth["expert"]).status_code == 409
    inbox = "/v1/care-transfers"
    decision = f"{inbox}/{requested.json()['id']}/decision"
    assert client.get(inbox, headers=auth["other"]).json() == []
    assert post(client, decision, {"decision": "accept"}, auth["other"]).status_code == 404
    assert post(client, decision, {"decision": "accept"}, auth["expert"]).status_code == 403
    assert post(client, decision, {"decision": "accept"}, auth["patient"]).json()["status"] == "pending_expert"
    pending = client.get(inbox, headers=auth["other"]).json()[0]
    assert pending["patient_name"] is None and pending["actions"] == ["accept", "reject"]
    assert client.get(path, headers=auth["other"]).status_code == 404
    assert client.get(path, headers=auth["expert"]).json()["expert_name"] == "expert"

    completed = post(client, decision, {"decision": "accept"}, auth["other"], key)
    assert completed.status_code == 200 and completed.json()["status"] == "completed"
    assert post(client, decision, {"decision": "accept"}, auth["other"], key).json() == completed.json()
    assert client.get(path, headers=auth["expert"]).status_code == 404
    assert post(client, path + "/messages", {"body": "Örnek"}, auth["expert"]).status_code == 404
    detail = client.get(path, headers=auth["other"]).json()
    assert detail["id"] == care_id and detail["expert_id"] == target_id
    assert detail["programs"][0]["history"][0]["id"] == plan["id"]
    assert detail["messages"][0]["id"] == message["id"] and detail["messages"][0]["sender_name"] == "expert"
    assert detail["assessments"][0]["shared_note"] == assessment["shared_note"]
    assert "private_note" not in detail["assessments"][0] and "can_correct" not in detail["assessments"][0]
    assert client.get(item + "/corrections", headers=auth["other"]).status_code == 403
    assert client.put(item, json=revision, headers={**auth["other"], "Idempotency-Key": str(uuid4())}).status_code == 403
    assert post(client, path + "/assessments", assessment, auth["other"]).status_code == 201
    assert len(client.get("/v1/relationships", headers=auth["patient"]).json()) == 1


def test_care_transfer_reject_cancel_closed_and_inactive_target(context):
    client, app, auth, codes = context
    care_id = approved(context)
    path = f"/v1/relationships/{care_id}"
    with app.state.sessions() as db:
        target_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
        db.add(m.ClinicMember(clinic_id=codes[0]["clinic_id"], expert_id=target_id))
        db.commit()

    def request_transfer():
        row = post(client, path + "/transfers", {"target_id": target_id}, auth["expert"])
        assert row.status_code == 201
        return f"/v1/care-transfers/{row.json()['id']}/decision"

    first = request_transfer()
    assert post(client, first, {"decision": "reject"}, auth["patient"]).json()["status"] == "rejected"
    second = request_transfer()
    assert post(client, second, {"decision": "cancel"}, auth["expert"]).json()["status"] == "cancelled"
    third = request_transfer()
    assert post(client, third, {"decision": "accept"}, auth["patient"]).status_code == 200
    assert post(client, path + "/status", {"status": "closed", "reason": "Kurmaca kapatma",
                                          "expected_revision": 0}, auth["expert"]).status_code == 200
    assert post(client, third, {"decision": "accept"}, auth["other"]).status_code == 409
    assert post(client, path + "/status", {"status": "approved", "reason": "Kurmaca açma",
                                          "expected_revision": 1}, auth["expert"]).status_code == 200
    fourth = request_transfer()
    assert post(client, fourth, {"decision": "accept"}, auth["patient"]).status_code == 200
    with app.state.sessions() as db:
        db.delete(db.get(m.ClinicMember, (codes[0]["clinic_id"], target_id)))
        db.commit()
    assert post(client, fourth, {"decision": "accept"}, auth["other"]).status_code == 404
    assert client.get("/v1/care-transfers", headers=auth["other"]).json() == []
    assert client.get(path, headers=auth["expert"]).json()["expert_name"] == "expert"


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


def test_clinic_team_keeps_patient_files_with_assigned_expert(context):
    client, _, auth, codes = context
    clinic_id = codes[0]["clinic_id"]
    team = f"/v1/clinics/{clinic_id}/team"
    invitations = f"{team}/invitations"
    email = {"email": "physio@example.com"}
    for role in ("other", "patient"):
        assert client.post(invitations, json=email, headers=auth[role]).status_code == 404
    first = client.post(invitations, json=email, headers=auth["expert"])
    latest = client.post(invitations, json=email, headers=auth["expert"])
    assert first.status_code == latest.status_code == 201
    details = {**email, "name": "Örnek fizyoterapist", "password": uuid4().hex}
    activation = "/v1/auth/activate"
    assert client.post(activation, json={**details, "invitation": first.json()["code"]}).status_code == 400
    details["invitation"] = latest.json()["code"]
    assert client.post(activation, json={**details, "email": "different@example.com"}).status_code == 400
    new_expert = client.post(activation, json=details)
    assert new_expert.status_code == 200
    staff = {"Authorization": "Bearer " + new_expert.json()["token"]}
    assert client.post(activation, json=details).status_code == 400
    assert client.get(team, headers=staff).status_code == 404
    assert client.post(invitations, json={"email": "second@example.com"}, headers=staff).status_code == 404
    assert client.get(team, headers=auth["expert"]).json() == [
        {"id": new_expert.json()["user"]["id"], "name": details["name"], **email}
    ]
    assert client.get("/v1/clinics", headers=staff).json() == [
        {"id": clinic_id, "name": "Denge", "specialty": "physiotherapy", "is_owner": False}
    ]
    assert client.get(f"/v1/exercises?clinic_id={clinic_id}", headers=staff).status_code == 200
    assert client.get(f"/v1/exercises?clinic_id={codes[1]['clinic_id']}", headers=staff).status_code == 404

    rotate = f"/v1/clinics/{clinic_id}/join-code"
    old_code = client.post(rotate, headers=staff).json()["code"]
    code = client.post(rotate, headers=staff).json()["code"]
    assert client.post(rotate, headers=auth["other"]).status_code == 404
    join = "/v1/relationships/join"
    assert client.post(join, json={"code": old_code}, headers=auth["patient"]).status_code == 400
    result = client.post(join, json={"code": code}, headers=auth["patient"])
    assert result.status_code == 200
    care = f"/v1/relationships/{result.json()['id']}"
    decision = {"decision": "approved"}
    assert client.get(care, headers=auth["patient"]).status_code == 403
    assert client.post(care + "/decision", json=decision, headers=auth["expert"]).status_code == 404
    assert client.post(care + "/decision", json=decision, headers=staff).status_code == 200
    assert client.get(care, headers=auth["expert"]).status_code == 404
    assert client.get("/v1/relationships", headers=auth["expert"]).json() == []
    assert client.get(care, headers=auth["patient"]).status_code == 200
    assert client.post(join, json={"code": codes[0]["join_code"]}, headers=auth["patient"]).status_code == 409

    attachment = client.post(
        care + "/attachments", files={"file": ("test.pdf", b"%PDF-1.7\nexample", "application/pdf")},
        headers=staff,
    )
    assert attachment.status_code == 201
    download = f"/v1/attachments/{attachment.json()['id']}"
    assert client.get(download, headers=auth["patient"]).status_code == 200
    assert client.get(download, headers=auth["expert"]).status_code == 404


def test_existing_expert_accepts_a_second_clinic_without_taking_patient_records(context):
    client, _, auth, codes = context
    own_care = approved(context)
    old_care = client.post("/v1/relationships/join", json={"code": codes[1]["join_code"]},
                           headers=auth["patient"]).json()["id"]
    assert client.post(f"/v1/relationships/{old_care}/decision", json={
        "decision": "approved",
    }, headers=auth["other"]).status_code == 200
    clinic_id = codes[0]["clinic_id"]
    invites = f"/v1/clinics/{clinic_id}/team/invitations"
    invited = client.post(invites, json={"email": "other@example.com"}, headers=auth["expert"])
    assert invited.status_code == 201, invited.text
    body = {"invitation": invited.json()["code"]}
    path = "/v1/clinics/team/accept"
    assert post(client, path, body, auth["patient"]).status_code == 403
    assert post(client, path, body, auth["expert"]).status_code == 400
    assert client.post("/v1/auth/activate", json={
        **body, "name": "Örnek uzman", "email": "other@example.com", "password": uuid4().hex,
    }).status_code == 409

    key = str(uuid4())
    result = post(client, path, body, auth["other"], key)
    assert result.status_code == 200 and result.json()["id"] == clinic_id
    assert post(client, path, body, auth["other"], key).json() == result.json()
    assert post(client, path, body, auth["other"]).status_code == 400
    assert client.post(invites, json={"email": "other@example.com"}, headers=auth["expert"]).status_code == 409

    clinics = client.get("/v1/clinics", headers=auth["other"]).json()
    assert {row["id"]: row["is_owner"] for row in clinics} == {
        clinic_id: False, codes[1]["clinic_id"]: True,
    }
    assert client.get(f"/v1/relationships/{old_care}", headers=auth["other"]).status_code == 200
    assert client.get(f"/v1/relationships/{own_care}", headers=auth["other"]).status_code == 404
    assert client.get(f"/v1/clinics/{clinic_id}/team", headers=auth["other"]).status_code == 404
    assert client.post(f"/v1/clinics/{clinic_id}/join-code", headers=auth["other"]).status_code == 200


def test_owner_revokes_pending_invite_without_exposing_codes_or_revoking_a_replacement(context):
    client, _, auth, codes = context
    path = f"/v1/clinics/{codes[0]['clinic_id']}/team/invitations"
    email = {"email": "invited@example.com"}
    first = client.post(path, json=email, headers=auth["expert"]).json()
    latest = client.post(path, json=email, headers=auth["expert"]).json()
    pending = client.get(path, headers=auth["expert"]).json()
    assert pending == [{**email, "expires_at": latest["expires_at"]}]
    assert client.get(path, headers=auth["other"]).status_code == 404
    assert post(client, path + "/revoke", pending[0], auth["other"]).status_code == 404
    assert post(client, path + "/revoke", {
        **email, "expires_at": first["expires_at"],
    }, auth["expert"]).status_code == 409
    assert client.get(path, headers=auth["expert"]).json() == pending

    key = str(uuid4())
    revoked = post(client, path + "/revoke", pending[0], auth["expert"], key)
    assert revoked.status_code == 200
    assert post(client, path + "/revoke", pending[0], auth["expert"], key).json() == {"ok": True}
    assert client.get(path, headers=auth["expert"]).json() == []
    assert client.post("/v1/auth/activate", json={
        **email, "invitation": latest["code"], "name": "Örnek Uzman", "password": uuid4().hex,
    }).status_code == 400


def test_clinic_departure_cancels_open_offer_and_revokes_only_that_membership(context):
    client, app, auth, codes = context
    clinic_id = codes[0]["clinic_id"]
    care = approved(context)
    with app.state.sessions() as db:
        target_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
        db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=target_id))
        db.commit()
    base = f"/v1/clinics/{clinic_id}"
    code = client.post(base + "/join-code", headers=auth["other"]).json()["code"]
    offer = post(client, f"/v1/relationships/{care}/transfers", {"target_id": target_id}, auth["expert"]).json()
    decision = f"/v1/care-transfers/{offer['id']}/decision"
    assert post(client, decision, {"decision": "accept"}, auth["patient"]).status_code == 200
    body = {"expert_id": target_id, "reason": "Kurmaca ekip ayrılığı"}
    endpoint = base + "/team/remove"
    assert post(client, endpoint, body, auth["patient"]).status_code == 404
    key = str(uuid4())
    assert post(client, endpoint, body, auth["expert"], key).json() == {"ok": True}
    assert post(client, endpoint, body, auth["expert"], key).json() == {"ok": True}
    assert client.get(base + "/team", headers=auth["expert"]).json() == []
    assert client.post(base + "/join-code", headers=auth["other"]).status_code == 404
    assert client.get(f"/v1/exercises?clinic_id={clinic_id}", headers=auth["other"]).status_code == 404
    assert client.post("/v1/relationships/join", json={"code": code}, headers=auth["patient"]).status_code == 400
    assert post(client, decision, {"decision": "accept"}, auth["other"]).status_code == 404
    assert client.get("/v1/care-transfers", headers=auth["patient"]).json()[0]["status"] == "cancelled"
    clinics = client.get("/v1/clinics", headers=auth["other"]).json()
    assert [clinic["id"] for clinic in clinics] == [codes[1]["clinic_id"]]
    with app.state.sessions() as db:
        departure = db.scalar(select(m.ClinicMemberDeparture))
        assert departure.clinic_id == clinic_id and departure.expert_id == target_id
        assert departure.reason == body["reason"]


def test_clinic_departure_blocks_open_or_archived_assignments(context):
    client, app, auth, codes = context
    clinic_id = codes[0]["clinic_id"]
    with app.state.sessions() as db:
        target_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
        db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=target_id))
        db.commit()
    base = f"/v1/clinics/{clinic_id}"
    code = client.post(base + "/join-code", headers=auth["other"]).json()["code"]
    care = client.post("/v1/relationships/join", json={"code": code}, headers=auth["patient"]).json()
    path = f"/v1/relationships/{care['id']}"
    endpoint = base + "/team/remove"
    body = {"expert_id": target_id, "reason": "Kurmaca ekip ayrılığı"}
    assert post(client, endpoint, body, auth["expert"]).status_code == 409
    assert post(client, endpoint, body, auth["other"]).status_code == 409
    assert client.post(path + "/decision", json={"decision": "approved"}, headers=auth["other"]).status_code == 200
    assert post(client, endpoint, body, auth["expert"]).status_code == 409
    assert post(client, path + "/status", {"status": "closed", "reason": "Kurmaca kapatma", "expected_revision": 0},
                auth["other"]).status_code == 200
    assert post(client, endpoint, body, auth["expert"]).status_code == 409
    assert client.get(path, headers=auth["other"]).json()["status"] == "closed"


def test_archived_followup_can_transfer_without_restoring_writes_then_member_can_leave(context):
    client, app, auth, codes = context
    clinic_id = codes[0]["clinic_id"]
    with app.state.sessions() as db:
        member_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
        owner_id = db.scalar(select(m.User.id).where(m.User.email == "expert@example.com"))
        db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=member_id))
        db.commit()
    base = f"/v1/clinics/{clinic_id}"
    code = client.post(base + "/join-code", headers=auth["other"]).json()["code"]
    care = client.post("/v1/relationships/join", json={"code": code}, headers=auth["patient"]).json()
    path = f"/v1/relationships/{care['id']}"
    assert client.post(path + "/decision", json={"decision": "approved"}, headers=auth["other"]).status_code == 200
    message = post(client, path + "/messages", {"body": "Kurmaca geçmiş mesaj"}, auth["other"]).json()

    def state_transition(status, revision):
        return post(client, path + "/status", {
            "status": status, "reason": "Kurmaca durum güncellemesi", "expected_revision": revision,
        }, auth["other"])

    def request_archived_transfer():
        created = post(client, path + "/transfers", {"target_id": owner_id}, auth["other"])
        assert created.status_code == 201, created.text
        return f"/v1/care-transfers/{created.json()['id']}/decision"

    assert state_transition("closed", 0).status_code == 200
    stale = request_archived_transfer()
    assert post(client, stale, {"decision": "accept"}, auth["patient"]).status_code == 200
    assert state_transition("approved", 1).status_code == 200
    assert post(client, stale, {"decision": "accept"}, auth["expert"]).status_code == 409
    assert state_transition("closed", 2).status_code == 200

    current = request_archived_transfer()
    assert post(client, current, {"decision": "accept"}, auth["patient"]).status_code == 200
    inbox = client.get("/v1/care-transfers", headers=auth["expert"]).json()
    assert inbox[0]["status"] == "pending_expert" and inbox[0]["care_closed"] is True
    assert client.get(path, headers=auth["expert"]).status_code == 404
    assert post(client, current, {"decision": "accept"}, auth["expert"]).json()["status"] == "completed"
    assert client.get(path, headers=auth["other"]).status_code == 404
    for party in ("patient", "expert"):
        detail = client.get(path, headers=auth[party]).json()
        assert detail["id"] == care["id"] and detail["status"] == "closed" and detail["expert_id"] == owner_id
        assert detail["messages"][0]["id"] == message["id"] and detail["messages"][0]["sender_name"] == "other"
        assert "closed_reason" not in detail
        assert post(client, path + "/messages", {"body": "Kurmaca yeni mesaj"}, auth[party]).status_code == 409
    assert post(client, base + "/team/remove", {
        "expert_id": member_id, "reason": "Kurmaca ayrılış",
    }, auth["other"]).status_code == 200


def test_member_can_leave_and_a_rejected_patient_can_request_the_remaining_expert(context):
    client, app, auth, codes = context
    clinic_id = codes[0]["clinic_id"]
    with app.state.sessions() as db:
        target_id = db.scalar(select(m.User.id).where(m.User.email == "other@example.com"))
        owner_id = db.scalar(select(m.User.id).where(m.User.email == "expert@example.com"))
        db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=target_id))
        db.commit()
    base = f"/v1/clinics/{clinic_id}"
    code = client.post(base + "/join-code", headers=auth["other"]).json()["code"]
    care = client.post("/v1/relationships/join", json={"code": code}, headers=auth["patient"]).json()
    path = f"/v1/relationships/{care['id']}"
    assert client.post(path + "/decision", json={"decision": "rejected"}, headers=auth["other"]).status_code == 200
    endpoint = base + "/team/remove"
    reason = "Kurmaca ayrılık"
    assert post(client, endpoint, {"expert_id": owner_id, "reason": reason}, auth["other"]).status_code == 404
    assert post(client, endpoint, {"expert_id": owner_id, "reason": reason}, auth["expert"]).status_code == 409
    assert post(client, endpoint, {"expert_id": target_id, "reason": reason}, auth["other"]).status_code == 200
    assert client.get(path, headers=auth["other"]).status_code == 404
    assert client.get("/v1/relationships", headers=auth["other"]).json() == []
    new = client.post("/v1/relationships/join", json={"code": codes[0]["join_code"]}, headers=auth["patient"])
    assert new.status_code == 200
    assert new.json()["id"] == care["id"] and new.json()["expert_id"] == owner_id
    assert new.json()["status"] == "pending"


def test_exercise_templates_are_clinic_scoped_and_keep_assigned_programs(context):
    client, app, auth, codes = context
    clinic_id, other_clinic = (code["clinic_id"] for code in codes)
    path = f"/v1/clinics/{clinic_id}/exercise-templates"
    body = {"title": "Örnek Boyun", "weekdays": [3, 1], "items": [
        {"exercise_id": "eftr-neck-rotation", "sets": 2, "repetitions": 8},
    ]}
    assert client.get(path, headers=auth["patient"]).status_code == 404
    assert client.get(path, headers=auth["other"]).status_code == 404
    assert post(client, path, {**body, "note": "Takibe özel örnek not"}, auth["expert"]).status_code == 422
    assert post(client, path, {**body, "items": [
        {**body["items"][0], "note": "Göreve özel örnek not"},
    ]}, auth["expert"]).status_code == 422
    assert post(client, path, {**body, "starts_on": "2026-01-01"}, auth["expert"]).status_code == 422

    exercise = post(client, "/v1/exercises", {
        "clinic_id": other_clinic, "name": "Başka klinik hareketi", "description": "Örnek içerik.",
    }, auth["other"])
    assert exercise.status_code == 201
    assert post(client, path, {**body, "items": [
        {"exercise_id": exercise.json()["id"]},
    ]}, auth["expert"]).status_code == 422

    key = str(uuid4())
    created = post(client, path, body, auth["expert"], key)
    assert created.status_code == 201
    assert post(client, path, body, auth["expert"], key).json() == created.json()
    template_id = created.json()["id"]
    with app.state.sessions() as db:
        expert = db.scalar(select(m.User).where(m.User.email == "other@example.com"))
        db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=expert.id))
        db.commit()

    listing = client.get(path, params={"q": "ornek boyun"}, headers=auth["other"]).json()
    assert listing == {"items": [{"id": template_id, "title": body["title"], "item_count": 1,
                                  "can_delete": False}], "next_offset": None}
    detail = f"{path}/{template_id}"
    assert client.get(f"/v1/clinics/{other_clinic}/exercise-templates/{template_id}", headers=auth["other"]).status_code == 404
    loaded = client.get(detail, headers=auth["other"]).json()
    assert loaded["weekdays"] == [1, 3]
    assert loaded["items"][0]["name"] == "Boyun rotasyonu"
    assert loaded["items"][0]["sets"] == 2
    assert "id" not in loaded["items"][0]
    assert "note" not in loaded["items"][0]
    assert client.delete(detail, headers=auth["other"]).status_code == 403

    care_id = approved(context)
    assignment = post(client, f"/v1/relationships/{care_id}/programs", {
        **program_body(), "weekdays": loaded["weekdays"], "items": loaded["items"],
        "note": "Örnek hastaya özel açıklama",
    }, auth["expert"])
    assert assignment.status_code == 201, assignment.text
    assert client.delete(detail, headers=auth["expert"]).status_code == 204
    assert client.get(detail, headers=auth["expert"]).status_code == 404
    care = client.get(f"/v1/relationships/{care_id}", headers=auth["patient"]).json()
    program = care["programs"][0]
    assert program["items"][0]["id"] == assignment.json()["items"][0]["id"]
    assert program["history"][0]["note"] == "Örnek hastaya özel açıklama"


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
    assert post(client, path, {**feedback, "program_revision": 2, "expected_revision": 2}, auth["patient"]).status_code == 409
    assert client.put(f"/v1/programs/{program['id']}", json=revision_body, headers={**auth["expert"], "Idempotency-Key": str(uuid4())}).status_code == 409
    with app.state.sessions() as db:
        assert len(db.scalars(select(m.ProgramRevision)).all()) == 2


def test_current_exercise_count_respects_dates_and_program_kind(context):
    client, app, auth, _ = context
    care = approved(context)
    today = datetime.now(ZoneInfo("Europe/Istanbul")).date()
    with app.state.sessions() as db:
        for kind, active, starts, ends in (
            ("exercise", True, -2, 0),
            ("exercise", True, 0, None),
            ("exercise", True, -4, -1),
            ("exercise", True, 1, None),
            ("exercise", False, -2, None),
            ("nutrition", True, -2, None),
        ):
            db.add(m.Program(
                relationship_id=care, title="Kurmaca örnek program", kind=kind, active=active,
                starts_on=(today + timedelta(days=starts)).isoformat(),
                ends_on=None if ends is None else (today + timedelta(days=ends)).isoformat(),
                weekdays=[1], items=[],
            ))
        db.commit()
    rows = client.get("/v1/relationships", headers=auth["expert"]).json()
    approved_row = next(row for row in rows if row["id"] == care)
    assert approved_row["active_program_count"] == 5
    assert approved_row["current_exercise_count"] == 2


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


def test_assessment_corrections_preserve_private_history_and_reject_stale_writes(context):
    client, app, auth, _ = context
    care = approved(context)
    metric = client.post(f"/v1/relationships/{care}/metrics", json={
        "name": "Örnek rotasyon", "unit": "°",
    }, headers=auth["expert"]).json()
    base = {
        "occurred_at": (datetime.now(timezone.utc) - timedelta(minutes=1)).isoformat(),
        "values": [{"metric_id": metric["id"], "value": 18, "method": "Gonyometre"}],
        "private_note": "Eski özel örnek not",
    }
    created = post(client, f"/v1/relationships/{care}/assessments", base, auth["expert"])
    assert created.status_code == 201 and created.json()["revision"] == 1
    path = f"/v1/assessments/{created.json()['id']}"
    history = path + "/corrections"
    changed = {
        **base, "values": [{**base["values"][0], "value": 0}],
        "private_note": "Yeni özel örnek not", "shared_note": "Güncel paylaşılan örnek not",
        "reason": "Ölçüm girişini düzelttim.", "expected_revision": 1,
    }
    key = str(uuid4())
    headers = {**auth["expert"], "Idempotency-Key": key}
    assert client.put(path, json={**changed, "reason": ""}, headers=headers).status_code == 422
    for role, code in (("patient", 403), ("other", 404)):
        assert client.put(path, json=changed, headers={**auth[role], "Idempotency-Key": key}).status_code == code
        assert client.get(history, headers=auth[role]).status_code == code
    correction = client.put(path, json=changed, headers=headers)
    assert correction.status_code == 200 and correction.json()["revision"] == 2
    assert client.put(path, json=changed, headers=headers).json() == correction.json()

    new_headers = {**auth["expert"], "Idempotency-Key": str(uuid4())}
    assert client.put(path, json={**changed, "reason": "Eski form"}, headers=new_headers).status_code == 409
    assert client.put(path, json={**changed, "expected_revision": 2}, headers=new_headers).status_code == 422
    later = {**changed, "expected_revision": 2, "shared_note": "Son paylaşılan örnek not"}
    assert client.put(path, json=later, headers=new_headers).json()["revision"] == 3
    versions = client.get(history, headers=auth["expert"]).json()
    assert [entry["revision"] for entry in versions] == [3, 2]
    assert versions[0]["previous"]["values"][0]["value"] == 0
    assert versions[1]["previous"]["values"][0]["value"] == 18
    assert versions[1]["previous"]["private_note"] == base["private_note"]
    assert versions[1]["reason"] == changed["reason"] and versions[1]["expert_name"] == "expert"
    private = client.get(f"/v1/relationships/{care}", headers=auth["expert"]).json()["assessments"]
    assert len(private) == 1 and private[0]["revision"] == 3
    patient = client.get(f"/v1/relationships/{care}", headers=auth["patient"]).json()["assessments"]
    assert len(patient) == 1 and patient[0]["values"][0]["value"] == 0
    assert patient[0]["shared_note"] == later["shared_note"]
    assert "private_note" not in patient[0] and "revision" not in patient[0]
    with app.state.sessions() as db:
        event = db.scalar(select(m.AuditEntry).where(m.AuditEntry.action == "assessment.corrected"))
        assert event.actor_id == versions[1]["expert_id"] and event.entity_id == created.json()["id"]


def test_care_closure_keeps_history_and_blocks_writes_until_reopened(context):
    client, _, auth, codes = context
    care = approved(context)
    path = f"/v1/relationships/{care}"
    created = post(client, path + "/programs", program_body(), auth["expert"])
    assert created.status_code == 201
    program = created.json()
    document = client.post(path + "/attachments", files={
        "file": ("example.pdf", b"%PDF-1.7\nexample", "application/pdf"),
    }, headers=auth["expert"])
    assert document.status_code == 201
    attachment = "/v1/attachments/" + document.json()["id"]
    message = {"body": "Eski kurmaca mesaj"}
    assert post(client, path + "/messages", message, auth["patient"]).status_code == 201

    close = {"status": "closed", "reason": "Örnek takip tamamlandı.", "expected_revision": 0}
    assert post(client, path + "/status", close, auth["patient"]).status_code == 403
    assert post(client, path + "/status", close, auth["other"]).status_code == 404
    key = str(uuid4())
    closed = post(client, path + "/status", close, auth["expert"], key)
    assert closed.status_code == 200, closed.text
    assert closed.json()["status_revision"] == 1
    assert post(client, path + "/status", close, auth["expert"], key).json() == closed.json()

    for role in ("patient", "expert"):
        archive = client.get(path, headers=auth[role]).json()
        assert archive["status"] == "closed" and archive["closed_at"]
        assert archive["programs"][0]["id"] == program["id"]
        assert archive["messages"][0]["attachment_id"] == document.json()["id"]
        assert archive["messages"][-1]["body"] == message["body"]
        assert archive["current_exercise_count"] == 0
        assert "height_cm" not in archive
        assert client.get(attachment, headers=auth[role]).status_code == 200
    assert "closed_reason" not in client.get(path, headers=auth["patient"]).json()
    assert client.get(attachment, headers=auth["other"]).status_code == 404
    assert post(client, path + "/programs", program_body(), auth["expert"]).status_code == 409
    assert post(client, path + "/messages", message, auth["patient"]).status_code == 409
    assert client.post(path + "/attachments", files={
        "file": ("example.pdf", b"%PDF-1.7\nexample", "application/pdf"),
    }, headers=auth["patient"]).status_code == 409
    feedback = {
        "item_id": program["items"][0]["id"], "program_revision": 1, "state": "completed",
        "scheduled_on": datetime.now(ZoneInfo("Europe/Istanbul")).date().isoformat(),
    }
    assert post(client, f"/v1/programs/{program['id']}/completions", feedback, auth["patient"]).status_code == 409

    rejoin = client.post("/v1/relationships/join", json={"code": codes[0]["join_code"]}, headers=auth["patient"])
    assert rejoin.json()["id"] == care and rejoin.json()["status"] == "closed"
    reopen = {"status": "approved", "reason": "Örnek takip yeniden gerekli.", "expected_revision": 1}
    assert post(client, path + "/status", {**reopen, "expected_revision": 0}, auth["expert"]).status_code == 409
    assert post(client, path + "/status", reopen, auth["expert"]).json()["status_revision"] == 2
    assert post(client, path + "/messages", {"body": "Yeni kurmaca mesaj"}, auth["patient"]).status_code == 201
    history = client.get(path + "/status-history", headers=auth["expert"]).json()
    assert [event["status"] for event in history] == ["approved", "closed"]
    assert history[-1]["reason"] == close["reason"]
    assert client.get(path + "/status-history", headers=auth["patient"]).status_code == 403


def test_messages_unread_files_and_cross_clinic_access(context):
    client, _, auth, _ = context
    care = approved(context)
    before = client.get("/v1/message-updates", headers=auth["patient"]).json()["cursor"]
    file = client.post(f"/v1/relationships/{care}/attachments", files={"file": ("../../rapor.pdf", b"%PDF-1.7\nexample", "application/pdf")}, headers=auth["expert"])
    assert file.status_code == 201, file.text
    assert file.json()["filename"] == "rapor.pdf"
    file_path = "/v1/attachments/" + file.json()["id"]
    assert client.get(file_path, headers=auth["patient"]).content.startswith(b"%PDF-")
    assert client.get(file_path, headers=auth["other"]).status_code == 404
    assert client.get(file_path).status_code == 401
    assert client.get("/v1/message-updates", headers=auth["patient"], params={"cursor": before}).json()["cursor"] != before
    summary = client.get("/v1/relationships", headers=auth["patient"]).json()[0]
    assert summary["unread"] == 1
    assert summary["last_message_kind"] == "file" and summary["attachment_count"] == 1
    shared = client.get(f"/v1/relationships/{care}", headers=auth["patient"]).json()["messages"]
    assert len(shared) == 1 and shared[0]["attachment_id"] == file.json()["id"]
    assert client.post(f"/v1/relationships/{care}/seen", json={"message_id": shared[0]["id"]}, headers=auth["patient"]).status_code == 200
    body = {"body": "Örnek ileti", "attachment_id": file.json()["id"]}
    sent = post(client, f"/v1/relationships/{care}/messages", body, auth["expert"])
    assert sent.status_code == 201
    assert client.get("/v1/relationships", headers=auth["patient"]).json()[0]["unread"] == 1
    client.post(f"/v1/relationships/{care}/seen", json={"message_id": sent.json()["id"]}, headers=auth["patient"])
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


def test_profile_photo_is_private_reencoded_and_removable(context):
    from io import BytesIO
    from PIL import Image
    client, _, auth, _ = context
    approved(context)
    patient = client.get("/v1/auth/me", headers=auth["patient"]).json()
    image = BytesIO()
    Image.new("RGB", (800, 800), (60, 120, 100)).save(image, format="PNG")
    result = client.post("/v1/profile-photo", files={"file": ("avatar.png", image.getvalue(), "image/png")}, headers=auth["patient"])
    assert result.status_code == 201
    path = "/v1/profile-photo/" + patient["id"]
    response = client.get(path, headers=auth["expert"])
    assert response.status_code == 200
    with Image.open(BytesIO(response.content)) as output:
        assert output.format == "JPEG" and output.width == 640
        assert not output.getexif()
    assert client.get(path, headers=auth["other"]).status_code == 404
    assert client.get(path).status_code == 401
    assert client.get("/v1/auth/me", headers=auth["patient"]).json()["photo_version"]
    assert client.post("/v1/profile-photo", files={"file": ("fake.png", b"not an image", "image/png")}, headers=auth["patient"]).status_code == 415
    assert client.delete("/v1/profile-photo", headers=auth["patient"]).status_code == 200
    assert client.get(path, headers=auth["patient"]).status_code == 404


def test_password_whitespace_is_preserved(context):
    client, _, _, _ = context
    password = "  " + uuid4().hex + "  "
    result = client.post("/v1/auth/register", json={"email": "space@example.com", "name": "Örnek Kişi", "password": password})
    assert result.status_code == 201
    assert client.post("/v1/auth/login", json={"email": "space@example.com", "password": password}).status_code == 200
    assert client.post("/v1/auth/login", json={"email": "space@example.com", "password": password.strip()}).status_code == 401


def test_library_media_requires_assignment_and_stays_in_clinic(context):
    from io import BytesIO
    from PIL import Image
    client, _, auth, codes = context
    care = approved(context)
    image = BytesIO()
    Image.new("RGB", (12, 12), (20, 110, 80)).save(image, format="PNG")
    uploaded = client.post(f"/v1/clinics/{codes[0]['clinic_id']}/media", files={"file": ("hareket.png", image.getvalue())}, headers=auth["expert"])
    assert uploaded.status_code == 201, uploaded.text
    assert client.post(f"/v1/clinics/{codes[0]['clinic_id']}/media", files={"file": ("broken.png", b"\x89PNG\r\n\x1a\ninvalid")}, headers=auth["expert"]).status_code == 415
    media = uploaded.json()["id"]
    path = f"/v1/library-media/{media}"
    assert client.get(path, headers=auth["patient"]).status_code == 404
    assert client.get(path, headers=auth["other"]).status_code == 404
    body = program_body()
    body["items"][0]["media_id"] = media
    assert post(client, f"/v1/relationships/{care}/programs", body, auth["expert"]).status_code == 201
    assert client.get(path, headers=auth["patient"]).status_code == 200
    assert client.get(path + "/info", headers=auth["patient"]).json()["mime_type"] == "image/png"
    assert client.get(path, headers={**auth["patient"], "Range": "bytes=0-7"}).status_code == 206
    other_care = client.post("/v1/relationships/join", json={"code": codes[1]["join_code"]}, headers=auth["patient"]).json()["id"]
    client.post(f"/v1/relationships/{other_care}/decision", json={"decision": "approved"}, headers=auth["other"])
    assert post(client, f"/v1/relationships/{other_care}/programs", body, auth["other"]).status_code == 422
    assert client.get(f"/v1/clinics/{codes[0]['clinic_id']}/media", headers=auth["patient"]).status_code == 404


def test_request_size_is_rejected_before_body_parsing(context):
    client, _, auth, _ = context
    response = client.post("/v1/profile-photo", content=b"", headers={**auth["patient"], "Content-Length": str(27 * 1024 * 1024)})
    assert response.status_code == 413


def test_parallel_login_attempts_cannot_lose_the_counter(context):
    client, _, _, _ = context
    def attempt(_):
        return client.post("/v1/auth/login", json={"email": "parallel@example.com", "password": "wrong"}).status_code
    with ThreadPoolExecutor(max_workers=4) as pool:
        results = list(pool.map(attempt, range(12)))
    assert results.count(401) == 8
    assert results.count(429) == 4


def test_custom_exercise_library_keeps_content_without_patient_parameters(context):
    client, _, auth, codes = context
    body = {"clinic_id": codes[0]["clinic_id"], "name": "Uzmanın hareketi", "description": "Uygulama açıklaması"}
    key = str(uuid4())
    first = post(client, "/v1/exercises", body, auth["expert"], key)
    assert first.status_code == 201
    assert post(client, "/v1/exercises", body, auth["expert"], key).json()["id"] == first.json()["id"]
    library = client.get(f"/v1/exercises?clinic_id={codes[0]['clinic_id']}", headers=auth["expert"]).json()
    custom = [entry for entry in library if entry['id'] == first.json()['id']]
    assert len(custom) == 1
    assert "sets" not in custom[0] and "note" not in custom[0]
    assert post(client, "/v1/exercises", body, auth["other"]).status_code == 404


def test_exercise_resources_are_validated_scoped_and_versioned(context):
    client, _, auth, codes = context
    care = approved(context)
    body = program_body()
    body['items'] = [{'name': 'Boyun rotasyonu', 'exercise_id': 'eftr-neck-rotation', 'diagram_key': 'untrusted', 'source_url': 'https://invalid.example/'}]
    created = post(client, f'/v1/relationships/{care}/programs', body, auth['expert'])
    assert created.status_code == 201, created.text
    program = created.json()
    item = program['items'][0]
    assert item['diagram_key'] == 'neck_rotation'
    assert item['video_url'] == 'https://www.youtube.com/watch?v=bDx2vHLjtWI'
    assert item['source_url'].startswith('https://www.southwest-burncare-network.nhs.uk/')
    invalid = {**body, 'items': [{'name': 'Hareket', 'video_url': 'https://youtube.com.evil.example/watch?v=bDx2vHLjtWI'}]}
    assert post(client, f'/v1/relationships/{care}/programs', invalid, auth['expert']).status_code == 422
    custom = post(client, '/v1/exercises', {'clinic_id': codes[0]['clinic_id'], 'name': 'Özel hareket', 'description': 'Örnek açıklama', 'video_url': 'https://youtu.be/24Qy51fu-TU'}, auth['expert'])
    assert custom.status_code == 201
    assert custom.json()['video_url'] == 'https://www.youtube.com/watch?v=24Qy51fu-TU'
    other_care = client.post('/v1/relationships/join', json={'code': codes[1]['join_code']}, headers=auth['patient']).json()['id']
    assert client.post(f'/v1/relationships/{other_care}/decision', json={'decision': 'approved'}, headers=auth['other']).status_code == 200
    foreign = {**body, 'items': [{'name': 'Yetkisiz hareket', 'exercise_id': custom.json()['id']}]}
    assert post(client, f'/v1/relationships/{other_care}/programs', foreign, auth['other']).status_code == 422
    revised = {**body, 'expected_revision': 1, 'items': [{**item, 'video_url': 'https://www.youtube.com/watch?v=24Qy51fu-TU'}]}
    assert client.put(f'/v1/programs/{program["id"]}', json=revised, headers={**auth['expert'], 'Idempotency-Key': str(uuid4())}).status_code == 200
    detail = client.get(f'/v1/relationships/{care}', headers=auth['patient']).json()
    saved = next(row for row in detail['programs'] if row['id'] == program['id'])
    assert saved['history'][0]['items'][0]['video_url'] == 'https://www.youtube.com/watch?v=bDx2vHLjtWI'


def test_read_receipt_does_not_acknowledge_messages_outside_loaded_snapshot(context):
    client, _, auth, _ = context
    care = approved(context)
    path = f"/v1/relationships/{care}"
    first = post(client, path + "/messages", {"body": "Yüklenen ilk mesaj"}, auth["expert"]).json()
    second = post(client, path + "/messages", {"body": "Henüz yüklenmeyen mesaj"}, auth["expert"]).json()
    assert client.post(path + "/seen", json={"message_id": first["id"]}, headers=auth["patient"]).status_code == 200
    assert client.get("/v1/relationships", headers=auth["patient"]).json()[0]["unread"] == 1
    assert client.post(path + "/seen", json={"message_id": second["id"]}, headers=auth["patient"]).status_code == 200
    assert client.post(path + "/seen", json={"message_id": first["id"]}, headers=auth["patient"]).status_code == 200
    assert client.get("/v1/relationships", headers=auth["patient"]).json()[0]["unread"] == 0
