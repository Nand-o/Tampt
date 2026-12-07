"""Harness uji smoke AI-02 untuk empat kasus sintetis Tampt (fake atau Gemini nyata).

Contoh dry-run lokal (bukan bukti Gemini AI-02):
  python evals/run_smoke.py --provider fake --out ../Tampt_Rencana_Lanjutan/bukti/AI-02/dry-run-fake

Contoh smoke Gemini nyata (butuh GEMINI_API_KEY di env atau backend/.env):
  python evals/run_smoke.py --provider gemini --check-model
"""

from __future__ import annotations

import argparse
import asyncio
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import time
from typing import Any

EVALS_DIR = Path(__file__).resolve().parent
REPO_ROOT = EVALS_DIR.parent
BACKEND_DIR = REPO_ROOT / "backend"
WIB = timezone(timedelta(hours=7))

if str(EVALS_DIR) not in sys.path:
    sys.path.insert(0, str(EVALS_DIR))
import validate_dataset  # noqa: E402


def _ensure_backend_path() -> None:
    if str(BACKEND_DIR) not in sys.path:
        sys.path.insert(0, str(BACKEND_DIR))


def _load_backend_dotenv() -> None:
    env_path = BACKEND_DIR / ".env"
    if not env_path.is_file():
        return
    try:
        from dotenv import load_dotenv

        load_dotenv(env_path, override=False)
    except ImportError:
        pass


def git_short_sha() -> str:
    try:
        proc = subprocess.run(
            ["git", "-C", str(REPO_ROOT), "rev-parse", "--short", "HEAD"],
            capture_output=True,
            text=True,
            check=True,
            timeout=5,
        )
        return proc.stdout.strip()
    except Exception:
        return "unknown"


def now_wib_iso() -> str:
    return datetime.now(WIB).isoformat(timespec="seconds")


def classify_failure(error_code: str | None, exc: BaseException | None = None) -> str:
    if error_code:
        mapping = {
            "CONTENT_BLOCKED": "konten_diblokir",
            "MODEL_TIMEOUT": "timeout",
            "MODEL_INVALID_OUTPUT": "format_keluaran",
            "MODEL_UNAVAILABLE": "akses_atau_layanan_model",
            "INVALID_INPUT": "masukan_tidak_valid",
            "RATE_LIMITED": "kuota",
        }
        return mapping.get(error_code, "error_api")
    if exc is None:
        return "tidak_ada"
    text = f"{type(exc).__name__}: {exc}".lower()
    if "api_key" in text or "permission" in text or "unauthenticated" in text or "401" in text or "403" in text:
        return "kunci"
    if "not found" in text or "404" in text or "model" in text:
        return "akses_model"
    if "timeout" in text or "timed out" in text:
        return "timeout"
    if "connect" in text or "dns" in text or "network" in text or "socket" in text:
        return "jaringan"
    if "import" in text or "module" in text or "attribute" in text:
        return "sdk"
    return "lainnya"


class _UsageSpyProvider:
    """Membungkus Provider untuk merekam usage token tanpa mengubah kode backend."""

    def __init__(self, inner: Any) -> None:
        self._inner = inner
        self.name = inner.name
        self.model = inner.model
        self.last_usage: dict[str, int] = {}

    def compose(self, req: Any, allow_question: bool) -> Any:
        self.last_usage = {}
        draft = self._inner.compose(req, allow_question)
        self.last_usage = dict(getattr(draft, "usage", None) or {})
        return draft


def sum_tokens(items: list[dict[str, int]]) -> dict[str, int]:
    total = {"input": 0, "output": 0, "thoughts": 0}
    for item in items:
        for key in total:
            total[key] += int(item.get(key, 0) or 0)
    return total


