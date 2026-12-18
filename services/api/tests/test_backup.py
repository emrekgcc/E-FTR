import os
import sys
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import inspect, select, text
from sqlalchemy.engine import make_url

from eftr.app import create_app
from eftr import models as m
from eftr.cli import create_clinic, main
from eftr.database import create_database


@pytest.fixture
def isolated_databases():
    url = os.environ.get("EFTR_TEST_BACKUP_POSTGRES_URL")
    if not url:
        pytest.skip("Yedekleme için ayrı PostgreSQL test sunucusu tanımlanmadı.")

    admin, _ = create_database(url)
    assert admin.dialect.name == "postgresql"
    names = []
    try:
        with admin.connect().execution_options(isolation_level="AUTOCOMMIT") as connection:
            for _ in range(2):
                name = "eftr_backup_" + uuid4().hex
                connection.execute(text(f"CREATE DATABASE {name}"))
                names.append(name)
        yield tuple(make_url(url).set(database=name).render_as_string(hide_password=False) for name in names)
    finally:
        with admin.connect().execution_options(isolation_level="AUTOCOMMIT") as connection:
            for name in names:
                connection.execute(text(f"DROP DATABASE {name} WITH (FORCE)"))
        admin.dispose()


def call_cli(monkeypatch, *arguments):
    monkeypatch.setattr(sys, "argv", ["eftr.cli", *map(str, arguments)])
    main()


def headers(result):
    assert result.status_code in (200, 201), result.text
    return {"Authorization": "Bearer " + result.json()["token"]}


def test_backup_and_restore_care_with_attachment_permissions(tmp_path, monkeypatch, isolated_databases):
    source_url, target_url = isolated_databases
    original = tmp_path / "original"
    restored = tmp_path / "restored"
    backup = tmp_path / "snapshot"
    monkeypatch.setenv("EFTR_DATABASE_URL", source_url)
    monkeypatch.setenv("EFTR_DATA_DIR", str(original))
    monkeypatch.setenv("EFTR_PUSH_ENABLED", "1")
    call_cli(monkeypatch, "migrate")
    app = create_app()
    expert = {"email": "uzman@example.com", "password": uuid4().hex}
    patient = {"email": "hasta@example.com", "password": uuid4().hex}
    stranger = {"email": "diger@example.com", "password": uuid4().hex}
    pdf = b"%PDF-1.7\nE-FTR kurmaca test"
    with app.state.sessions() as db:
        clinic = create_clinic(db, "Kurmaca FTR", "physiotherapy", expert["email"])
        db.commit()
    try:
        with TestClient(app) as client:
            expert_auth = headers(client.post("/v1/auth/activate", json={
                **expert, "name": "Örnek Uzman", "invitation": clinic["invitation"],
            }))
            patient_auth = headers(client.post("/v1/auth/register", json={**patient, "name": "Örnek Hasta"},
                                               headers={"X-EFTR-Platform": "android"}))
            assert client.put("/v1/push-device", json={"installation_id": uuid4().hex},
                              headers=patient_auth).status_code == 200
            headers(client.post("/v1/auth/register", json={**stranger, "name": "Örnek Başka Hasta"}))
            joined = client.post("/v1/relationships/join", json={"code": clinic["join_code"]}, headers=patient_auth)
            assert joined.status_code == 200
            path = f"/v1/relationships/{joined.json()['id']}"
            approved = client.post(path + "/decision", json={"decision": "approved"}, headers=expert_auth)
            assert approved.status_code == 200
            sent = client.post(path + "/messages", json={"body": "Kurmaca takip mesajı"},
                               headers={**expert_auth, "Idempotency-Key": str(uuid4())})
            assert sent.status_code == 201
            with app.state.sessions() as db:
                assert db.scalar(select(m.PushDelivery.id))
            saved = client.post(path + "/attachments", headers=expert_auth,
                                files={"file": ("deneme.pdf", pdf, "application/pdf")})
            assert saved.status_code == 201
            download = f"/v1/attachments/{saved.json()['id']}"
    finally:
        app.state.engine.dispose()

    call_cli(monkeypatch, "backup", "--output", backup)
    with pytest.raises(SystemExit, match="zaten var"):
        call_cli(monkeypatch, "backup", "--output", backup)

    monkeypatch.setenv("EFTR_DATABASE_URL", target_url)
    monkeypatch.setenv("EFTR_DATA_DIR", str(restored))
    attachment, = (backup / "files").iterdir()
    attachment.write_bytes(pdf + b" bozuk")
    with pytest.raises(SystemExit, match="ek dosyanın sağlama toplamı"):
        call_cli(monkeypatch, "restore", "--input", backup)
    engine, _ = create_database()
    try:
        assert inspect(engine).get_table_names() == []
    finally:
        engine.dispose()
    assert not restored.exists()

    attachment.write_bytes(pdf)
    call_cli(monkeypatch, "restore", "--input", backup)
    with pytest.raises(SystemExit, match="boş bir PostgreSQL"):
        call_cli(monkeypatch, "restore", "--input", backup)
    app = create_app()
    try:
        with app.state.sessions() as db:
            assert db.scalar(select(m.PushDevice.token_hash)) is None
            assert db.scalar(select(m.PushDelivery.id)) is None
        with TestClient(app) as client:
            assert client.get(path, headers=patient_auth).status_code == 401
            patient_auth = headers(client.post("/v1/auth/login", json=patient))
            stranger_auth = headers(client.post("/v1/auth/login", json=stranger))
            record = client.get(path, headers=patient_auth)
            assert record.status_code == 200
            assert record.json()["messages"][0]["body"] == "Kurmaca takip mesajı"
            assert client.get(download, headers=patient_auth).content == pdf
            assert client.get(download, headers=stranger_auth).status_code == 404
    finally:
        app.state.engine.dispose()
