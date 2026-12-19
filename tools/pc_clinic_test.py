"""Isolated, synthetic-only clinic test server for a developer's computer."""
import json
import os
from pathlib import Path
from uuid import uuid4

import psycopg
from psycopg import sql
from fastapi.responses import JSONResponse

from eftr.app import create_app
from eftr.limits import RequestSizeLimit


def prepare_database():
    with psycopg.connect(host="127.0.0.1", port=int(os.environ["EFTR_TEST_DB_PORT"]),
                         user="eftr_admin", password=os.environ["PGPASSWORD"],
                         dbname="postgres", autocommit=True) as connection:
        if not connection.execute("SELECT 1 FROM pg_roles WHERE rolname='eftr_pilot'").fetchone():
            connection.execute(sql.SQL("CREATE ROLE eftr_pilot LOGIN PASSWORD {}").format(
                sql.Literal(os.environ["EFTR_TEST_DB_APP_PASSWORD"])))
        if not connection.execute("SELECT 1 FROM pg_database WHERE datname='eftr_pilot'").fetchone():
            connection.execute("CREATE DATABASE eftr_pilot OWNER eftr_pilot")


def create_test_app():
    mail_directory = Path(os.environ["EFTR_TEST_MAIL_DIR"])
    mail_directory.mkdir(parents=True, exist_ok=True)

    def send(recipient, subject, body):
        if recipient.lower().endswith("@example.com"):
            target = mail_directory / f"{uuid4().hex}.json"
            with target.open("x", encoding="utf-8") as output:
                json.dump({"recipient": recipient, "subject": subject, "body": body}, output,
                          ensure_ascii=False)

    app = create_app(email_sender=send)

    @app.middleware("http")
    async def synthetic_accounts(request, call_next):
        if request.method == "POST" and request.url.path in (
            "/v1/auth/register", "/v1/auth/activate",
        ):
            try:
                email = (await request.json()).get("email", "")
            except (ValueError, AttributeError):
                email = ""
            if not isinstance(email, str) or not email.strip().lower().endswith("@example.com"):
                return JSONResponse(
                    {"detail": "Bu geçici test sunucusunda yalnız example.com hesapları kullanılabilir."},
                    status_code=403,
                    headers={"Cache-Control": "no-store"},
                )
        return await call_next(request)

    app.add_middleware(RequestSizeLimit)
    return app


if __name__ == "__main__":
    prepare_database()
