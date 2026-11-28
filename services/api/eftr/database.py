import os
from pathlib import Path

from sqlalchemy import create_engine, event
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker


class Base(DeclarativeBase):
    pass


def create_database(url: str | None = None):
    data_directory = Path(os.environ.get("EFTR_DATA_DIR", "data")).resolve()
    data_directory.mkdir(parents=True, exist_ok=True)
    database_url = url or os.environ.get(
        "EFTR_DATABASE_URL", f"sqlite:///{data_directory / 'eftr.db'}"
    )
    options = {"check_same_thread": False} if database_url.startswith("sqlite") else {}
    engine = create_engine(database_url, connect_args=options, hide_parameters=True)
    if database_url.startswith("sqlite"):
        @event.listens_for(engine, "connect")
        def configure_sqlite(connection, _):
            connection.execute("PRAGMA foreign_keys=ON")
            connection.execute("PRAGMA busy_timeout=10000")
    return engine, sessionmaker(engine, expire_on_commit=False, class_=Session)
