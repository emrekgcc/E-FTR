from pathlib import Path

from alembic import command
from alembic.config import Config
from alembic.migration import MigrationContext
from alembic.script import ScriptDirectory
from sqlalchemy import text

from .models import Base

MIGRATION_LOCK_NAMESPACE = 1162237010


class SchemaVersionError(RuntimeError):
    pass


def migration_config():
    config = Config()
    location = Path(__file__).with_name("migrations").as_posix()
    config.set_main_option("script_location", location.replace("%", "%%"))
    return config


def upgrade_schema(engine):
    config = migration_config()
    with engine.begin() as connection:
        if engine.dialect.name == "postgresql":
            connection.execute(
                text("SELECT pg_advisory_xact_lock(:namespace, 1)"),
                {"namespace": MIGRATION_LOCK_NAMESPACE},
            )
        config.attributes["connection"] = connection
        command.upgrade(config, "head")


def prepare_schema(engine):
    if engine.dialect.name == "sqlite":
        Base.metadata.create_all(engine)
        return
    if engine.dialect.name != "postgresql":
        raise SchemaVersionError("E-FTR SQLite ve PostgreSQL veritabanlarını destekler.")
    expected = set(ScriptDirectory.from_config(migration_config()).get_heads())
    with engine.connect() as connection:
        current = set(MigrationContext.configure(connection).get_current_heads())
    if not expected or current != expected:
        raise SchemaVersionError(
            "PostgreSQL şeması bu E-FTR sürümüyle eşleşmiyor. "
            "Dağıtımdan önce yedeği ve hedefi kontrol edip python -m eftr.cli migrate komutunu çalıştırın."
        )
