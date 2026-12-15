from pathlib import Path
import warnings

from fastapi import APIRouter, Depends, HTTPException, UploadFile
from fastapi.responses import FileResponse
from sqlalchemy import select
from PIL import Image, UnidentifiedImageError

from . import models as m, records as out
from .access import clinic_available, clinic_for_expert, is_clinic_expert
from .files import store_upload


def media_routes(database, current_user, storage: Path):
    router = APIRouter(prefix="/v1")

    @router.get("/clinics/{clinic_id}/media")
    def list_media(clinic_id: str, db=Depends(database), user=Depends(current_user)):
        clinic_for_expert(db, user, clinic_id)
        return [out.attachment(row) for row in db.scalars(select(m.LibraryMedia).where(m.LibraryMedia.clinic_id == clinic_id)).all()]

    @router.post("/clinics/{clinic_id}/media", status_code=201)
    def upload_media(clinic_id: str, file: UploadFile, db=Depends(database), user=Depends(current_user)):
        clinic_for_expert(db, user, clinic_id)
        values = store_upload(file, storage)
        path = storage / values["storage_key"]
        if values["mime_type"] == "application/pdf":
            path.unlink(missing_ok=True)
            raise HTTPException(415, "Kütüphane içeriği için görsel veya MP4 video seçin.")
        try:
            if values["mime_type"].startswith("image/"):
                try:
                    with warnings.catch_warnings():
                        warnings.simplefilter("error", Image.DecompressionBombWarning)
                        with Image.open(path) as image:
                            if image.width * image.height > 20_000_000:
                                raise HTTPException(415, "Görsel en fazla 20 megapiksel olabilir.")
                            image.verify()
                except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError, Image.DecompressionBombWarning):
                    raise HTTPException(415, "Görsel okunamadı. Geçerli JPEG veya PNG seçin.")
            row = m.LibraryMedia(clinic_id=clinic_id, uploader_id=user.id, **values)
            db.add(row)
            db.commit()
            return out.attachment(row)
        except Exception:
            path.unlink(missing_ok=True)
            raise

    def authorized_media(media_id, db, user):
        row = db.get(m.LibraryMedia, media_id)
        if not row:
            raise HTTPException(404, "İçerik bulunamadı.")
        clinic = db.get(m.Clinic, row.clinic_id)
        if not clinic_available(db, clinic):
            raise HTTPException(404, "İçerik bulunamadı.")
        allowed = is_clinic_expert(db, user, clinic)
        if not allowed and user.role == "patient":
            revisions = db.scalars(select(m.ProgramRevision).join(m.Program, m.ProgramRevision.program_id == m.Program.id).join(m.CareRelationship, m.Program.relationship_id == m.CareRelationship.id).where(
                m.CareRelationship.patient_id == user.id, m.CareRelationship.clinic_id == row.clinic_id,
                m.CareRelationship.status.in_(("approved", "closed")),
            )).all()
            allowed = any(item.get("media_id") == media_id for revision in revisions for item in revision.content["items"])
        if not allowed or not (storage / row.storage_key).is_file():
            raise HTTPException(404, "İçerik bulunamadı.")
        return row

    @router.get("/library-media/{media_id}/info")
    def media_info(media_id: str, db=Depends(database), user=Depends(current_user)):
        return out.attachment(authorized_media(media_id, db, user))

    @router.get("/library-media/{media_id}")
    def read_media(media_id: str, db=Depends(database), user=Depends(current_user)):
        row = authorized_media(media_id, db, user)
        return FileResponse(storage / row.storage_key, media_type=row.mime_type, filename=row.filename)

    return router
