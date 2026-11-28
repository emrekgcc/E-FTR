from starlette.responses import JSONResponse


class RequestSizeLimit:
    def __init__(self, app, maximum=26 * 1024 * 1024):
        self.app, self.maximum = app, maximum

    async def __call__(self, scope, receive, send):
        if scope["type"] != "http":
            return await self.app(scope, receive, send)
        headers = dict(scope.get("headers", []))
        length = headers.get(b"content-length")
        if length and (not length.isdigit() or int(length) > self.maximum):
            return await JSONResponse({"detail": "İstek boyutu sınırı aşıldı."}, status_code=413)(scope, receive, send)
        total = 0

        async def bounded_receive():
            nonlocal total
            message = await receive()
            total += len(message.get("body", b""))
            if total > self.maximum:
                # Çok büyük gövdeyi ayrıştırıcıya vermeden isteği kes.
                from starlette.exceptions import HTTPException
                raise HTTPException(413, "İstek boyutu sınırı aşıldı.")
            return message

        await self.app(scope, bounded_receive, send)
