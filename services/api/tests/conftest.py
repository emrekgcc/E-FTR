import os
from uuid import uuid4

import pytest
from sqlalchemy import text
from sqlalchemy.engine import make_url

from eftr.database import create_database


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
