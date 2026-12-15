import os
from urllib.parse import urlsplit

from sqlalchemy.engine import make_url
from sqlalchemy.exc import ArgumentError


def production_mode():
    mode = os.environ.get("EFTR_MODE", "local")
    if mode not in ("local", "production"):
        raise RuntimeError("EFTR_MODE değeri local veya production olmalı.")
    return mode == "production"


def require_postgres(database_url=None):
    connection = database_url or os.environ.get("EFTR_DATABASE_URL")
    try:
        backend = make_url(connection).get_backend_name() if connection else None
    except (ArgumentError, ValueError):
        backend = None
    if backend not in ("postgresql", "postgres"):
        raise RuntimeError("Üretim modu için PostgreSQL bağlantısı gerekli.")


def production_host(database_url, data_directory, sender):
    if not production_mode():
        return None
    require_postgres(database_url)
    if not data_directory and not os.environ.get("EFTR_DATA_DIR"):
        raise RuntimeError("Üretim modu için EFTR_DATA_DIR gerekli.")
    if sender is None:
        raise RuntimeError("Üretim modu için hesap e-postası göndereni gerekli.")

    try:
        endpoint = urlsplit(os.environ.get("EFTR_PUBLIC_URL", ""))
        host = endpoint.hostname
        valid = (
            endpoint.scheme == "https" and host and "*" not in host and not any(char.isspace() for char in host)
            and not endpoint.username and not endpoint.password
            and endpoint.path in ("", "/") and not endpoint.query and not endpoint.fragment
            and (endpoint.port is None or endpoint.port > 0)
        )
        if valid:
            return f"[{host}]" if ":" in host else host.encode("idna").decode()
    except (ValueError, UnicodeError):
        pass
    raise RuntimeError("Üretim modu için EFTR_PUBLIC_URL bir HTTPS sunucu adresi olmalı.")