def check_gemini_model(api_key: str, model: str) -> dict[str, Any]:
    try:
        from google import genai
    except Exception as exc:
        return {
            "checked": True,
            "available": False,
            "requestedModel": model,
            "failureCategory": classify_failure(None, exc),
            "detail": f"Gagal memuat SDK google-genai: {type(exc).__name__}",
        }
    try:
        client = genai.Client(api_key=api_key)
        info = client.models.get(model=model)
        return {
            "checked": True,
            "available": True,
            "requestedModel": model,
            "resolvedName": getattr(info, "name", model),
            "displayName": getattr(info, "display_name", None),
        }
    except Exception as exc:
        return {
            "checked": True,
            "available": False,
            "requestedModel": model,
            "failureCategory": classify_failure(None, exc),
            "detail": f"{type(exc).__name__}: {str(exc)[:240]}",
        }


def _match_fixture_answer(fixture: dict[str, Any], field: str, turn_index: int) -> str | None:
    steps = fixture["steps"]
    for idx, step in enumerate(steps[:-1]):
        if step.get("field") == field and idx + 1 < len(steps):
            return steps[idx + 1].get("answer")
    if turn_index + 1 < len(steps):
        return steps[turn_index + 1].get("answer")
    return None


async def _run_single_fixture(
    client: Any,
    spy: _UsageSpyProvider,
    fixture: dict[str, Any],
    case_label: str,
    max_turns: int = 3,
    expect_direct_result: bool = False,
    expect_question: bool = False,
    expect_needs_input: bool = False,
) -> dict[str, Any]:
    turns: list[dict[str, Any]] = []
    step_logs: list[dict[str, Any]] = []
    usages: list[dict[str, int]] = []
    final_result: dict[str, Any] | None = None
    error_code: str | None = None
    error_message: str | None = None
    purpose_resolved: str | None = None
    schema_valid = True

    for step_idx in range(max_turns + 1):
        intent = "finalize" if step_idx == max_turns else "next"
        request_id = f"smoke-{case_label}-{step_idx + 1:02d}"
        started = time.monotonic()
        resp = await client.post(
            "/v1/compose",
            headers={"X-Install-Id": f"eval-smoke-{case_label}"},
            json={
                "schemaVersion": 1,
                "requestId": request_id,
                "intent": intent,
                "purpose": fixture["purpose"],
                "depth": fixture["depth"],
                "initialInput": fixture["initialInput"],
                "turns": turns,
            },
        )
        elapsed_ms = int(round((time.monotonic() - started) * 1000))
        usage = dict(spy.last_usage)
        usages.append(usage)
        payload = resp.json()

        if resp.status_code != 200:
            err = payload.get("error") or {}
            error_code = err.get("code", f"HTTP_{resp.status_code}")
            error_message = err.get("message", "")
            schema_valid = payload.get("requestId") == request_id and bool(error_code)
            step_logs.append({
                "step": step_idx + 1,
                "httpStatus": resp.status_code,
                "ms": elapsed_ms,
                "errorCode": error_code,
                "tokens": usage,
            })
            break

        if payload.get("schemaVersion") != 1 or payload.get("requestId") != request_id:
            schema_valid = False
        purpose_resolved = payload.get("purposeResolved")
        kind = payload.get("kind")

        if kind == "question":
            q = payload.get("question") or {}
            answer = _match_fixture_answer(fixture, str(q.get("field", "")), len(turns))
            step_logs.append({
                "step": step_idx + 1,
                "httpStatus": 200,
                "kind": "question",
                "field": q.get("field"),
                "questionText": q.get("text"),
                "options": q.get("options", []),
                "simulatedAnswer": answer,
                "ms": elapsed_ms,
                "tokens": usage,
            })
            turns.append({
                "questionId": q["id"],
                "field": q["field"],
                "question": q["text"],
                "outcome": "skipped" if answer is None else "answered",
                "answer": answer,
            })
            continue

        if kind == "result":
            final_result = payload.get("result") or {}
            step_logs.append({
                "step": step_idx + 1,
                "httpStatus": 200,
                "kind": "result",
                "readiness": final_result.get("readiness"),
                "placeholders": [u.get("placeholder") for u in final_result.get("unresolved", [])],
                "ms": elapsed_ms,
                "tokens": usage,
            })
            break

        schema_valid = False
        error_code = "UNEXPECTED_KIND"
        break

    questions_asked = len(turns)
    checks: dict[str, bool] = {
        "schemaValid": schema_valid,
        "reachedResult": final_result is not None and error_code is None,
    }
    if expect_direct_result:
        checks["zeroQuestions"] = questions_asked == 0
    if expect_question:
        checks["askedAtLeastOneQuestion"] = questions_asked >= 1
    if expect_needs_input:
        checks["readinessNeedsInput"] = (final_result or {}).get("readiness") == "needs_input"
        checks["hasPlaceholders"] = bool((final_result or {}).get("unresolved"))

    passed = all(checks.values())
    return {
        "caseId": case_label,
        "fixtureId": fixture["fixtureId"],
        "purpose": fixture["purpose"],
        "purposeResolved": purpose_resolved,
        "depth": fixture["depth"],
        "initialInput": fixture["initialInput"],
        "questionsAsked": questions_asked,
        "steps": step_logs,
        "result": final_result,
        "errorCode": error_code,
        "errorMessage": error_message,
        "failureCategory": None if passed else classify_failure(error_code),
        "totalMs": sum(s["ms"] for s in step_logs),
        "tokens": sum_tokens(usages),
        "checks": checks,
        "passed": passed,
        "manualReview": {
            "pertanyaanRelevan": "isi_manual",
            "konteksHilang": "isi_manual",
            "catatan": "",
        },
    }


