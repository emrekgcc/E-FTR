import sys
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest
from alembic import command
from alembic.autogenerate import compare_metadata
from alembic.migration import MigrationContext
from fastapi.testclient import TestClient
from sqlalchemy import inspect, text

from eftr.app import create_app
from eftr.cli import main
from eftr.database import create_database
from eftr.models import Base, User
from eftr.schema import SchemaVersionError, migration_config, upgrade_schema
from eftr.security import passwords


def assert_current_schema(engine):
    assert set(inspect(engine).get_table_names()) == {*Base.metadata.tables, "alembic_version"}
    with engine.connect() as connection:
        context = MigrationContext.configure(connection)
        assert context.get_current_heads() == ("0003",)
        assert compare_metadata(context, Base.metadata) == []


def test_initial_migration_matches_models_on_empty_database():
    engine, _ = create_database("sqlite://")
    try:
        upgrade_schema(engine)
        assert_current_schema(engine)
    finally:
        engine.dispose()


def test_local_sqlite_keeps_existing_records_without_version_table(tmp_path, monkeypatch):
    monkeypatch.delenv("EFTR_DATABASE_URL", raising=False)
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    password = uuid4().hex
    user = {"email": "ornek@example.com", "password": password, "name": "Kurmaca Hasta"}
    app = create_app()
    with TestClient(app) as client:
        result = client.post("/v1/auth/register", json=user)
        assert result.status_code == 201
    app.state.engine.dispose()

    monkeypatch.setattr(sys, "argv", ["eftr.cli", "migrate"])
    with pytest.raises(SystemExit, match="PostgreSQL bağlantısını"):
        main()

    app = create_app()
    with TestClient(app) as client:
        result = client.post("/v1/auth/login", json={"email": user["email"], "password": password})
        assert result.status_code == 200
        assert result.json()["user"]["email"] == user["email"]
        assert not inspect(app.state.engine).has_table("alembic_version")
    app.state.engine.dispose()


def test_explicit_local_sqlite_creates_demo_data_directory(tmp_path, monkeypatch):
    directory = tmp_path / "demo"
    monkeypatch.setenv("EFTR_DATA_DIR", str(directory))
    monkeypatch.setenv("EFTR_DATABASE_URL", f"sqlite:///{directory / 'eftr.db'}")
    app = create_app()
    try:
        assert (directory / "eftr.db").is_file()
    finally:
        app.state.engine.dispose()


def test_postgres_migration_restarts_with_existing_users(tmp_path, monkeypatch, isolated_postgres):
    monkeypatch.setenv("EFTR_DATABASE_URL", isolated_postgres)
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    monkeypatch.setattr(sys, "argv", ["eftr.cli", "migrate"])
    inspector_engine, _ = create_database()
    try:
        with pytest.raises(SchemaVersionError, match="eftr.cli migrate"):
            create_app()
        assert inspect(inspector_engine).get_table_names() == []
        assert not (tmp_path / "files").exists()

        with ThreadPoolExecutor(max_workers=2) as pool:
            first = pool.submit(upgrade_schema, inspector_engine)
            second = pool.submit(upgrade_schema, inspector_engine)
            first.result(timeout=15)
            second.result(timeout=15)
        assert_current_schema(inspector_engine)
        app = create_app()
        credentials = {"email": "ornek@example.com", "password": uuid4().hex}
        with TestClient(app) as client:
            result = client.post("/v1/auth/register", json={**credentials, "name": "Kurmaca Hasta"})
            assert result.status_code == 201
            expected_user = result.json()["user"]
        app.state.engine.dispose()

        main()
        app = create_app()
        with TestClient(app) as client:
            result = client.post("/v1/auth/login", json=credentials)
            assert result.status_code == 200
            assert result.json()["user"] == expected_user
        app.state.engine.dispose()
        assert_current_schema(inspector_engine)

        with inspector_engine.begin() as connection:
            connection.execute(text("UPDATE alembic_version SET version_num = 'future'"))
        with pytest.raises(SchemaVersionError, match="eşleşmiyor"):
            create_app()
    finally:
        inspector_engine.dispose()


def test_postgres_upgrades_previous_revision_with_existing_account(tmp_path, monkeypatch, isolated_postgres):
    monkeypatch.setenv("EFTR_DATABASE_URL", isolated_postgres)
    monkeypatch.setenv("EFTR_DATA_DIR", str(tmp_path))
    engine, sessions = create_database()
    try:
        config = migration_config()
        with engine.begin() as connection:
            config.attributes["connection"] = connection
            command.upgrade(config, "0001")
        credentials = {"email": "onceki@example.com", "password": uuid4().hex}
        with sessions() as db:
            db.add(User(email=credentials["email"], name="Kurmaca Hasta",
                        password_hash=passwords.hash(credentials["password"])))
            db.commit()

        with pytest.raises(SchemaVersionError, match="eşleşmiyor"):
            create_app()
        upgrade_schema(engine)
        assert_current_schema(engine)
        app = create_app()
        try:
            with TestClient(app) as client:
                logged_in = client.post("/v1/auth/login", json=credentials)
                assert logged_in.status_code == 200
                assert logged_in.json()["user"]["email_verified"] is False
        finally:
            app.state.engine.dispose()
    finally:
        engine.dispose()
