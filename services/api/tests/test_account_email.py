from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from eftr import models as m
from eftr.app import create_app
from eftr.database import create_database
from eftr.schema import upgrade_schema
from eftr.security import digest


@pytest.mark.parametrize("backend", ["sqlite", "postgresql"])
def test_codes_verify_the_owner_and_reset_password_without_reusing_sessions(tmp_path, monkeypatch, request, backend):
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    deliveries = []
    url = f"sqlite:///{tmp_path / 'test.db'}"
    if backend == "postgresql":
        url = request.getfixturevalue("isolated_postgres")
        engine, _ = create_database(url)
        try:
            upgrade_schema(engine)
        finally:
            engine.dispose()
    app = create_app(database_url=url, email_sender=lambda *message: deliveries.append(message))
    credentials = {"email": "kurmaca@example.com", "password": uuid4().hex}
    other = {"email": "diger@example.com", "password": uuid4().hex}
    with TestClient(app) as client:
        assert client.get("/v1/auth/email-actions").json() == {"available": True}
        registered = client.post("/v1/auth/register", json={**credentials, "name": "Örnek Hasta"}).json()
        stranger = client.post("/v1/auth/register", json={**other, "name": "Başka Örnek Hasta"}).json()
        owner_auth = {"Authorization": "Bearer " + registered["token"]}
        stranger_auth = {"Authorization": "Bearer " + stranger["token"]}
        assert registered["user"]["email_verified"] is False

        verify = "/v1/auth/email-verification"
        assert client.post(verify + "/request", headers=owner_auth).status_code == 202
        verification = deliveries[-1][2].splitlines()[2]
        with app.state.sessions() as db:
            issued = db.scalar(select(m.AccountEmailCode).where(m.AccountEmailCode.purpose == "verify"))
            assert issued.code_hash == digest(verification)
        assert client.post(verify + "/confirm", json={"code": verification}, headers=stranger_auth).status_code == 400
        confirmed = client.post(verify + "/confirm", json={"code": verification}, headers=owner_auth)
        assert confirmed.status_code == 200
        assert confirmed.json()["email_verified"] is True
        assert client.post(verify + "/confirm", json={"code": verification}, headers=owner_auth).status_code == 400

        reset = "/v1/auth/password-reset"
        absent = client.post(reset + "/request", json={"email": "kayitsiz@example.com"})
        assert absent.status_code == 202
        assert len(deliveries) == 1
        requested = client.post(reset + "/request", json={"email": credentials["email"]})
        assert requested.status_code == absent.status_code and requested.json() == absent.json()
        first_code = deliveries[-1][2].splitlines()[2]
        assert first_code not in requested.text
        assert client.post(reset + "/request", json={"email": credentials["email"]}).status_code == 202
        code = deliveries[-1][2].splitlines()[2]
        new_password = uuid4().hex
        assert client.post(reset + "/confirm", json={"code": first_code, "password": new_password}).status_code == 400
        assert client.post(verify + "/confirm", json={"code": code}, headers=owner_auth).status_code == 400

        failed = client.post(reset + "/confirm", json={"code": code, "password": "Sensitive!"})
        assert failed.status_code == 422
        assert code not in failed.text and "Sensitive!" not in failed.text
        completed = client.post(reset + "/confirm", json={"code": code, "password": new_password})
        assert completed.status_code == 200 and completed.json() == {"ok": True}
        assert "değiştirildi" in deliveries[-1][1]
        assert new_password not in deliveries[-1][2]
        assert client.post(reset + "/confirm", json={"code": code, "password": new_password}).status_code == 400
        assert client.get("/v1/auth/me", headers=owner_auth).status_code == 401
        assert client.get("/v1/auth/me", headers=stranger_auth).status_code == 200
        assert client.post("/v1/auth/login", json=credentials).status_code == 401
        latest = client.post("/v1/auth/login", json={**credentials, "password": new_password})
        assert latest.status_code == 200 and latest.json()["user"]["email_verified"] is True
    app.state.engine.dispose()


def test_local_non_delivery_does_not_return_codes(tmp_path, monkeypatch):
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    for key in ("EFTR_SMTP_HOST", "EFTR_SMTP_FROM", "EFTR_SMTP_USER", "EFTR_SMTP_PASSWORD"):
        monkeypatch.delenv(key, raising=False)
    app = create_app(database_url=f"sqlite:///{tmp_path / 'test.db'}")
    with TestClient(app) as client:
        assert client.get("/v1/auth/email-actions").json() == {"available": False}
        response = client.post("/v1/auth/password-reset/request", json={"email": "ornek@example.com"})
        assert response.status_code == 503
        with app.state.sessions() as db:
            assert db.scalar(select(m.AccountEmailCode)) is None
    app.state.engine.dispose()
