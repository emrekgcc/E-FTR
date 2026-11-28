from pathlib import Path

from fastapi import HTTPException, UploadFile

from .models import identifier


def store_upload(file: UploadFile, directory: Path):
    key = identifier()
    path = directory / key
    size, signature = 0, b""
    try:
        with path.open("xb") as output:
            while chunk := file.file.read(65536):
                if not signature:
                    signature = chunk[:32]
                size += len(chunk)
                if size > 25 * 1024 * 1024:
                    raise HTTPException(413, "Dosya 25 MB sınırını aşıyor.")
                output.write(chunk)
        types = [(b"%PDF-", "application/pdf"), (b"\x89PNG\r\n\x1a\n", "image/png"), (b"\xff\xd8\xff", "image/jpeg")]
        mime = next((mime for prefix, mime in types if signature.startswith(prefix)), None)
        if len(signature) >= 12 and signature[4:8] == b"ftyp":
            mime = "video/mp4"
        if not mime or (file.content_type and file.content_type not in (mime, "application/octet-stream")):
            raise HTTPException(415, "Yalnızca PDF, PNG, JPEG ve MP4 dosyaları destekleniyor.")
        filename = (file.filename or "dosya").replace("\\", "/").split("/")[-1]
        filename = "".join(char for char in filename if ord(char) >= 32)[:200] or "dosya"
        return {"filename": filename, "mime_type": mime, "size": size, "storage_key": key}
    except Exception:
        path.unlink(missing_ok=True)
        raise
    finally:
        file.file.close()
