from datetime import datetime, timedelta, timezone
from types import SimpleNamespace
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from eftr import models as m
from eftr.app import create_app
from eftr.cli import create_clinic
from eftr.database import create_database
from eftr.push_worker import deliver_one, fcm_sender, prune_expired_devices, retry_delay
from eftr.schema import upgrade_schema
from eftr.security import digest


@pytest.fixture(params=["sqlite", "postgresql"])
def clinic(tmp_path, monkeypatch, request):
    monkeypatch.setenv("EFTR_PUSH_ENABLED", "1")
    url = f"sqlite:///{tmp_path / 'push.db'}"
    if request.param == "postgresql":
        url = request.getfixturevalue("isolated_postgres")
        engine, _ = create_database(url)
        try:
            upgrade_schema(engine)
        finally:
            engine.dispose()
    app = create_app(url, tmp_path)
    expert = {"email": "eftr-kabul-uzman@example.com", "password": uuid4().hex}
    with app.state.sessions() as db:
        invitation = create_clinic(db, "Kurmaca FTR", "physiotherapy", expert["email"])
        db.commit()
    with TestClient(app) as client:
        def login(route, payload, platform):
            response = client.post("/v1/auth/" + route, json=payload,
                                   headers={"X-EFTR-Platform": platform})
            assert response.status_code in (200, 201)
            return {"Authorization": "Bearer " + response.json()["token"]}

        desktop = login("activate", {**expert, "name": "Kurmaca Uzman",
                                     "invitation": invitation["invitation"]}, "windows")
        expert_phone = login("login", expert, "ios")
        patient = login("register", {"name": "Kurmaca Hasta", "email": "hasta@example.com",
                                      "password": uuid4().hex}, "android")
        other = login("register", {"name": "Kurmaca Diğer", "email": "diger@example.com",
                                    "password": uuid4().hex}, "android")
        joined = client.post("/v1/relationships/join", json={"code": invitation["join_code"]}, headers=patient)
        assert joined.status_code == 200
        path = f"/v1/relationships/{joined.json()['id']}"
        assert client.post(path + "/decision", json={"decision": "approved"}, headers=desktop).status_code == 200
        yield client, app.state.sessions, path, desktop, expert_phone, patient, other
    app.state.engine.dispose()


def register(client, auth, token):
    response = client.put("/v1/push-device", json={"installation_id": token}, headers=auth)
    assert response.status_code == 200


def send(client, path, auth, key=None):
    response = client.post(path + "/messages", json={"body": "Kurmaca sağlık mesajı"},
                           headers={**auth, "Idempotency-Key": key or str(uuid4())})
    assert response.status_code == 201
    return response.json()["id"]


def test_device_delivery_is_scoped_idempotent_and_retried(clinic):
    client, sessions, path, desktop, expert_phone, patient, other = clinic
    patient_token, expert_token, other_token = (uuid4().hex for _ in range(3))
    assert client.get("/v1/push-device", headers=desktop).json()["available"] is False
    assert client.put("/v1/push-device", headers=desktop, json={"installation_id": patient_token}).status_code == 403
    register(client, patient, patient_token)
    register(client, expert_phone, expert_token)
    register(client, other, other_token)
    assert client.get("/v1/push-device", headers=patient).json() == {"available": True, "registered": True}

    key = str(uuid4())
    assert send(client, path, desktop, key) == send(client, path, desktop, key)
    sent = []
    assert deliver_one(sessions, lambda token: (sent.append(token) or "sent", 0))
    assert not deliver_one(sessions, lambda token: (sent.append(token) or "sent", 0))
    assert sent == [patient_token]

    send(client, path, patient)
    assert deliver_one(sessions, lambda token: (sent.append(token) or "retry", 300))
    assert sent[-1] == expert_token
    assert not deliver_one(sessions, lambda token: (sent.append(token) or "sent", 0))
    with sessions() as db:
        delivery = db.scalar(select(m.PushDelivery))
        assert delivery.attempts == 1 and delivery.lease_until is None
        assert (datetime.fromisoformat(delivery.available_at) - datetime.now(timezone.utc)).total_seconds() > 290
        delivery.available_at = m.timestamp()
        db.commit()
    assert deliver_one(sessions, lambda token: (sent.append(token) or "sent", 0))
    assert sent == [patient_token, expert_token, expert_token]
    assert not deliver_one(sessions, lambda _: ("sent", 0))

    message_id = send(client, path, desktop)
    assert client.post(path + "/seen", json={"message_id": message_id}, headers=patient).status_code == 200
    assert deliver_one(sessions, lambda _: pytest.fail("Okunmuş mesaja bildirim gitti."))
    assert not deliver_one(sessions, lambda _: ("sent", 0))


