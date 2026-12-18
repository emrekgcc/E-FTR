import os
from pathlib import Path

from sqlalchemy import create_engine, event
from sqlalchemy.engine import make_url
from sqlalchemy.orm import DeclarativeBase, Session, sessionmaker


class Base(DeclarativeBase):
    pass


def create_database(url: str | None = None):
    database_url = url or os.environ.get("EFTR_DATABASE_URL")
    data_directory = Path(os.environ.get("EFTR_DATA_DIR", "data")).resolve()
    if database_url is None:
        database_url = f"sqlite:///{data_directory / 'eftr.db'}"
    database_url = make_url(database_url)
    if database_url.drivername in ("postgres", "postgresql"):
        database_url = database_url.set(drivername="postgresql+psycopg")
    is_sqlite = database_url.get_backend_name() == "sqlite"
    if is_sqlite:
        data_directory.mkdir(parents=True, exist_ok=True)
    options = {"check_same_thread": False} if is_sqlite else (
        {} if "connect_timeout" in database_url.query else {"connect_timeout": 5}
    )
    engine = create_engine(
        database_url, connect_args=options, hide_parameters=True,
        pool_pre_ping=not is_sqlite,
    )
    if is_sqlite:
        @event.listens_for(engine, "connect")
        def configure_sqlite(connection, _):
            connection.execute("PRAGMA foreign_keys=ON")
            connection.execute("PRAGMA busy_timeout=10000")
    return engine, sessionmaker(engine, expire_on_commit=False, class_=Session)