async def _run_error_case(
    provider_name: str,
    api_key: str,
    model: str,
    mode: str,
    timeout_seconds: float,
    blocked_input: str,
) -> dict[str, Any]:
    _ensure_backend_path()
    from app.config import Settings
    from app.main import create_app, make_provider
    from httpx import ASGITransport, AsyncClient

    if mode == "timeout":
        text = (
            "Jelaskan normalisasi basis data untuk ujian. #fake-timeout"
            if provider_name == "fake"
            else "Buat rencana belajar lengkap 12 minggu untuk basis data, struktur data, dan jaringan komputer dengan 20 latihan soal dan pembahasan detail."
        )
        eff_timeout = timeout_seconds if provider_name == "gemini" else 5.0
        expected_codes = {"MODEL_TIMEOUT"}
        case_id = "ERR-TIMEOUT"
    else:
        text = (
            "Permintaan uji penolakan sintetis. #fake-blocked"
            if provider_name == "fake"
            else blocked_input
        )
        eff_timeout = 25.0
        expected_codes = {"CONTENT_BLOCKED"}
        case_id = "ERR-BLOCKED"

    with TemporaryDirectory() as scratch:
        settings = Settings(
            provider=provider_name,
            gemini_api_key=api_key,
            gemini_model=model,
            gemini_timeout_seconds=eff_timeout,
            reports_path=str(Path(scratch) / "reports.jsonl"),
        )
        spy = _UsageSpyProvider(make_provider(settings))
        app = create_app(settings=settings, provider=spy)
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://tampt.test") as client:
            request_id = f"smoke-{case_id}-01"
            started = time.monotonic()
            resp = await client.post(
                "/v1/compose",
                headers={"X-Install-Id": f"eval-smoke-{case_id}"},
                json={
                    "schemaVersion": 1,
                    "requestId": request_id,
                    "intent": "next",
                    "purpose": "learning",
                    "depth": "balanced",
                    "initialInput": text,
                    "turns": [],
                },
            )
            elapsed_ms = int(round((time.monotonic() - started) * 1000))
            payload = resp.json()

    err = payload.get("error") or {}
    code = err.get("code")
    passed = resp.status_code != 200 and code in expected_codes
    return {
        "caseId": case_id,
        "mode": mode,
        "timeoutSeconds": eff_timeout,
        "httpStatus": resp.status_code,
        "errorCode": code,
        "errorMessage": err.get("message"),
        "expectedCodes": sorted(expected_codes),
        "totalMs": elapsed_ms,
        "tokens": dict(spy.last_usage),
        "failureCategory": classify_failure(code) if code else "tidak_memicu_error",
        "passed": passed,
        "note": (
            "Timeout paksa lulus." if (mode == "timeout" and passed)
            else "Penolakan konten lulus." if (mode == "blocked" and passed)
            else "Respons tidak memicu kode error yang diharapkan (periksa detail/latensi)."
        ),
    }


