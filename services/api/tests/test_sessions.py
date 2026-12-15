from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from eftr import models as m
from eftr.app import create_app
from eftr.database import create_database
from eftr.schema import upgrade_schema
from eftr.security import digest, expires


@pytest.mark.parametrize("backend", ["sqlite", "postgresql"])
def test_account_can_revoke_only_its_other_sessions(tmp_path, monkeypatch, request, backend):
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    url = f"sqlite:///{tmp_path / 'test.db'}"
    if backend == "postgresql":
        url = request.getfixturevalue("isolated_postgres")
        engine, _ = create_database(url)
        try:
            upgrade_schema(engine)
        finally:
            engine.dispose()

    app = create_app(database_url=url)
    account = {"email": "hesap@example.com", "password": uuid4().hex, "name": "Kurmaca Hasta"}
    stranger = {"email": "baska@example.com", "password": uuid4().hex, "name": "Başka Kurmaca Hasta"}
    path = "/v1/auth/sessions"

    def authorization(result, status):
        assert result.status_code == status
        token = result.json()["token"]
        return token, {"Authorization": f"Bearer {token}"}

    try:
        with TestClient(app) as client:
            current_token, current = authorization(client.post(
                "/v1/auth/register", json=account, headers={"X-EFTR-Platform": "windows"},
            ), 201)
            _, other_account = authorization(client.post("/v1/auth/register", json=stranger), 201)
            other_token, other_device = authorization(client.post(
                "/v1/auth/login",
                json={"email": account["email"], "password": account["password"]},
                headers={"X-EFTR-Platform": "android"},
            ), 200)
            legacy = uuid4().hex
            with app.state.sessions() as db:
                owner_id = db.scalar(select(m.User.id).where(m.User.email == account["email"]))
                db.add(m.LoginSession(token_hash=digest(legacy), user_id=owner_id, expires_at=expires()))
                db.commit()

            listing = client.get(path, headers=current)
            assert listing.status_code == 200
            rows = {row["platform"]: row for row in listing.json()}
            assert set(rows) == {"windows", "android", "unknown"}
            assert rows["windows"]["current"] is True and rows["windows"]["created_at"]
            assert rows["android"]["current"] is False and rows["android"]["created_at"]
            assert rows["unknown"]["created_at"] is None
            for token in (current_token, other_token, legacy):
                assert token not in listing.text and digest(token) not in listing.text
            assert client.delete(f"{path}/{rows['windows']['id']}", headers=current).status_code == 409
            assert client.delete(f"{path}/{rows['android']['id']}", headers=other_account).status_code == 404
            assert client.delete(f"{path}/{rows['android']['id']}", headers=current).status_code == 200
            assert client.get("/v1/auth/me", headers=other_device).status_code == 401

            assert client.delete(f"{path}/others", headers=current).status_code == 200
            assert client.get("/v1/auth/me", headers={"Authorization": f"Bearer {legacy}"}).status_code == 401
            assert client.get("/v1/auth/me", headers=other_account).status_code == 200
            assert client.get(path, headers=current).json() == [rows["windows"]]
            with app.state.sessions() as db:
                assert db.get(m.SessionDevice, digest(other_token)) is None
    finally:
        app.state.engine.dispose()
