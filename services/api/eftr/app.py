import hashlib
import json
import os
from datetime import datetime
from pathlib import Path
from typing import Annotated
from uuid import UUID
from zoneinfo import ZoneInfo

from fastapi import Depends, FastAPI, Header, HTTPException, Request, UploadFile
from fastapi.exception_handlers import request_validation_exception_handler
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.trustedhost import TrustedHostMiddleware
from fastapi.responses import FileResponse, JSONResponse
from sqlalchemy import delete, select, update
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from . import models as m, records as out, schemas as s
from .access import care_for_user, clinic_available, clinic_for_expert, expert_clinic_ids, is_clinic_expert
from .account_email import account_email_routes, configured_sender
from .assessment_routes import assessment_routes
from .care_export import export_routes
from .care_lifecycle import lifecycle_routes
from .care_transfers import transfer_routes
from .clinic_membership import lock_member, membership_routes
from .clinic_team import claim_invitation, team_routes
from .database import create_database
from .message_updates import message_update_routes
from .deployment import production_host
from .schema import prepare_schema
from .security import authenticate, check_login, digest, new_session, passwords, public_user
from .session_routes import session_routes
from .push_routes import enqueue_message, push_enabled, push_routes
from .photos import photo_routes
from .media import media_routes
from .files import store_upload
from .limits import RequestSizeLimit
from .nutrition_routes import nutrition_routes
from .exercise_catalog import builtin_exercises, exercise_reference
from .exercise_templates import template_routes


