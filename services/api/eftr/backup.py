import hashlib
import json
import os
import shutil
import subprocess
from contextlib import contextmanager
from pathlib import Path
from uuid import UUID

from alembic.migration import MigrationContext
from alembic.script import ScriptDirectory
from psycopg import pq
from psycopg.conninfo import conninfo_to_dict, make_conninfo
from sqlalchemy import inspect, select, text, union

from . import models as m
from .schema import migration_config


class BackupError(RuntimeError):
    pass


@contextmanager
def new_directory(path):
    try:
        path.mkdir(mode=0o700)
    except FileExistsError:
        raise BackupError("Hedef klasör zaten var. Yeni bir klasör seçin.") from None
    try:
        yield path
    except BaseException:
        shutil.rmtree(path)
        raise


def run_pg_tool(engine, name, *arguments):
    if not engine.url.database:
        raise BackupError("Bağlantı adresine ayrılmış PostgreSQL veritabanının adını ekleyin.")
    url = engine.url.set(drivername="postgresql").render_as_string(hide_password=False)
    values = conninfo_to_dict(url)
    env_names = {
        item.keyword.decode(): item.envvar.decode()
        for item in pq.Conninfo.get_defaults()
        if item.envvar
    }
    if values.keys() - env_names.keys():
        raise BackupError("Bağlantı adresinde PostgreSQL komut aracına aktarılamayan ayar var.")
    environment = {**os.environ, **{env_names[key]: value for key, value in values.items()}}
    directory = os.environ.get("EFTR_PG_BIN")
    executable = shutil.which(name, path=directory)
    if not executable:
        raise BackupError(f"{name} bulunamadı. PostgreSQL araç klasörünü EFTR_PG_BIN ile belirtin.")
    try:
        subprocess.run(
            [executable, "--no-password", f"--dbname={make_conninfo(dbname=engine.url.database)}", *arguments],
            env=environment, check=True, capture_output=True,
        )
    except subprocess.CalledProcessError as error:
        raise BackupError(f"{name} tamamlanamadı (çıkış kodu {error.returncode}).") from None


def file_digest(path):
    if path.is_symlink() or not path.is_file():
        raise BackupError("Yedek için gerekli dosya eksik veya güvenli bir dosya yolu değil.")
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def file_key(value):
    try:
        if str(UUID(value)) == value:
            return value
    except (ValueError, AttributeError):
        pass
    raise BackupError("Dosya kaydındaki kimlik geçersiz.")


def backup_database(engine, data_directory, destination):
    files = data_directory / "files"
    if destination.is_relative_to(data_directory) or files.is_symlink():
        raise BackupError("Yedek için servis veri klasöründen ayrı bir hedef seçin.")

    with new_directory(destination) as target, engine.connect() as connection:
        connection = connection.execution_options(isolation_level="REPEATABLE READ")
        with connection.begin():
            connection.execute(text("SET TRANSACTION READ ONLY"))
            expected = ScriptDirectory.from_config(migration_config()).get_current_head()
            current = MigrationContext.configure(connection).get_current_heads()
            if current != (expected,):
                raise BackupError("Bu E-FTR sürümüyle eşleşen PostgreSQL şeması gerekli.")
            inspector = inspect(connection)
            schema = inspector.default_schema_name
            if set(inspector.get_table_names(schema=schema)) != {*m.Base.metadata.tables, "alembic_version"}:
                raise BackupError("Yedeklenecek şema yalnızca bu sürümün E-FTR tablolarını içermeli.")
            for name in inspector.get_schema_names():
                if name in (schema, "pg_catalog", "information_schema"):
                    continue
                if inspector.get_table_names(schema=name) or inspector.get_view_names(schema=name):
                    raise BackupError("Yedekleme için E-FTR'ye ayrılmış PostgreSQL veritabanı gerekli.")

            snapshot = connection.scalar(text("SELECT pg_export_snapshot()"))
            keys = connection.scalars(union(
                select(m.Attachment.storage_key), select(m.LibraryMedia.storage_key),
                select(m.ProfilePhoto.storage_key),
            ))
            members = {}
            (target / "files").mkdir()
            for value in keys:
                key = file_key(value)
                source = files / key
                if source.is_symlink() or not source.is_file():
                    raise BackupError("Yedek iptal edildi. Kayıtlı bir dosya okunamadı.")
                copied = target / "files" / key
                shutil.copyfile(source, copied)
                members[key] = file_digest(copied)

            dump = target / "database.dump"
            run_pg_tool(
                engine, "pg_dump", "--format=custom", "--no-privileges",
                "--exclude-table-data=*.sessions", "--exclude-table-data=*.login_attempts",
                "--exclude-table-data=*.session_devices",
                "--exclude-table-data=*.push_devices", "--exclude-table-data=*.push_deliveries",
                "--exclude-table-data=*.account_email_codes",
                f"--snapshot={snapshot}", f"--file={dump}",
            )

        manifest = {"format": 1, "schema": expected, "database_sha256": file_digest(dump), "files": members}
        pending = target / "manifest.pending"
        pending.write_text(json.dumps(manifest, sort_keys=True), encoding="utf-8")
        pending.replace(target / "manifest.json")


def restore_database(engine, data_directory, source):
    try:
        manifest_path = source / "manifest.json"
        if manifest_path.is_symlink():
            raise BackupError("Güvenli bir yedek bildirim dosyası gerekli.")
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (FileNotFoundError, UnicodeError, json.JSONDecodeError):
        raise BackupError("Geçerli bir yedek bildirim dosyası bulunamadı.") from None

    expected = ScriptDirectory.from_config(migration_config()).get_current_head()
    if (
        not isinstance(manifest, dict) or manifest.get("format") != 1
        or manifest.get("schema") != expected or not isinstance(manifest.get("files"), dict)
    ):
        raise BackupError("Yedek biçimi veya şema sürümü bu E-FTR sürümüyle eşleşmiyor.")

    dump = source / "database.dump"
    if file_digest(dump) != manifest.get("database_sha256"):
        raise BackupError("Veritabanı yedeğinin sağlama toplamı eşleşmedi.")
    if (source / "files").is_symlink():
        raise BackupError("Güvenli bir yedek dosya klasörü gerekli.")

    with engine.connect() as connection:
        schema = inspect(connection)
        for name in schema.get_schema_names():
            if name in ("pg_catalog", "information_schema"):
                continue
            if schema.get_table_names(schema=name) or schema.get_view_names(schema=name):
                raise BackupError("Geri yükleme için ayrı ve boş bir PostgreSQL veritabanı gerekli.")

    with new_directory(data_directory) as target:
        (target / "files").mkdir()
        for value, expected_digest in manifest["files"].items():
            key = file_key(value)
            original = source / "files" / key
            if original.is_symlink() or not original.is_file():
                raise BackupError("Yedekte kayıtlı bir ek dosya okunamadı.")
            copied = target / "files" / key
            shutil.copyfile(original, copied)
            if file_digest(copied) != expected_digest:
                raise BackupError("Bir ek dosyanın sağlama toplamı eşleşmedi.")
        run_pg_tool(
            engine, "pg_restore", "--single-transaction", "--exit-on-error",
            "--no-owner", "--no-privileges", str(dump),
        )
