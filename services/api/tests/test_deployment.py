import sys
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError
from uvicorn.middleware.proxy_headers import ProxyHeadersMiddleware

from eftr.app import create_app
from eftr import models as m
from eftr.cli import create_clinic, main
from eftr.database import create_database
from eftr.schema import upgrade_schema
from eftr.security import passwords


def synthetic_sender(*_message):
    pass


def test_production_rejects_sqlite_and_demo_setup(tmp_path, monkeypatch):
    monkeypatch.setenv("EFTR_MODE", "production")
    directory = tmp_path / "live"
    monkeypatch.setenv("EFTR_DATA_DIR", str(directory))
    monkeypatch.setenv("EFTR_PUBLIC_URL", "https://eftr.example.com")
    monkeypatch.setenv("EFTR_DATABASE_URL", f"sqlite:///{directory / 'eftr.db'}")
    with pytest.raises(RuntimeError, match="PostgreSQL"):
        create_app(email_sender=synthetic_sender)
    monkeypatch.setattr(sys, "argv", ["eftr.cli", "seed-demo", "--output", str(directory / "accounts.json")])
    with pytest.raises(SystemExit, match="örnek veri kurulumu kapalı"):
        main()
    monkeypatch.setattr(sys, "argv", [
        "eftr.cli", "create-clinic", "--name", "Kurmaca Klinik",
        "--specialty", "physiotherapy", "--email", "uzman@example.com",
        "--output", str(directory / "invitation.json"),
    ])
    with pytest.raises(RuntimeError, match="PostgreSQL"):
        main()
    monkeypatch.setattr(sys, "argv", [
        "eftr.cli", "create-clinic", "--name", "Kurmaca Beslenme",
        "--specialty", "nutrition", "--email", "ornek@example.com",
        "--output", str(directory / "invitation.json"),
    ])
    with pytest.raises(SystemExit, match="yalnız FTR kliniği"):
        main()
    assert not directory.exists()


def test_production_accepts_only_the_configured_https_host(tmp_path, monkeypatch, isolated_postgres):
    directory = tmp_path / "service"
    monkeypatch.setenv("EFTR_MODE", "production")
    monkeypatch.setenv("EFTR_DATABASE_URL", isolated_postgres)
    monkeypatch.delenv("EFTR_DATA_DIR", raising=False)
    monkeypatch.setenv("EFTR_PUBLIC_URL", "https://eftr.example.com")
    with pytest.raises(RuntimeError, match="EFTR_DATA_DIR"):
        create_app(email_sender=synthetic_sender)
    monkeypatch.setenv("EFTR_DATA_DIR", str(directory))
    for key in ("EFTR_SMTP_HOST", "EFTR_SMTP_FROM", "EFTR_SMTP_USER", "EFTR_SMTP_PASSWORD"):
        monkeypatch.delenv(key, raising=False)
    with pytest.raises(RuntimeError, match="e-postası göndereni"):
        create_app()
    monkeypatch.setenv("EFTR_PUBLIC_URL", "http://eftr.example.com")
    with pytest.raises(RuntimeError, match="EFTR_PUBLIC_URL"):
        create_app(email_sender=synthetic_sender)
    assert not directory.exists()

    monkeypatch.setenv("EFTR_PUBLIC_URL", "https://eftr.example.com")
    engine, _ = create_database()
    try:
        upgrade_schema(engine)
    finally:
        engine.dispose()
    app = create_app(email_sender=synthetic_sender)
    try:
        with TestClient(app, base_url="https://eftr.example.com") as client:
            assert client.get("/health").status_code == 200
            assert client.get("/ready").json() == {"status": "ready"}
            def unavailable(*args, **kwargs):
                raise OperationalError(None, None, Exception("synthetic database outage"))
            with monkeypatch.context() as outage:
                outage.setattr(app.state.engine, "connect", unavailable)
                assert client.get("/health").status_code == 200
                result = client.get("/ready")
                assert result.status_code == 503
                assert result.json() == {"status": "unavailable"}
            assert client.get("/ready").status_code == 200
            assert client.get("/health", headers={"Host": "other.example.com"}).status_code == 400
            assert client.get("/docs").status_code == 404
            assert client.get("/openapi.json").status_code == 404
        with TestClient(app, base_url="http://eftr.example.com") as client:
            result = client.get("/health", headers={"X-Forwarded-Proto": "https"})
            assert result.status_code == 400
            assert result.headers["cache-control"] == "no-store"
        proxied = ProxyHeadersMiddleware(app, trusted_hosts=["127.0.0.1"])
        for source, status in (("127.0.0.1", 200), ("192.0.2.20", 400)):
            with TestClient(proxied, base_url="http://eftr.example.com", client=(source, 12345)) as client:
                result = client.get("/health", headers={"X-Forwarded-Proto": "https"})
                assert result.status_code == status
    finally:
        app.state.engine.dispose()


