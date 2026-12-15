from datetime import date, datetime
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, StringConstraints, field_validator, model_validator

Password = Annotated[str, StringConstraints(strip_whitespace=False)]


class Input(BaseModel):
    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True, allow_inf_nan=False)


class Login(Input):
    email: EmailStr
    password: Password = Field(min_length=1, max_length=200)


class Register(Login):
    name: str = Field(min_length=2, max_length=100)
    password: Password = Field(min_length=12, max_length=200)


class Activate(Register):
    invitation: str = Field(min_length=20, max_length=200)


class AccountEmail(Input):
    email: EmailStr


class EmailCode(Input):
    code: str = Field(min_length=32, max_length=100)


class PasswordReset(EmailCode):
    password: Password = Field(min_length=12, max_length=200)


class TeamInvite(Input):
    email: EmailStr


class Profile(Input):
    name: str = Field(min_length=2, max_length=100)
    avatar: Literal["leaf", "sun", "wave", "mountain"] = "leaf"
    height_cm: float | None = Field(default=None, gt=0, le=300)


class Join(Input):
    code: str = Field(min_length=6, max_length=100)


class Decision(Input):
    decision: Literal["approved", "rejected"]


class CareStateInput(Input):
    status: Literal["approved", "closed"]
    expected_revision: int = Field(ge=0)
    reason: str = Field(min_length=3, max_length=1000)


class CareExportInput(Input):
    include_attachments: bool = False


class SeenInput(Input):
    message_id: str = Field(min_length=1, max_length=36)


class ExerciseInput(Input):
    clinic_id: str
    name: str = Field(min_length=2, max_length=150)
    description: str = Field(min_length=2, max_length=4000)
    source: str = Field(default="Uzman içeriği", max_length=150)
    media_id: str | None = None
    video_url: str = Field(default='', max_length=300)

    @field_validator('video_url')
    @classmethod
    def valid_video(cls, value):
        from .exercise_catalog import youtube_url
        return youtube_url(value)


class ExerciseDosage(Input):
    sets: int | None = Field(default=None, ge=1, le=100)
    repetitions: int | None = Field(default=None, ge=1, le=1000)
    duration_seconds: int | None = Field(default=None, ge=1, le=86400)


class TemplateExercise(ExerciseDosage):
    exercise_id: str = Field(min_length=1, max_length=80)


class ProgramItem(ExerciseDosage):
    id: str | None = None
    name: str = Field(min_length=2, max_length=150)
    description: str = Field(default="", max_length=4000)
    note: str = Field(default="", max_length=2000)
    media_id: str | None = None
    exercise_id: str | None = Field(default=None, max_length=80)
    video_url: str = Field(default='', max_length=300)
    diagram_key: str | None = Field(default=None, max_length=50)
    source_url: str = Field(default='', max_length=500)

    @field_validator('video_url')
    @classmethod
    def valid_video(cls, value):
        from .exercise_catalog import youtube_url
        return youtube_url(value)


class ProgramSchedule(Input):
    title: str = Field(min_length=2, max_length=150)
    weekdays: list[int] = Field(min_length=1, max_length=7)

    @field_validator("weekdays")
    @classmethod
    def valid_weekdays(cls, value):
        if len(set(value)) != len(value) or any(day not in range(1, 8) for day in value):
            raise ValueError("Günler 1–7 arasında ve birbirinden farklı olmalıdır.")
        return sorted(value)


class ExerciseTemplateInput(ProgramSchedule):
    items: list[TemplateExercise] = Field(min_length=1, max_length=40)


class ProgramInput(ProgramSchedule):
    kind: Literal["exercise", "nutrition"] = "exercise"
    starts_on: date
    ends_on: date | None = None
    items: list[ProgramItem] = Field(min_length=1, max_length=40)
    note: str = Field(default="", max_length=4000)
    expected_revision: int = Field(default=0, ge=0)

    @model_validator(mode="after")
    def valid_dates(self):
        if self.ends_on and self.ends_on < self.starts_on:
            raise ValueError("Bitiş başlangıçtan önce olamaz.")
        ids = [item.id for item in self.items if item.id]
        if len(ids) != len(set(ids)):
            raise ValueError("Program öğeleri tekrarlanamaz.")
        return self


class CompletionInput(Input):
    scheduled_on: date
    item_id: str
    program_revision: int = Field(ge=1)
    expected_revision: int = Field(default=0, ge=0)
    state: Literal["completed", "partial", "unable"]
    pain: int | None = Field(default=None, ge=0, le=10)
    body_area: str = Field(default="", max_length=80)
    note: str = Field(default="", max_length=4000)


class MetricInput(Input):
    name: str = Field(min_length=2, max_length=150)
    unit: str = Field(min_length=1, max_length=25)
    body_area: str = Field(default="", max_length=80)
    side: Literal["none", "left", "right", "both"] = "none"
    minimum: float | None = None
    maximum: float | None = None

    @model_validator(mode="after")
    def valid_range(self):
        if self.minimum is not None and self.maximum is not None and self.minimum >= self.maximum:
            raise ValueError("Alt sınır üst sınırdan küçük olmalıdır.")
        return self


class Reading(Input):
    metric_id: str
    value: float | None = None
    method: str = Field(min_length=1, max_length=150)
    device: str = Field(default="", max_length=150)


class AssessmentInput(Input):
    occurred_at: datetime
    values: list[Reading] = Field(min_length=1, max_length=40)
    shared_note: str = Field(default="", max_length=8000)
    private_note: str = Field(default="", max_length=8000)
    diagnosis: str = Field(default="", max_length=2000)

    @model_validator(mode="after")
    def valid_readings(self):
        if self.occurred_at.tzinfo is None:
            raise ValueError("Ölçüm zamanı saat dilimi içermelidir.")
        ids = [reading.metric_id for reading in self.values]
        if len(ids) != len(set(ids)) or all(reading.value is None for reading in self.values):
            raise ValueError("En az bir ölçüm girilmeli, ölçütler tekrarlanmamalıdır.")
        return self


class AssessmentCorrectionInput(AssessmentInput):
    expected_revision: int = Field(ge=1)
    reason: str = Field(min_length=3, max_length=1000)


class MessageInput(Input):
    body: str = Field(default="", max_length=8000)
    attachment_id: str | None = None

    @model_validator(mode="after")
    def not_empty(self):
        if not self.body and not self.attachment_id:
            raise ValueError("Mesaj veya dosya gerekli.")
        return self
