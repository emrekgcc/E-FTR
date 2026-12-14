import os
import sys
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest
from alembic.autogenerate import compare_metadata
from alembic.migration import MigrationContext
from fastapi.testclient import TestClient
from sqlalchemy import inspect, text
from sqlalchemy.engine import make_url

from eftr.app import create_app
from eftr.cli import main
from eftr.database import create_database
from eftr.models import Base
from eftr.schema import SchemaVersionError, upgrade_schema


def assert_current_schema(engine):
    assert set(inspect(engine).get_table_names()) == {*Base.metadata.tables, "alembic_version"}
    with engine.connect() as connection:
        context = MigrationContext.configure(connection)
        assert context.get_current_heads() == ("0001",)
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


@pytest.fixture
def isolated_postgres():
    url = os.environ.get("EFTR_TEST_POSTGRES_URL")
    if not url:
        pytest.skip("Ayrı PostgreSQL test veritabanı tanımlanmadı.")

    schema = "eftr_test_" + uuid4().hex
    admin, _ = create_database(url)
    assert admin.dialect.name == "postgresql"
    with admin.begin() as connection:
        connection.execute(text(f"CREATE SCHEMA {schema}"))

    isolated_url = make_url(url).update_query_dict({"options": f"-csearch_path={schema}"})
    isolated_url = isolated_url.render_as_string(hide_password=False)
    try:
        yield isolated_url
    finally:
        with admin.begin() as connection:
            connection.execute(text(f"DROP SCHEMA {schema} CASCADE"))
        admin.dispose()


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