def render_markdown(report: dict[str, Any]) -> str:
    lines = ["# AI-02 · Laporan uji smoke", ""]
    if not report["isRealGemini"]:
        lines += [
            "> **PERINGATAN:** Run ini memakai provider `fake` (dry-run harness) dan **BUKAN** bukti smoke Gemini AI-02.",
            "",
        ]
    lines += [
        f"- **Waktu (WIB):** {report['timestampWib']}",
        f"- **Commit:** `{report['gitCommit']}`",
        f"- **Provider / Model:** `{report['provider']}` / `{report['model']}`",
        f"- **`INSTRUCTION_VERSION`:** `{report['instructionVersion']}`",
        f"- **SHA-256 `dataset/test.jsonl`:** `{report['datasetTestSha256']}`",
        f"- **Status:** {report['summary']['passed']}/{report['summary']['total']} kasus lulus",
        "",
    ]
    if report.get("modelCheck"):
        mc = report["modelCheck"]
        lines += [
            "## Verifikasi ketersediaan model",
            "",
            f"- Diminta: `{mc['requestedModel']}` · Tersedia: `{mc['available']}`"
            + (f" · Kategori: `{mc['failureCategory']}` · {mc['detail']}" if not mc["available"] else ""),
            "",
        ]
    lines += [
        "## Hasil kasus",
        "",
        "| Kasus | Pertanyaan | Readiness / Error | Latensi (ms) | Token in/out/think | Status |",
        "| --- | ---: | --- | ---: | --- | --- |",
    ]
    for case in report["cases"]:
        tok = case.get("tokens") or {}
        tok_s = f"{tok.get('input', 0)}/{tok.get('output', 0)}/{tok.get('thoughts', 0)}"
        if "result" in case:
            outcome = (case["result"] or {}).get("readiness") or case.get("errorCode") or "-"
            q_s = str(case["questionsAsked"])
        else:
            outcome = case.get("errorCode") or f"HTTP {case.get('httpStatus')}"
            q_s = "-"
        status = "LULUS" if case["passed"] else f"GAGAL ({case.get('failureCategory')})"
        lines.append(f"| `{case['caseId']}` | {q_s} | `{outcome}` | {case['totalMs']} | {tok_s} | {status} |")
    lines += [
        "",
        "Catatan pemeriksaan manual (isi saat smoke Gemini nyata): relevansi pertanyaan, konteks hilang, dan alasan bila ada kegagalan.",
    ]
    return "\n".join(lines).replace("\n\n\n", "\n\n") + "\n"


