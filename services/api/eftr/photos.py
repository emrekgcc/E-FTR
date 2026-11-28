from io import BytesIO
from pathlib import Path
import warnings

from fastapi import APIRouter, Depends, HTTPException, UploadFile
from fastapi.responses import FileResponse
from PIL import Image, ImageOps, UnidentifiedImageError
from sqlalchemy import select

from . import models as m


def photo_routes(database, current_user, storage: Path):
    router = APIRouter(prefix="/v1")

    @router.get("/profile-photo/{user_id}")
    def read_photo(user_id: str, db=Depends(database), user=Depends(current_user)):
        if user_id != user.id:
            care = db.scalar(select(m.CareRelationship.id).where(
                m.CareRelationship.status == "approved",
                ((m.CareRelationship.patient_id == user_id) & (m.CareRelationship.expert_id == user.id)) |
                ((m.CareRelationship.expert_id == user_id) & (m.CareRelationship.patient_id == user.id)),
            ).limit(1))
            if not care:
                raise HTTPException(404, "Profil görseli bulunamadı.")
        photo = db.get(m.ProfilePhoto, user_id)
        if not photo or not (storage / photo.storage_key).is_file():
            raise HTTPException(404, "Profil görseli bulunamadı.")
        return FileResponse(storage / photo.storage_key, media_type="image/jpeg")

    @router.post("/profile-photo", status_code=201)
    def upload_photo(file: UploadFile, db=Depends(database), user=Depends(current_user)):
        raw = file.file.read(5 * 1024 * 1024 + 1)
        file.file.close()
        if len(raw) > 5 * 1024 * 1024:
            raise HTTPException(413, "Profil fotoğrafı en fazla 5 MB olabilir.")
        try:
            with warnings.catch_warnings():
                warnings.simplefilter("error", Image.DecompressionBombWarning)
                with Image.open(BytesIO(raw)) as original:
                    if original.format not in ("JPEG", "PNG") or original.width * original.height > 20_000_000:
                        raise HTTPException(415, "Geçerli ve en fazla 20 megapiksel JPEG veya PNG seçin.")
                    image = ImageOps.exif_transpose(original).convert("RGB")
                    image.thumbnail((640, 640))
        except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError, Image.DecompressionBombWarning):
            raise HTTPException(415, "Görsel okunamadı. JPEG veya PNG seçin.")
        key = m.identifier()
        path = storage / key
        previous = db.get(m.ProfilePhoto, user.id)
        old_key = previous.storage_key if previous else None
        try:
            image.save(path, format="JPEG", quality=88, exif=b"")
            if previous:
                previous.storage_key, previous.updated_at = key, m.timestamp()
            else:
                db.add(m.ProfilePhoto(user_id=user.id, storage_key=key))
            db.commit()
        except Exception:
            path.unlink(missing_ok=True)
            raise
        if old_key:
            (storage / old_key).unlink(missing_ok=True)
        return {"ok": True}

    @router.delete("/profile-photo")
    def delete_photo(db=Depends(database), user=Depends(current_user)):
        photo = db.get(m.ProfilePhoto, user.id)
        if photo:
            key = photo.storage_key
            db.delete(photo)
            db.commit()
            (storage / key).unlink(missing_ok=True)
        return {"ok": True}

    return router
