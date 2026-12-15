import sys

import pytest
from fastapi.testclient import TestClient
from uvicorn.middleware.proxy_headers import ProxyHeadersMiddleware

from eftr.app import create_app
from eftr.cli import main
from eftr.database import create_database
from eftr.schema import upgrade_schema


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
