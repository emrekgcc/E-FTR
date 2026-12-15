import json
from io import BytesIO
from typing import Annotated
from uuid import UUID
from zipfile import ZIP_DEFLATED, ZIP_STORED, ZipFile

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import Response
from sqlalchemy import select
from sqlalchemy.orm import Session

from . import models as m, records as out, schemas as s
from .access import care_for_user

MAX_EXPORT_BYTES = 50 * 1024 * 1024
EXTENSIONS = {
    "application/pdf": "pdf",
    "image/jpeg": "jpg",
    "image/png": "png",
    "video/mp4": "mp4",
}


def export_routes(database, current_user, storage):
    router = APIRouter(prefix="/v1/relationships")
    Db = Annotated[Session, Depends(database)]
    User = Annotated[m.User, Depends(current_user)]

    @router.post("/{care_id}/export")
    def export_followup(care_id: str, data: s.CareExportInput, user: User, db: Db):
        care = care_for_user(db, user, care_id, allow_closed=True, write=True)
        if db.get(m.Clinic, care.clinic_id).specialty != "physiotherapy":
            raise HTTPException(404, "FTR takibi bulunamadı.")

        patient = db.get(m.User, care.patient_id)
        detail = out.detail(db, care, patient)
        used_metrics = {
            value.get("metric_id")
            for assessment in detail["assessments"]
            for value in assessment["values"]
        }
        programs = [program for program in detail["programs"] if program["kind"] == "exercise"]
        program_ids = {program["id"] for program in programs}
        report = {
            "format_version": 1,
            "exported_at": m.timestamp(),
            "followup": {key: detail[key] for key in (
                "id", "clinic_name", "patient_name", "expert_name", "status", "requested_at",
            )},
            "closed_at": detail.get("closed_at"),
            "assessments": detail["assessments"],
            "metrics": [metric for metric in detail["metrics"] if metric["id"] in used_metrics],
            "programs": programs,
            "feedback": [feedback for feedback in detail["completions"] if feedback["program_id"] in program_ids],
            "messages": detail["messages"],
            "attachments": detail["attachments"],
        }

        archived = {}
        total_bytes = 0
        if data.include_attachments:
            for file in db.scalars(select(m.Attachment).where(m.Attachment.relationship_id == care.id)):
                total_bytes += file.size
                if total_bytes > MAX_EXPORT_BYTES:
                    raise HTTPException(413, "Ek dosyalar 50 MB sınırını aşıyor. Ekleri ayrı indirin.")
                entry = f"ekler/{UUID(file.id)}.{EXTENSIONS.get(file.mime_type, 'bin')}"
                path = storage / str(UUID(file.storage_key))
                if path.is_symlink() or not path.is_file() or path.stat().st_size != file.size:
                    raise HTTPException(409, "Bir ek dosya okunamadı. Ekleri ayrı indirmeyi deneyin.")
                archived[file.id] = (entry, path)
            for metadata in report["attachments"]:
                metadata["archive_path"] = archived[metadata["id"]][0]

        manifest = json.dumps(report, ensure_ascii=False, allow_nan=False, indent=2).encode()
        if total_bytes + len(manifest) > MAX_EXPORT_BYTES:
            raise HTTPException(413, "Arşiv 50 MB sınırını aşıyor.")

        output = BytesIO()
        with ZipFile(output, "w") as archive:
            archive.writestr("takip.json", manifest, compress_type=ZIP_DEFLATED)
            for entry, path in archived.values():
                try:
                    archive.write(path, entry, compress_type=ZIP_STORED)
                except OSError:
                    raise HTTPException(409, "Bir ek dosya okunamadı. Ekleri ayrı indirmeyi deneyin.") from None
        db.add(m.AuditEntry(actor_id=user.id, entity_id=care.id, action="care.exported"))
        db.commit()
        return Response(
            output.getvalue(), media_type="application/zip",
            headers={"Content-Disposition": 'attachment; filename="eftr-takip.zip"'},
        )

    return router