def test_uploaded_patient_file_queues_one_notification_for_expert(clinic):
    client, sessions, path, desktop, expert_phone, patient, other = clinic
    expert_token, patient_token, other_token = (uuid4().hex for _ in range(3))
    register(client, expert_phone, expert_token)
    register(client, patient, patient_token)
    register(client, other, other_token)
    before = client.get("/v1/message-updates", headers=desktop).json()["cursor"]
    uploaded = client.post(path + "/attachments", files={
        "file": ("kurmaca.pdf", b"%PDF-1.7\nKurmaca", "application/pdf"),
    }, headers=patient)
    assert uploaded.status_code == 201
    summary = client.get("/v1/relationships", headers=desktop).json()[0]
    assert summary["unread"] == 1 and summary["last_message_kind"] == "file"
    assert client.get("/v1/message-updates", headers=desktop, params={"cursor": before}).json()["cursor"] != before
    sent = []
    assert deliver_one(sessions, lambda token: (sent.append(token) or "sent", 0))
    assert sent == [expert_token]
    assert not deliver_one(sessions, lambda _: pytest.fail("Fazladan dosya bildirimi gitti."))

def test_queued_delivery_loses_access_on_logout_close_and_expiry(clinic):
    client, sessions, path, desktop, expert_phone, patient, other = clinic
    token = uuid4().hex
    register(client, patient, token)
    send(client, path, desktop)
    assert client.post("/v1/auth/logout", headers=patient).status_code == 200
    assert not deliver_one(sessions, lambda _: pytest.fail("Çıkış yapılan cihaza bildirim gitti."))

    register(client, expert_phone, token)
    with sessions() as db:
        expert_id = db.get(m.LoginSession, digest(expert_phone["Authorization"][7:])).user_id
        care = db.get(m.CareRelationship, path.rsplit("/", 1)[1])
        message = m.Message(relationship_id=care.id, sender_id=care.patient_id, body="Kurmaca")
        db.add(message)
        db.flush()
        db.add(m.PushDelivery(message_id=message.id, token_hash=digest(expert_phone["Authorization"][7:])))
        care.status = "closed"
        db.commit()
        assert care.expert_id == expert_id
    assert deliver_one(sessions, lambda _: pytest.fail("Kapalı takip için bildirim gitti."))
    with sessions() as db:
        session = db.get(m.LoginSession, digest(expert_phone["Authorization"][7:]))
        session.expires_at = (datetime.now(timezone.utc) - timedelta(minutes=1)).isoformat()
        db.commit()
    prune_expired_devices(sessions)
    with sessions() as db:
        assert db.get(m.PushDevice, digest(expert_phone["Authorization"][7:])) is None


def test_token_rotation_and_unregistered_provider_result(clinic):
    client, sessions, path, desktop, expert_phone, patient, other = clinic
    token, replacement = uuid4().hex, uuid4().hex
    register(client, patient, token)
    send(client, path, desktop)
    register(client, patient, replacement)
    sent = []
    assert deliver_one(sessions, lambda value: (sent.append(value) or "unregistered", 0))
    assert sent == [replacement]
    assert client.get("/v1/push-device", headers=patient).json()["registered"] is False
    assert not deliver_one(sessions, lambda _: pytest.fail("Geçersiz cihaza bildirim gitti."))

    register(client, patient, token)
    send(client, path, desktop)
    register(client, other, token)
    assert client.get("/v1/push-device", headers=patient).json()["registered"] is False
    assert not deliver_one(sessions, lambda _: pytest.fail("Başka hesaba geçmiş cihaza bildirim gitti."))


def test_fcm_payload_contains_no_clinical_information():
    class Provider:
        def post(self, url, **kwargs):
            assert url == "https://fcm.googleapis.com/v1/projects/eftr-test/messages:send"
            message = kwargs["json"]["message"]
            assert message["fid"] == "fake-device-token"
            assert message["notification"] == {"title": "E-FTR", "body": "Yeni mesajınız var."}
            assert "data" not in message
            return SimpleNamespace(ok=False, status_code=404, json=lambda: {
                "error": {"details": [{"@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError",
                                       "errorCode": "UNREGISTERED"}]},
            })

    assert fcm_sender("eftr-test", Provider())("fake-device-token") == ("unregistered", 0)
    assert retry_delay("300") == 300
    assert retry_delay("invalid") == 0
