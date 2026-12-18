from datetime import datetime, timezone
from uuid import uuid4

from sqlalchemy import JSON, Boolean, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column

from .database import Base


def identifier() -> str:
    return str(uuid4())


def timestamp() -> str:
    return datetime.now(timezone.utc).isoformat()


class User(Base):
    __tablename__ = "users"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    email: Mapped[str] = mapped_column(String(254), unique=True)
    password_hash: Mapped[str] = mapped_column(Text)
    name: Mapped[str] = mapped_column(String(100))
    role: Mapped[str] = mapped_column(String(20), default="patient")
    avatar: Mapped[str] = mapped_column(String(30), default="leaf")
    height_cm: Mapped[float | None] = mapped_column(Float, nullable=True)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class LoginSession(Base):
    __tablename__ = "sessions"
    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), index=True)
    expires_at: Mapped[str] = mapped_column(String(40))


class SessionDevice(Base):
    __tablename__ = "session_devices"
    token_hash: Mapped[str] = mapped_column(ForeignKey("sessions.token_hash", ondelete="CASCADE"), primary_key=True)
    platform: Mapped[str] = mapped_column(String(16))
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class PushDevice(Base):
    __tablename__ = "push_devices"
    token_hash: Mapped[str] = mapped_column(ForeignKey("sessions.token_hash", ondelete="CASCADE"), primary_key=True)
    installation_id: Mapped[str] = mapped_column(String(1024), unique=True)


class PushDelivery(Base):
    __tablename__ = "push_deliveries"
    __table_args__ = (UniqueConstraint("message_id", "token_hash"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    message_id: Mapped[str] = mapped_column(ForeignKey("messages.id", ondelete="CASCADE"))
    token_hash: Mapped[str] = mapped_column(ForeignKey("push_devices.token_hash", ondelete="CASCADE"), index=True)
    attempts: Mapped[int] = mapped_column(Integer, default=0)
    available_at: Mapped[str] = mapped_column(String(40), default=timestamp, index=True)
    lease_until: Mapped[str | None] = mapped_column(String(40), nullable=True)


class LoginAttempt(Base):
    __tablename__ = "login_attempts"
    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    count: Mapped[int] = mapped_column(Integer, default=0)
    window_start: Mapped[str] = mapped_column(String(40), default=timestamp)


class AccountEmailCode(Base):
    __tablename__ = "account_email_codes"
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    purpose: Mapped[str] = mapped_column(String(20), primary_key=True)
    code_hash: Mapped[str] = mapped_column(String(64), unique=True)
    expires_at: Mapped[str] = mapped_column(String(40))


class EmailVerification(Base):
    __tablename__ = "email_verifications"
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    email: Mapped[str] = mapped_column(String(254))
    verified_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class Clinic(Base):
    __tablename__ = "clinics"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    name: Mapped[str] = mapped_column(String(150))
    specialty: Mapped[str] = mapped_column(String(30))
    owner_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    invite_hash: Mapped[str] = mapped_column(String(64), unique=True)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class ExpertInvitation(Base):
    __tablename__ = "expert_invitations"
    token_hash: Mapped[str] = mapped_column(String(64), primary_key=True)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"))
    email: Mapped[str] = mapped_column(String(254))
    expires_at: Mapped[str] = mapped_column(String(40))
    used: Mapped[bool] = mapped_column(Boolean, default=False)


class ClinicMember(Base):
    __tablename__ = "clinic_members"
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), primary_key=True)
    expert_id: Mapped[str] = mapped_column(ForeignKey("users.id"), primary_key=True, index=True)
    join_code_hash: Mapped[str | None] = mapped_column(String(64), unique=True, nullable=True)


class ClinicMemberDeparture(Base):
    __tablename__ = "clinic_member_departures"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), index=True)
    expert_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    actor_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(Text)
    departed_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class ClinicTeamInvitation(Base):
    __tablename__ = "clinic_team_invitations"
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), primary_key=True)
    email: Mapped[str] = mapped_column(String(254), primary_key=True)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True)
    expires_at: Mapped[str] = mapped_column(String(40))


