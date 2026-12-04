"""Layanan API Tampt.

Jalankan lokal:  uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
"""

from __future__ import annotations

import json
import logging
import time
import uuid
from datetime import datetime, timezone
from pathlib import Path

from dotenv import load_dotenv
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from pydantic import ValidationError
from starlette.concurrency import run_in_threadpool

from . import errors
from .config import Settings
from .instructions import INSTRUCTION_VERSION
from .providers.base import Provider, ProviderBlocked, ProviderTimeout, ProviderUnavailable
from .providers.fake import FakeProvider
from .quota import QuotaStore
from .rules import build_response
from .schemas import MAX_REQUEST_BYTES, ComposeRequest, ReportRequest, ReportResponse

log = logging.getLogger("tampt.api")


def make_provider(settings: Settings) -> Provider:
    if settings.provider == "gemini":
        if not settings.gemini_api_key:
            raise RuntimeError("TAMPT_PROVIDER=gemini membutuhkan GEMINI_API_KEY")
        from .providers.gemini import GeminiProvider

        return GeminiProvider(settings.gemini_api_key, settings.gemini_model, settings.gemini_timeout_seconds)
    return FakeProvider()


def _error_response(err: errors.ApiError, request_id: str | None = None) -> JSONResponse:
    headers = {"Retry-After": str(err.retry_after)} if err.retry_after else None
    body = {"schemaVersion": 1, "requestId": request_id, "error": {"code": err.code, "message": err.message}}
    return JSONResponse(status_code=err.status, content=body, headers=headers)


async def _read_json_body(request: Request) -> bytes:
    raw = await request.body()
    if len(raw) > MAX_REQUEST_BYTES:
        raise errors.payload_too_large()
    return raw


def _first_error(exc: ValidationError) -> str:
    first = exc.errors()[0]
    loc = ".".join(str(p) for p in first.get("loc", ()))
    return f"{loc}: {first.get('msg', 'tidak valid')}" if loc else first.get("msg", "tidak valid")


def create_app(
    settings: Settings | None = None,
    provider: Provider | None = None,
    quota: QuotaStore | None = None,
) -> FastAPI:
    settings = settings or Settings.from_env()
    provider = provider or make_provider(settings)
    quota = quota or QuotaStore(settings.daily_limit_global, settings.daily_limit_install)

    app = FastAPI(title="Tampt API", version="0.2.0")
    app.state.settings = settings
    app.state.provider = provider
    app.state.quota = quota

    @app.exception_handler(errors.ApiError)
    async def _api_error(_: Request, exc: errors.ApiError):
        return _error_response(exc)

    def _check_access(request: Request) -> str:
        if settings.app_key and request.headers.get("X-Tampt-Key") != settings.app_key:
            raise errors.app_check_required()
        install_id = request.headers.get("X-Install-Id", "").strip()
        if not (8 <= len(install_id) <= 64):
            raise errors.invalid_input("Header X-Install-Id wajib diisi.")
        return install_id

    @app.get("/healthz")
    async def healthz():
        return {"status": "ok"}

    @app.post("/v1/compose")
    async def compose(request: Request):
        started = time.monotonic()
        raw = await _read_json_body(request)
        try:
            req = ComposeRequest.model_validate_json(raw)
        except ValidationError as exc:
            raise errors.invalid_input(_first_error(exc)) from None
        install_id = _check_access(request)
        if not settings.generation_enabled:
            raise errors.generation_disabled()

        allow_question = not req.must_finalize
        quota.reserve(install_id)
        code = "OK"
        usage: dict[str, int] = {}
        try:
            try:
                draft = await run_in_threadpool(provider.compose, req, allow_question)
            except ProviderBlocked:
                raise errors.content_blocked() from None
            except ProviderTimeout:
                raise errors.model_timeout() from None
            except ProviderUnavailable:
                raise errors.model_unavailable() from None
            usage = draft.usage
            response = build_response(req, draft)
            return JSONResponse(response.model_dump(exclude_none=True))
        except errors.ApiError as err:
            code = err.code
            return _error_response(err, req.requestId)
        finally:
            # Log teknis tanpa isi prompt atau jawaban.
            log.info(
                "compose request=%s code=%s provider=%s model=%s instr=%s turns=%d depth=%s ms=%d tokens=%s",
                req.requestId, code, provider.name, provider.model, INSTRUCTION_VERSION, len(req.turns),
                req.depth.value, int((time.monotonic() - started) * 1000), usage,
            )

    @app.post("/v1/reports")
    async def reports(request: Request):
        raw = await _read_json_body(request)
        try:
            rep = ReportRequest.model_validate_json(raw)
        except ValidationError as exc:
            raise errors.invalid_input(_first_error(exc)) from None
        _check_access(request)
        report_id = f"rep-{uuid.uuid4().hex[:12]}"
        record = {
            "reportId": report_id,
            "receivedAt": datetime.now(timezone.utc).isoformat(),
            **rep.model_dump(exclude_none=True),
        }
        path = Path(settings.reports_path)
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("a", encoding="utf-8") as fh:
            fh.write(json.dumps(record, ensure_ascii=False) + "\n")
        log.info("report id=%s kind=%s reason=%s", report_id, rep.outputKind, rep.reason.value)
        return ReportResponse(reportId=report_id).model_dump()

    return app


def _build_default_app() -> FastAPI:
    load_dotenv()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    return create_app()


app = _build_default_app()