def create_app(database_url=None, data_directory=None, email_sender=None):
    sender = email_sender if email_sender is not None else configured_sender()
    public_host = production_host(database_url, data_directory, sender)
    notifications = push_enabled()
    documentation = {"openapi_url": None} if public_host else {}
    app = FastAPI(title="E-FTR ortak servis", version="0.3.0", **documentation)
    app.add_middleware(RequestSizeLimit)
    if public_host:
        app.add_middleware(TrustedHostMiddleware, allowed_hosts=[public_host], www_redirect=False)
    engine, sessions = create_database(database_url)
    sessions.configure(info={"ftr_only": bool(public_host)})
    try:
        prepare_schema(engine)
    except Exception:
        engine.dispose()
        raise
    storage = Path(data_directory or os.environ.get("EFTR_DATA_DIR", "data")).resolve() / "files"
    storage.mkdir(parents=True, exist_ok=True)
    app.state.sessions = sessions
    app.state.engine = engine

    def database():
        with sessions() as db:
            yield db

    Db = Annotated[Session, Depends(database)]

    def current_user(db: Db, authorization: Annotated[str | None, Header()] = None):
        return authenticate(db, authorization)

    User = Annotated[m.User, Depends(current_user)]
    app.include_router(account_email_routes(database, sessions, current_user, sender))
    app.include_router(session_routes(database, current_user))
    app.include_router(push_routes(database, current_user, notifications))
    app.include_router(message_update_routes(sessions, ftr_only=bool(public_host)))
    app.include_router(photo_routes(database, current_user, storage))
    app.include_router(media_routes(database, current_user, storage))
    app.include_router(export_routes(database, current_user, storage))

    @app.middleware("http")
    async def private_responses(request, call_next):
        if public_host and request.url.scheme != "https":
            response = JSONResponse({"detail": "HTTPS bağlantısı gerekli."}, status_code=400)
        else:
            response = await call_next(request)
        response.headers["Cache-Control"] = "no-store"
        response.headers["X-Content-Type-Options"] = "nosniff"
        return response

    @app.exception_handler(RequestValidationError)
    async def validation_error(request, error):
        if not request.url.path.startswith(("/v1/auth/", "/v1/push-device")):
            return await request_validation_exception_handler(request, error)
        details = [{key: value for key, value in item.items() if key not in ("input", "ctx")}
                   for item in error.errors()]
        return JSONResponse({"detail": details}, status_code=422)

    def audit(db, user, entity, action):
        db.add(m.AuditEntry(actor_id=user.id, entity_id=entity, action=action))

    def mutation(db, user, request, payload, key, operation):
        if not key:
            raise HTTPException(400, "İşlem kimliği gerekli.")
        try:
            key = str(UUID(key))
        except ValueError:
            raise HTTPException(400, "İşlem kimliği geçersiz.")
        identity = digest(f"{user.id}:{request.url.path}:{key}")
        content_hash = digest(json.dumps(payload, sort_keys=True, ensure_ascii=False))
        saved = db.get(m.Mutation, identity)
        if saved:
            if saved.digest != content_hash:
                raise HTTPException(409, "Bu işlem kimliği farklı bir içerik için kullanılmış.")
            return saved.result
        result = operation()
        db.add(m.Mutation(key=identity, digest=content_hash, result=result))
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            saved = db.get(m.Mutation, identity)
            if saved and saved.digest == content_hash:
                return saved.result
            raise HTTPException(409, "Kayıt başka bir cihazda değişti. Yenileyip tekrar deneyin.")
        return result

    Key = Annotated[str | None, Header(alias="Idempotency-Key")]
    if not public_host:
        app.include_router(nutrition_routes(database, current_user, mutation))
    app.include_router(template_routes(database, current_user, mutation))
    app.include_router(assessment_routes(database, current_user, mutation))
    app.include_router(lifecycle_routes(database, current_user, mutation))
    app.include_router(transfer_routes(database, current_user, mutation))
    app.include_router(team_routes(database, current_user, mutation))
    app.include_router(membership_routes(database, current_user, mutation))

    @app.get("/health")
    def health():
        return {"status": "ok", "service": "eftr", "version": app.version}

    @app.get("/ready")
    def ready(db: Db):
        try:
            db.scalar(select(m.User.id).limit(1))
            if storage.is_dir() and os.access(storage, os.W_OK):
                return {"status": "ready"}
        except SQLAlchemyError:
            pass
        return JSONResponse({"status": "unavailable"}, status_code=503)

    @app.post("/v1/auth/register", status_code=201)
    def register(data: s.Register, request: Request, db: Db):
        email = str(data.email).lower()
        if db.scalar(select(m.User.id).where(m.User.email == email)):
            raise HTTPException(409, "Bu e-posta ile hesap oluşturulamıyor. Giriş yapmayı deneyin.")
        user = m.User(email=email, name=data.name, password_hash=passwords.hash(data.password), role="patient")
        db.add(user)
        try:
            db.flush()
            result = new_session(db, user, request.headers.get("x-eftr-platform"))
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Hesap oluşturulamadı. Giriş yapmayı deneyin.")
        return result

    @app.post("/v1/auth/activate")
    def activate(data: s.Activate, request: Request, db: Db):
        email = str(data.email).lower()
        token_hash = digest(data.invitation)
        owner_invitation = db.get(m.ExpertInvitation, token_hash)
        if owner_invitation:
            claimed = db.execute(update(m.ExpertInvitation).where(
                m.ExpertInvitation.token_hash == token_hash, m.ExpertInvitation.used.is_(False),
                m.ExpertInvitation.expires_at > m.timestamp(), m.ExpertInvitation.email == email,
            ).values(used=True)).rowcount
            if not claimed:
                raise HTTPException(400, "Davet geçersiz veya süresi dolmuş.")
            clinic_id = owner_invitation.clinic_id
        else:
            clinic_id = claim_invitation(db, email, token_hash)
        if not clinic_available(db, db.get(m.Clinic, clinic_id)):
            raise HTTPException(400, "Davet geçersiz veya süresi dolmuş.")
        if db.scalar(select(m.User.id).where(m.User.email == email)):
            raise HTTPException(409, "Bu e-postayla hesap zaten var. Uzman hesabınız varsa giriş yapıp Profil’den klinik davetini kabul edin.")
        user = m.User(email=email, name=data.name, password_hash=passwords.hash(data.password), role="expert")
        db.add(user)
        try:
            db.flush()
            if owner_invitation:
                changed = db.execute(update(m.Clinic).where(
                    m.Clinic.id == clinic_id, m.Clinic.owner_id.is_(None),
                ).values(owner_id=user.id)).rowcount
                if not changed:
                    raise HTTPException(409, "Kliniğin sahibi daha önce etkinleştirildi.")
            else:
                db.add(m.ClinicMember(clinic_id=clinic_id, expert_id=user.id))
            result = new_session(db, user, request.headers.get("x-eftr-platform"))
            db.commit()
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Hesap başka bir işlemde oluşturuldu.")
        return result

    @app.post("/v1/auth/login")
    def login(data: s.Login, request: Request, db: Db):
        user = check_login(db, str(data.email).lower(), data.password, request.client.host if request.client else "local")
        result = new_session(db, user, request.headers.get("x-eftr-platform"))
        db.commit()
        return result

    @app.get("/v1/auth/me")
    def me(user: User, db: Db):
        return public_user(user, db)

    @app.post("/v1/auth/logout")
    def logout(user: User, db: Db, authorization: Annotated[str, Header()]):
        db.execute(delete(m.LoginSession).where(m.LoginSession.token_hash == digest(authorization[7:])))
        db.commit()
        return {"ok": True}

    @app.put("/v1/profile")
    def profile(data: s.Profile, user: User, db: Db):
        for name, value in data.model_dump().items():
            setattr(user, name, value)
        db.commit()
        return public_user(user, db)

    @app.get("/v1/clinics")
    def clinics(user: User, db: Db):
        if user.role != "expert":
            return []
        query = select(m.Clinic).where(m.Clinic.id.in_(expert_clinic_ids(user.id)))
        if public_host:
            query = query.where(m.Clinic.specialty == "physiotherapy")
        rows = db.scalars(query.order_by(m.Clinic.name)).all()
        return [{**out.fields(row, "id name specialty"), "is_owner": row.owner_id == user.id} for row in rows]

    @app.get("/v1/relationships")
    def relationships(user: User, db: Db):
        care = m.CareRelationship
        predicate = ((care.expert_id == user.id) & care.clinic_id.in_(expert_clinic_ids(user.id))
                     if user.role == "expert" else care.patient_id == user.id)
        if public_host:
            predicate &= care.clinic_id.in_(select(m.Clinic.id).where(m.Clinic.specialty == "physiotherapy"))
        rows = db.scalars(select(m.CareRelationship).where(predicate).order_by(m.CareRelationship.requested_at.desc())).all()
        return [out.relationship(db, row, user) for row in rows]

    @app.post("/v1/relationships/join")
    def join(data: s.Join, user: User, db: Db):
        if user.role != "patient":
            raise HTTPException(403, "Katılım hasta hesabıyla yapılır.")
        code = data.code.upper()
        code_hash = digest(code)
        if code.startswith("UZ-"):
            member = db.scalar(select(m.ClinicMember).where(m.ClinicMember.join_code_hash == code_hash))
            if not member or not lock_member(db, member.clinic_id, member.expert_id, code_hash=code_hash):
                raise HTTPException(400, "Katılım kodu geçersiz.")
            clinic_id, expert_id = member.clinic_id, member.expert_id
        else:
            clinic = db.scalar(select(m.Clinic).where(m.Clinic.invite_hash == code_hash))
            clinic_id, expert_id = (clinic.id, clinic.owner_id) if clinic else (None, None)
        if not expert_id or not clinic_available(db, db.get(m.Clinic, clinic_id)):
            raise HTTPException(400, "Katılım kodu geçersiz.")
        care = db.scalar(select(m.CareRelationship).where(m.CareRelationship.patient_id == user.id, m.CareRelationship.clinic_id == clinic_id))
        if care:
            if care.expert_id != expert_id:
                former = db.get(m.User, care.expert_id)
                clinic = db.get(m.Clinic, clinic_id)
                if care.status != "rejected" or is_clinic_expert(db, former, clinic):
                    raise HTTPException(409, "Bu klinikte mevcut bir takip kaydınız var. Uzman değişikliği için klinikle görüşün.")
                changed = db.execute(update(m.CareRelationship).where(
                    m.CareRelationship.id == care.id, m.CareRelationship.status == "rejected",
                    m.CareRelationship.expert_id == care.expert_id,
                ).values(expert_id=expert_id, status="pending", requested_at=m.timestamp(),
                         patient_seen_at="", expert_seen_at="")).rowcount
                if not changed:
                    raise HTTPException(409, "Katılım isteği başka bir cihazda değişti.")
                audit(db, user, care.id, "membership.requested_again")
                db.commit()
                db.refresh(care)
            return out.relationship(db, care, user)
        care = m.CareRelationship(patient_id=user.id, expert_id=expert_id, clinic_id=clinic_id)
        db.add(care)
        try:
            db.flush()
            result = out.relationship(db, care, user)
            db.commit()
            return result
        except IntegrityError:
            db.rollback()
            raise HTTPException(409, "Katılım isteğiniz zaten bulunuyor. Listeyi yenileyin.")

    @app.post("/v1/relationships/{care_id}/decision")
    def decision(care_id: str, data: s.Decision, user: User, db: Db):
        care = care_for_user(db, user, care_id, expert_only=True, approved=False, write=True)
        if care.status != "pending":
            raise HTTPException(409, "Bu katılım isteği zaten sonuçlandırıldı.")
        changed = db.execute(update(m.CareRelationship).where(m.CareRelationship.id == care_id, m.CareRelationship.status == "pending").values(status=data.decision)).rowcount
        if not changed:
            raise HTTPException(409, "Katılım isteği başka bir cihazda değişti.")
        audit(db, user, care_id, "membership." + data.decision)
        db.commit()
        db.refresh(care)
        return out.relationship(db, care, user)

    @app.get("/v1/relationships/{care_id}")
    def detail(care_id: str, user: User, db: Db):
        return out.detail(db, care_for_user(db, user, care_id, allow_closed=True), user)

    @app.post("/v1/relationships/{care_id}/seen")
    def seen(care_id: str, data: s.SeenInput, user: User, db: Db):
        care = care_for_user(db, user, care_id, write=True)
        message = db.get(m.Message, data.message_id)
        if not message or message.relationship_id != care.id:
            raise HTTPException(404, "Mesaj bulunamadı.")
        field = "expert_seen_at" if user.role == "expert" else "patient_seen_at"
        column = getattr(m.CareRelationship, field)
        db.execute(update(m.CareRelationship).where(m.CareRelationship.id == care.id, column < message.created_at).values(**{field: message.created_at}))
        db.commit()
        return {"ok": True}

    @app.get("/v1/exercises")
    def exercises(clinic_id: str, user: User, db: Db):
        clinic_for_expert(db, user, clinic_id)
        result = list(builtin_exercises().values())
        for row in db.scalars(select(m.Exercise).where((m.Exercise.clinic_id == clinic_id) | m.Exercise.clinic_id.is_(None))).all():
            value = out.fields(row, "id name description source")
            media = db.get(m.ExerciseMedia, row.id)
            value["media_id"] = media.media_id if media else None
            resource = db.get(m.ExerciseResource, row.id)
            value['video_url'] = resource.video_url if resource else ''
            value['body_region'] = 'Klinik içeriği'
            result.append(value)
        return result

    @app.post("/v1/exercises", status_code=201)
    def add_exercise(data: s.ExerciseInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        clinic_for_expert(db, user, data.clinic_id)
        if data.media_id:
            media = db.get(m.LibraryMedia, data.media_id)
            if not media or media.clinic_id != data.clinic_id:
                raise HTTPException(422, "İçerik bu kliniğe ait değil.")
        def save():
            row = m.Exercise(**data.model_dump(exclude={"media_id", "video_url"}))
            db.add(row)
            db.flush()
            if data.media_id:
                db.add(m.ExerciseMedia(exercise_id=row.id, media_id=data.media_id))
            if data.video_url:
                db.add(m.ExerciseResource(exercise_id=row.id, video_url=data.video_url))
            return {**out.fields(row, "id name description source"), "media_id": data.media_id, 'video_url': data.video_url}
        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    def program_values(data):
        values = data.model_dump(mode="json", exclude={"expected_revision"})
        for item in values["items"]:
            item["id"] = item["id"] or m.identifier()
        return values

    def check_media(db, care, data):
        for item in data.items:
            if item.exercise_id:
                reference = exercise_reference(db, care.clinic_id, item.exercise_id)
                item.diagram_key = reference.get('diagram_key')
                if not item.video_url:
                    item.video_url = reference.get('video_url', '')
                item.source_url = reference.get('source_url', '') if item.video_url == reference.get('video_url', '') else ''
            else:
                item.diagram_key = None
                item.source_url = ''
            if item.media_id:
                media = db.get(m.LibraryMedia, item.media_id)
                if not media or media.clinic_id != care.clinic_id:
                    raise HTTPException(422, "Görsel veya video bu kliniğin kütüphanesine ait değil.")

    @app.post("/v1/relationships/{care_id}/programs", status_code=201)
    def add_program(care_id: str, data: s.ProgramInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        care = care_for_user(db, user, care_id, expert_only=True, write=True)
        check_media(db, care, data)
        if data.expected_revision != 0:
            raise HTTPException(409, "Yeni programın önceki sürümü olamaz.")
        if any(item.id for item in data.items):
            raise HTTPException(422, "Yeni program öğelerinin kimliğini sunucu belirler.")
        def save():
            row = m.Program(relationship_id=care_id, **program_values(data))
            db.add(row)
            db.flush()
            result = out.program(row)
            db.add(m.ProgramRevision(program_id=row.id, revision=1, content=result))
            audit(db, user, row.id, "program.created")
            return result
        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @app.put("/v1/programs/{program_id}")
    def revise_program(program_id: str, data: s.ProgramInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        row = db.get(m.Program, program_id)
        if not row:
            raise HTTPException(404, "Program bulunamadı.")
        care = care_for_user(db, user, row.relationship_id, expert_only=True, write=True)
        db.refresh(row)
        check_media(db, care, data)
        def save():
            known = {item["id"] for item in row.items}
            if any(item.id and item.id not in known for item in data.items):
                raise HTTPException(422, "Program öğesi bu programa ait değil.")
            values = program_values(data)
            changed = db.execute(update(m.Program).where(m.Program.id == program_id, m.Program.revision == data.expected_revision).values(**values, revision=data.expected_revision + 1)).rowcount
            if not changed:
                raise HTTPException(409, "Program başka bir cihazda değişti. Yenileyin.")
            db.refresh(row)
            result = out.program(row)
            db.add(m.ProgramRevision(program_id=row.id, revision=row.revision, content=result))
            audit(db, user, row.id, "program.revised")
            return result
        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @app.post("/v1/programs/{program_id}/completions")
    def complete(program_id: str, data: s.CompletionInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        program = db.get(m.Program, program_id)
        if not program:
            raise HTTPException(404, "Program bulunamadı.")
        care = care_for_user(db, user, program.relationship_id, write=True)
        db.refresh(program)
        if user.role != "patient" or care.patient_id != user.id:
            raise HTTPException(403, "Geri bildirimi hasta kaydeder.")
        def save():
            snapshot = db.scalar(select(m.ProgramRevision).where(m.ProgramRevision.program_id == program_id, m.ProgramRevision.revision == data.program_revision))
            if not snapshot or not any(item["id"] == data.item_id for item in snapshot.content["items"]):
                raise HTTPException(422, "Görev programın belirtilen sürümünde bulunamadı.")
            content = snapshot.content
            day = data.scheduled_on.isoformat()
            today = datetime.now(ZoneInfo("Europe/Istanbul")).date()
            if data.scheduled_on > today or day < content["starts_on"] or (content["ends_on"] and day > content["ends_on"]) or data.scheduled_on.isoweekday() not in content["weekdays"]:
                raise HTTPException(422, "Bu tarihte planlanmış görev yok.")
            row = db.scalar(select(m.Completion).where(m.Completion.program_id == program_id, m.Completion.scheduled_on == day, m.Completion.item_id == data.item_id))
            values = data.model_dump(mode="json", exclude={"expected_revision"})
            if row:
                if data.program_revision != row.program_revision:
                    raise HTTPException(409, "Geçmiş geri bildirimin program sürümü değiştirilemez.")
                changed = db.execute(update(m.Completion).where(m.Completion.id == row.id, m.Completion.revision == data.expected_revision).values(**values, revision=data.expected_revision + 1, updated_at=m.timestamp())).rowcount
                if not changed:
                    raise HTTPException(409, "Geri bildirim başka bir cihazda değişti.")
                db.refresh(row)
            else:
                if not program.active:
                    raise HTTPException(409, "Bu program yeni uygulama kaydına kapalı.")
                if data.expected_revision:
                    raise HTTPException(409, "Geri bildirim bulunamadı. Yenileyin.")
                if data.program_revision != program.revision:
                    raise HTTPException(409, "Program güncellendi. Güncel programı açın.")
                row = m.Completion(program_id=program_id, relationship_id=care.id, **values)
                db.add(row)
                db.flush()
            audit(db, user, row.id, "completion.saved")
            return out.completion(row)
        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @app.post("/v1/relationships/{care_id}/metrics", status_code=201)
    def add_metric(care_id: str, data: s.MetricInput, user: User, db: Db):
        care = care_for_user(db, user, care_id, expert_only=True, write=True)
        row = m.MetricDefinition(clinic_id=care.clinic_id, **data.model_dump())
        db.add(row)
        db.commit()
        return out.metric(row)

    def create_message(db, care, user, **values):
        row = m.Message(relationship_id=care.id, sender_id=user.id, **values)
        db.add(row)
        db.flush()
        if notifications:
            enqueue_message(db, care, row, user)
        return row

    @app.post("/v1/relationships/{care_id}/messages", status_code=201)
    def send_message(care_id: str, data: s.MessageInput, request: Request, user: User, db: Db, idempotency_key: Key = None):
        care = care_for_user(db, user, care_id, write=True)
        if data.attachment_id:
            file = db.get(m.Attachment, data.attachment_id)
            if not file or file.relationship_id != care_id or file.uploader_id != user.id:
                raise HTTPException(422, "Dosya bu görüşmeye ait değil.")
        def save():
            return out.message(create_message(db, care, user, **data.model_dump()))
        return mutation(db, user, request, data.model_dump(mode="json"), idempotency_key, save)

    @app.post("/v1/relationships/{care_id}/attachments", status_code=201)
    def upload(care_id: str, file: UploadFile, user: User, db: Db):
        care = care_for_user(db, user, care_id, write=True)
        values = store_upload(file, storage)
        try:
            row = m.Attachment(relationship_id=care_id, uploader_id=user.id, **values)
            db.add(row)
            db.flush()
            audit(db, user, row.id, "attachment.created")
            create_message(db, care, user, attachment_id=row.id, body="")
            db.commit()
            return out.attachment(row)
        except Exception:
            (storage / values["storage_key"]).unlink(missing_ok=True)
            raise

    @app.get("/v1/attachments/{attachment_id}")
    def download(attachment_id: str, user: User, db: Db):
        row = db.get(m.Attachment, attachment_id)
        if not row:
            raise HTTPException(404, "Dosya bulunamadı.")
        care_for_user(db, user, row.relationship_id, allow_closed=True)
        path = storage / row.storage_key
        if not path.is_file():
            raise HTTPException(404, "Dosya bulunamadı.")
        return FileResponse(path, media_type=row.mime_type, filename=row.filename, content_disposition_type="attachment")

    return app