class CareRelationship(Base):
    __tablename__ = "care_relationships"
    __table_args__ = (UniqueConstraint("patient_id", "clinic_id"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    patient_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    expert_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"))
    status: Mapped[str] = mapped_column(String(20), default="pending")
    requested_at: Mapped[str] = mapped_column(String(40), default=timestamp)
    patient_seen_at: Mapped[str] = mapped_column(String(40), default="")
    expert_seen_at: Mapped[str] = mapped_column(String(40), default="")


class CareStateEvent(Base):
    __tablename__ = "care_state_events"
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), primary_key=True)
    revision: Mapped[int] = mapped_column(Integer, primary_key=True)
    expert_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    status: Mapped[str] = mapped_column(String(20))
    reason: Mapped[str] = mapped_column(Text)
    changed_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class CareTransfer(Base):
    __tablename__ = "care_transfers"
    __table_args__ = (UniqueConstraint("relationship_id", "open_slot"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    source_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    target_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    status: Mapped[str] = mapped_column(String(24), default="pending_patient")
    open_slot: Mapped[int | None] = mapped_column(Integer, nullable=True)
    patient_accepted_at: Mapped[str | None] = mapped_column(String(40), nullable=True)
    resolved_at: Mapped[str | None] = mapped_column(String(40), nullable=True)
    resolved_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class Exercise(Base):
    __tablename__ = "exercises"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str | None] = mapped_column(ForeignKey("clinics.id"), nullable=True)
    name: Mapped[str] = mapped_column(String(150))
    description: Mapped[str] = mapped_column(Text)
    source: Mapped[str] = mapped_column(String(150), default="Uzman içeriği")


class Program(Base):
    __tablename__ = "programs"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    title: Mapped[str] = mapped_column(String(150))
    kind: Mapped[str] = mapped_column(String(20), default="exercise")
    starts_on: Mapped[str] = mapped_column(String(10))
    ends_on: Mapped[str | None] = mapped_column(String(10), nullable=True)
    weekdays: Mapped[list] = mapped_column(JSON)
    items: Mapped[list] = mapped_column(JSON)
    note: Mapped[str] = mapped_column(Text, default="")
    revision: Mapped[int] = mapped_column(Integer, default=1)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class ProgramRevision(Base):
    __tablename__ = "program_revisions"
    __table_args__ = (UniqueConstraint("program_id", "revision"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    program_id: Mapped[str] = mapped_column(ForeignKey("programs.id"))
    revision: Mapped[int] = mapped_column(Integer)
    content: Mapped[dict] = mapped_column(JSON)
    changed_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class ExerciseProgramTemplate(Base):
    __tablename__ = "exercise_program_templates"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), index=True)
    author_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    title: Mapped[str] = mapped_column(String(150))
    search_title: Mapped[str] = mapped_column(Text)
    weekdays: Mapped[list] = mapped_column(JSON)
    items: Mapped[list] = mapped_column(JSON)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class Completion(Base):
    __tablename__ = "completions"
    __table_args__ = (UniqueConstraint("program_id", "scheduled_on", "item_id"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    program_id: Mapped[str] = mapped_column(ForeignKey("programs.id"))
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    scheduled_on: Mapped[str] = mapped_column(String(10))
    item_id: Mapped[str] = mapped_column(String(36))
    program_revision: Mapped[int] = mapped_column(Integer)
    state: Mapped[str] = mapped_column(String(20))
    pain: Mapped[int | None] = mapped_column(Integer, nullable=True)
    body_area: Mapped[str] = mapped_column(String(80), default="")
    note: Mapped[str] = mapped_column(Text, default="")
    revision: Mapped[int] = mapped_column(Integer, default=1)
    updated_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class MetricDefinition(Base):
    __tablename__ = "metric_definitions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), index=True)
    name: Mapped[str] = mapped_column(String(150))
    unit: Mapped[str] = mapped_column(String(25))
    body_area: Mapped[str] = mapped_column(String(80), default="")
    side: Mapped[str] = mapped_column(String(20), default="none")
    minimum: Mapped[float | None] = mapped_column(Float, nullable=True)
    maximum: Mapped[float | None] = mapped_column(Float, nullable=True)


class Assessment(Base):
    __tablename__ = "assessments"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    expert_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    occurred_at: Mapped[str] = mapped_column(String(40))
    values: Mapped[list] = mapped_column(JSON)
    shared_note: Mapped[str] = mapped_column(Text, default="")
    private_note: Mapped[str] = mapped_column(Text, default="")
    diagnosis: Mapped[str] = mapped_column(Text, default="")
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class AssessmentCorrection(Base):
    __tablename__ = "assessment_corrections"
    assessment_id: Mapped[str] = mapped_column(ForeignKey("assessments.id"), primary_key=True)
    revision: Mapped[int] = mapped_column(Integer, primary_key=True)
    expert_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    reason: Mapped[str] = mapped_column(Text)
    previous: Mapped[dict] = mapped_column(JSON)
    corrected_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class Message(Base):
    __tablename__ = "messages"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    sender_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    body: Mapped[str] = mapped_column(Text, default="")
    attachment_id: Mapped[str | None] = mapped_column(ForeignKey("attachments.id"), nullable=True)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class Attachment(Base):
    __tablename__ = "attachments"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    uploader_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    filename: Mapped[str] = mapped_column(String(200))
    mime_type: Mapped[str] = mapped_column(String(80))
    size: Mapped[int] = mapped_column(Integer)
    storage_key: Mapped[str] = mapped_column(String(40), unique=True)


class Mutation(Base):
    __tablename__ = "mutations"
    key: Mapped[str] = mapped_column(String(64), primary_key=True)
    digest: Mapped[str] = mapped_column(String(64))
    result: Mapped[dict] = mapped_column(JSON)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class AuditEntry(Base):
    __tablename__ = "audit_entries"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    actor_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    entity_id: Mapped[str] = mapped_column(String(36))
    action: Mapped[str] = mapped_column(String(50))
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class ProfilePhoto(Base):
    __tablename__ = "profile_photos"
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id", ondelete="CASCADE"), primary_key=True)
    storage_key: Mapped[str] = mapped_column(String(40), unique=True)
    updated_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class LibraryMedia(Base):
    __tablename__ = "library_media"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), index=True)
    uploader_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    filename: Mapped[str] = mapped_column(String(200))
    mime_type: Mapped[str] = mapped_column(String(80))
    size: Mapped[int] = mapped_column(Integer)
    storage_key: Mapped[str] = mapped_column(String(40), unique=True)


class ExerciseMedia(Base):
    __tablename__ = "exercise_media"
    exercise_id: Mapped[str] = mapped_column(ForeignKey("exercises.id"), primary_key=True)
    media_id: Mapped[str] = mapped_column(ForeignKey("library_media.id"))


class ExerciseResource(Base):
    __tablename__ = "exercise_resources"
    exercise_id: Mapped[str] = mapped_column(ForeignKey("exercises.id"), primary_key=True)
    video_url: Mapped[str] = mapped_column(String(300), default="")


class ClinicFood(Base):
    __tablename__ = "clinic_foods"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), index=True)
    author_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    name: Mapped[str] = mapped_column(String(160))
    category: Mapped[str] = mapped_column(String(80))
    nutrients: Mapped[dict] = mapped_column(JSON)
    recipe: Mapped[str] = mapped_column(Text, default="")
    energy_method: Mapped[str] = mapped_column(String(30))
    yield_grams: Mapped[float] = mapped_column(Float, default=100)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class NutritionPlan(Base):
    __tablename__ = "nutrition_plans"
    __table_args__ = (UniqueConstraint("relationship_id", "week_start"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    relationship_id: Mapped[str] = mapped_column(ForeignKey("care_relationships.id"), index=True)
    title: Mapped[str] = mapped_column(String(150))
    week_start: Mapped[str] = mapped_column(String(10))
    days: Mapped[list] = mapped_column(JSON)
    energy: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    revision: Mapped[int] = mapped_column(Integer, default=1)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)
    updated_at: Mapped[str] = mapped_column(String(40), default=timestamp)


class NutritionRevision(Base):
    __tablename__ = "nutrition_revisions"
    __table_args__ = (UniqueConstraint("plan_id", "revision"),)
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    plan_id: Mapped[str] = mapped_column(ForeignKey("nutrition_plans.id"))
    revision: Mapped[int] = mapped_column(Integer)
    content: Mapped[dict] = mapped_column(JSON)


class MealTemplate(Base):
    __tablename__ = "meal_templates"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=identifier)
    clinic_id: Mapped[str] = mapped_column(ForeignKey("clinics.id"), index=True)
    author_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    title: Mapped[str] = mapped_column(String(150))
    days: Mapped[list] = mapped_column(JSON)
    created_at: Mapped[str] = mapped_column(String(40), default=timestamp)