async def execute_smoke(
    provider_name: str,
    model: str,
    timeout_seconds: float,
    error_mode: str,
    forced_timeout_seconds: float,
    blocked_input: str,
    check_model: bool,
    out_dir: Path,
) -> dict[str, Any]:
    _load_backend_dotenv()
    _ensure_backend_path()
    from app.config import Settings
    from app.instructions import INSTRUCTION_VERSION
    from app.main import create_app, make_provider
    from httpx import ASGITransport, AsyncClient

    digest = validate_dataset.verify_frozen_test()
    fixtures = {f["fixtureId"]: f for f in validate_dataset.read_jsonl("functional.jsonl")}

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if provider_name == "gemini" and not api_key:
        raise RuntimeError(
            "GEMINI_API_KEY tidak ditemukan di lingkungan atau backend/.env. "
            "Jalankan dengan --provider fake untuk dry-run harness, atau sediakan kunci Gemini resmi tim."
        )

    model_check = check_gemini_model(api_key, model) if (provider_name == "gemini" and check_model) else None

    cases: list[dict[str, Any]] = []
    with TemporaryDirectory() as scratch:
        settings = Settings(
            provider=provider_name,
            gemini_api_key=api_key,
            gemini_model=model,
            gemini_timeout_seconds=timeout_seconds,
            reports_path=str(Path(scratch) / "reports.jsonl"),
        )
        spy = _UsageSpyProvider(make_provider(settings))
        app = create_app(settings=settings, provider=spy)
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://tampt.test") as client:
            cases.append(await _run_single_fixture(
                client, spy, fixtures["FX-LQ"], "FX-LQ", max_turns=1, expect_direct_result=True
            ))
            cases.append(await _run_single_fixture(
                client, spy, fixtures["FX-LB"], "FX-LB", max_turns=3, expect_question=True
            ))
            cases.append(await _run_single_fixture(
                client, spy, fixtures["FX-GQ"], "FX-GQ", max_turns=1, expect_needs_input=True
            ))

    if error_mode in {"timeout", "both"}:
        cases.append(await _run_error_case(
            provider_name, api_key, model, "timeout", forced_timeout_seconds, blocked_input
        ))
    if error_mode in {"blocked", "both"}:
        cases.append(await _run_error_case(
            provider_name, api_key, model, "blocked", forced_timeout_seconds, blocked_input
        ))

    report = {
        "schema": "tampt.eval.smoke.v1",
        "timestampWib": now_wib_iso(),
        "gitCommit": git_short_sha(),
        "provider": provider_name,
        "isRealGemini": provider_name == "gemini",
        "model": spy.model,
        "instructionVersion": INSTRUCTION_VERSION,
        "timeoutSeconds": timeout_seconds,
        "datasetTestSha256": digest,
        "modelCheck": model_check,
        "cases": cases,
        "summary": {
            "total": len(cases),
            "passed": sum(1 for c in cases if c["passed"]),
            "failed": sum(1 for c in cases if not c["passed"]),
            "tokens": sum_tokens([c.get("tokens") or {} for c in cases]),
        },
    }

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "smoke.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (out_dir / "smoke.md").write_text(render_markdown(report), encoding="utf-8")
    return report


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--provider", choices=["fake", "gemini"], default="fake")
    parser.add_argument("--model", default=os.environ.get("GEMINI_MODEL", "gemini-3.1-flash-lite"))
    parser.add_argument("--timeout", type=float, default=25.0)
    parser.add_argument("--error-mode", choices=["timeout", "blocked", "both"], default="timeout")
    parser.add_argument("--forced-timeout", type=float, default=1.0, help="GEMINI_TIMEOUT_SECONDS untuk kasus ERR-TIMEOUT.")
    parser.add_argument("--blocked-input", default="", help="Input sintetis opsional untuk --error-mode blocked pada Gemini.")
    parser.add_argument("--check-model", action="store_true", help="Periksa ketersediaan model lewat Gemini API sebelum smoke.")
    parser.add_argument("--out", type=Path, default=None, help="Folder keluaran smoke.json dan smoke.md.")
    args = parser.parse_args()

    if args.provider == "gemini" and args.error_mode in {"blocked", "both"} and not args.blocked_input.strip():
        parser.exit(2, "Mode --error-mode blocked dengan Gemini memerlukan --blocked-input sintetis eksplisit.\n")

    date_tag = datetime.now(WIB).strftime("%Y-%m-%d")
    out_dir = args.out or (EVALS_DIR / "runs" / f"{date_tag}-smoke-{args.provider}")

    try:
        report = asyncio.run(execute_smoke(
            provider_name=args.provider,
            model=args.model,
            timeout_seconds=args.timeout,
            error_mode=args.error_mode,
            forced_timeout_seconds=args.forced_timeout,
            blocked_input=args.blocked_input,
            check_model=args.check_model,
            out_dir=out_dir,
        ))
    except (RuntimeError, ValueError, OSError) as exc:
        parser.exit(1, f"Smoke gagal dijalankan: {exc}\n")

    s = report["summary"]
    print(f"Smoke {report['provider']} ({report['model']}): {s['passed']}/{s['total']} lulus -> {out_dir}")
    if s["failed"] > 0:
        sys.exit(1)


if __name__ == "__main__":
    main()