def test_production_onboarding_and_listing_are_ftr_only(tmp_path, monkeypatch, isolated_postgres):
    monkeypatch.setenv("EFTR_MODE", "production")
    monkeypatch.setenv("EFTR_DATABASE_URL", isolated_postgres)
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    monkeypatch.setenv("EFTR_PUBLIC_URL", "https://eftr.example.com")
    engine, _ = create_database()
    try:
        upgrade_schema(engine)
    finally:
        engine.dispose()
    app = create_app(email_sender=synthetic_sender)
    secret = uuid4().hex
    try:
        with app.state.sessions() as db:
            expert = m.User(name="Kurmaca Uzman", email="uzman@example.com", role="expert", password_hash=passwords.hash(secret))
            patient = m.User(name="Kurmaca Hasta", email="hasta@example.com", role="patient", password_hash=passwords.hash(secret))
            db.add_all([expert, patient])
            db.flush()
            ftr = create_clinic(db, "Kurmaca FTR", "physiotherapy", expert.email)
            nutrition = create_clinic(db, "Kurmaca Eski Beslenme", "nutrition", "diyetisyen@example.com")
            for clinic in (ftr, nutrition):
                db.get(m.Clinic, clinic["clinic_id"]).owner_id = expert.id
            legacy_care = m.CareRelationship(
                patient_id=patient.id, expert_id=expert.id, clinic_id=nutrition["clinic_id"], status="approved",
            )
            db.add(legacy_care)
            db.commit()
        with TestClient(app, base_url="https://eftr.example.com") as client:
            def login(email):
                result = client.post("/v1/auth/login", json={"email": email, "password": secret})
                assert result.status_code == 200
                return {"Authorization": "Bearer " + result.json()["token"]}

            owner_auth, patient_auth = login(expert.email), login(patient.email)
            assert [row["id"] for row in client.get("/v1/clinics", headers=owner_auth).json()] == [ftr["clinic_id"]]
            assert client.get("/v1/relationships", headers=patient_auth).json() == []
            for auth in (owner_auth, patient_auth):
                assert client.get(f"/v1/relationships/{legacy_care.id}", headers=auth).status_code == 404
            assert client.get(f"/v1/clinics/{nutrition['clinic_id']}/media", headers=owner_auth).status_code == 404
            assert client.post("/v1/relationships/join", json={"code": nutrition["join_code"]}, headers=patient_auth).status_code == 400
            old_invite = {
                "name": "Kurmaca Diyetisyen", "email": nutrition["expert_email"],
                "password": secret, "invitation": nutrition["invitation"],
            }
            assert client.post("/v1/auth/activate", json=old_invite).status_code == 400
            result = client.post("/v1/relationships/join", json={"code": ftr["join_code"]}, headers=patient_auth)
            assert result.status_code == 200 and result.json()["status"] == "pending"
            assert [row["clinic_id"] for row in client.get("/v1/relationships", headers=patient_auth).json()] == [ftr["clinic_id"]]
            care_path = "/v1/relationships/" + result.json()["id"]
            result = client.post(care_path + "/decision", json={"decision": "approved"}, headers=owner_auth)
            assert result.status_code == 200 and result.json()["status"] == "approved"
            updates = "/v1/message-updates"
            cursor = client.get(updates, headers=patient_auth).json()["cursor"]
            result = client.post(
                care_path + "/messages", json={"body": "Kurmaca FTR mesajı"},
                headers={**owner_auth, "Idempotency-Key": str(uuid4())},
            )
            assert result.status_code == 201
            assert client.get(updates, headers=patient_auth, params={"cursor": cursor}).json()["cursor"] != cursor
            assert client.get("/v1/foods", headers=owner_auth).status_code == 404
        with app.state.sessions() as db:
            assert db.get(m.CareRelationship, legacy_care.id).status == "approved"
    finally:
        app.state.engine.dispose()
