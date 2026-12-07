"""Harness benchmark AI-03 untuk membandingkan varian A, B, C (dan opsional D).

Menjaga dataset/test.jsonl beku (berhenti bila SHA-256 berbeda dari evals/README.md),
menjawab klarifikasi varian C hanya dari faktaBolehDiberikan (atau Lewati), serta
menyimpan keluaran mentah, latensi, dan token ke manifest.json + results.jsonl.

Contoh dry-run lokal (bukan bukti Gemini G5):
  python evals/run_benchmark.py --split dev --provider fake --out ../Tampt_Rencana_Lanjutan/bukti/AI-03/dry-run-dev

Contoh benchmark penuh Gemini:
  python evals/run_benchmark.py --split test --variants A,B,C --provider gemini
"""

from __future__ import annotations

import argparse
import asyncio
from datetime import datetime, timedelta, timezone
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from tempfile import TemporaryDirectory
import time
from typing import Any, Callable

EVALS_DIR = Path(__file__).resolve().parent
REPO_ROOT = EVALS_DIR.parent
BACKEND_DIR = REPO_ROOT / "backend"
MAX_ANSWER_CODEPOINTS = 600
WIB = timezone(timedelta(hours=7))

if str(EVALS_DIR) not in sys.path:
    sys.path.insert(0, str(EVALS_DIR))
import validate_dataset  # noqa: E402

# Pemetaan eksplisit & seragam dari field/kata tanya ke kunci faktaBolehDiberikan (19 kunci dataset AI-01).
_FIELD_CANDIDATES: dict[str, tuple[str, ...]] = {
    "output_format": ("format", "bentuk", "prioritas_format", "panjang", "prioritas_kunci"),
    "format": ("format", "bentuk", "prioritas_format", "panjang"),
    "level": ("level",),
    "scope": ("cakupan", "fokus", "detail", "prioritas", "konteks_contoh", "masukan"),
    "topic": ("cakupan", "fokus", "detail"),
    "source_text": ("bahan", "teks_sumber", "transkrip", "grafik", "daftar_istilah", "masukan"),
    "material": ("bahan", "teks_sumber", "transkrip", "grafik", "daftar_istilah"),
    "quantity": ("panjang", "format", "prioritas", "detail"),
    "length": ("panjang", "prioritas", "format"),
    "language": ("bahasa",),
    "constraints": ("batasan", "bahasa", "panjang", "prioritas", "prioritas_kunci", "prioritas_format"),
    "goal": ("cakupan", "fokus", "format", "bentuk", "prioritas"),
    "audience": ("level",),
}

_TEXT_PATTERNS: tuple[tuple[str, tuple[str, ...]], ...] = (
    (r"\b(level|tingkat|pemula|sejauh mana|memahami|dasar|semester)\b", ("level",)),
    (r"\b(bentuk|format|latihan|soal|ringkas|tabel|poin|kunci|pembahasan|quiz|kuis)\b", ("format", "bentuk", "prioritas_format", "prioritas_kunci")),
    (r"\b(cakupan|bagian mana|topik|fokus|submateri|materi mana|kuasai|detail)\b", ("cakupan", "fokus", "detail", "prioritas")),
    (r"\b(bahan|catatan|teks sumber|transkrip|slide|pdf|grafik|gambar|daftar istilah|tersedia|tempel)\b", ("bahan", "teks_sumber", "transkrip", "grafik", "daftar_istilah", "masukan")),
    (r"\b(bahasa|inggris|indonesia|istilah)\b", ("bahasa", "daftar_istilah")),
    (r"\b(panjang|kata|halaman|singkat|mendalam|jumlah|berapa banyak|prioritas)\b", ("panjang", "prioritas", "batasan", "format")),
    (r"\b(contoh|studi kasus|konteks|ilustrasi)\b", ("konteks_contoh", "masukan", "detail")),
    (r"\b(batas|batasan|aturan|larangan|wajib)\b", ("batasan", "prioritas", "bahasa", "panjang")),
)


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


def clip_codepoints(text: str, limit: int = MAX_ANSWER_CODEPOINTS) -> str:
    cleaned = text.strip()
    return cleaned if len(cleaned) <= limit else cleaned[:limit].rstrip()


def select_simulated_fact(
    facts: dict[str, str],
    used_keys: set[str],
    field: str,
    question_text: str,
) -> tuple[str | None, str | None]:
    """Pilih satu fakta relevan dari faktaBolehDiberikan, atau (None, None) untuk Lewati."""
    if not facts:
        return None, None
    norm_field = field.strip().lower()
    if norm_field in facts and norm_field not in used_keys:
        return norm_field, clip_codepoints(facts[norm_field])

    for candidate in _FIELD_CANDIDATES.get(norm_field, ()):
        if candidate in facts and candidate not in used_keys:
            return candidate, clip_codepoints(facts[candidate])

    q_lower = question_text.lower()
    for pattern, candidates in _TEXT_PATTERNS:
        if re.search(pattern, q_lower):
            for candidate in candidates:
                if candidate in facts and candidate not in used_keys:
                    return candidate, clip_codepoints(facts[candidate])

    # Pencocokan langsung nama kunci pada teks pertanyaan (mis. "transkrip", "grafik").
    for key, value in facts.items():
        if key in used_keys:
            continue
        token = key.replace("_", " ").lower()
        if token in q_lower:
            return key, clip_codepoints(value)

    return None, None


def interactive_answer_fn(
    case: dict[str, Any],
    used_keys: set[str],
    field: str,
    question_text: str,
    options: list[str],
) -> tuple[str | None, str | None]:
    print(f"\n[{case['caseId']}] Pertanyaan (field={field}): {question_text}")
    if options:
        print("  Opsi:", " | ".join(options))
    print("  faktaBolehDiberikan:", json.dumps(case["faktaBolehDiberikan"], ensure_ascii=False))
    if used_keys:
        print("  Sudah dipakai:", sorted(used_keys))
    raw = input("  Jawaban (kosong/Enter = Lewati): ").strip()
    if not raw:
        return None, None
    return "manual", clip_codepoints(raw)


class _UsageSpyProvider:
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


def _zero_tokens() -> dict[str, int]:
    return {"input": 0, "output": 0, "thoughts": 0}


def _add_tokens(acc: dict[str, int], extra: dict[str, int]) -> None:
    for key in ("input", "output", "thoughts"):
        acc[key] += int(extra.get(key, 0) or 0)


class TargetRunner:
    """Menjalankan prompt hasil pada model AI tujuan dengan parameter seragam antarvarian."""

    def __init__(
        self,
        provider_name: str,
        model: str,
        temperature: float,
        max_output_tokens: int,
        api_key: str = "",
        timeout_seconds: float = 45.0,
    ) -> None:
        self.provider_name = provider_name
        self.model = "fake-target-v1" if provider_name == "fake" else model
        self.temperature = temperature
        self.max_output_tokens = max_output_tokens
        self._client = None
        if provider_name == "gemini":
            from google import genai
            from google.genai import types

            self._types = types
            self._client = genai.Client(
                api_key=api_key,
                http_options=types.HttpOptions(timeout=int(timeout_seconds * 1000)),
            )

    def answer(self, prompt: str) -> tuple[str, int, dict[str, int], str | None]:
        started = time.monotonic()
        if self.provider_name == "fake":
            preview = " ".join(prompt.split())
            if len(preview) > 220:
                preview = preview[:220] + "…"
            in_tok = max(1, len(prompt.split()))
            text = f"[DRY-RUN FAKE TARGET] Jawaban tiruan untuk prompt ({len(prompt)} kar.): {preview}"
            out_tok = max(1, len(text.split()))
            elapsed_ms = int(round((time.monotonic() - started) * 1000))
            return text, elapsed_ms, {"input": in_tok, "output": out_tok, "thoughts": 0}, None

        try:
            config = self._types.GenerateContentConfig(
                temperature=self.temperature,
                max_output_tokens=self.max_output_tokens,
            )
            resp = self._client.models.generate_content(
                model=self.model,
                contents=prompt,
                config=config,
            )
            elapsed_ms = int(round((time.monotonic() - started) * 1000))
            meta = getattr(resp, "usage_metadata", None)
            usage = {
                "input": int(getattr(meta, "prompt_token_count", 0) or 0) if meta else 0,
                "output": int(getattr(meta, "candidates_token_count", 0) or 0) if meta else 0,
                "thoughts": int(getattr(meta, "thoughts_token_count", 0) or 0) if meta else 0,
            }
            return (resp.text or "").strip(), elapsed_ms, usage, None
        except Exception as exc:
            elapsed_ms = int(round((time.monotonic() - started) * 1000))
            return "", elapsed_ms, _zero_tokens(), f"{type(exc).__name__}: {str(exc)[:200]}"


async def _run_compose_finalize(
    client: Any,
    spy: _UsageSpyProvider,
    request_id: str,
    install_id: str,
    initial_input: str,
    purpose: str = "auto",
    depth: str = "balanced",
) -> tuple[dict[str, Any] | None, int, dict[str, int], str | None]:
    started = time.monotonic()
    resp = await client.post(
        "/v1/compose",
        headers={"X-Install-Id": install_id},
        json={
            "schemaVersion": 1,
            "requestId": request_id,
            "intent": "finalize",
            "purpose": purpose,
            "depth": depth,
            "initialInput": initial_input,
            "turns": [],
        },
    )
    elapsed_ms = int(round((time.monotonic() - started) * 1000))
    usage = dict(spy.last_usage)
    data = resp.json()
    if resp.status_code != 200 or data.get("kind") != "result":
        err = (data.get("error") or {}).get("code", f"HTTP_{resp.status_code}")
        return None, elapsed_ms, usage, err
    return data["result"], elapsed_ms, usage, None


async def _run_variant_c(
    client: Any,
    spy: _UsageSpyProvider,
    case: dict[str, Any],
    answer_mode: str,
    custom_answer_fn: Callable[..., tuple[str | None, str | None]] | None = None,
) -> dict[str, Any]:
    turns: list[dict[str, Any]] = []
    turn_logs: list[dict[str, Any]] = []
    used_keys: set[str] = set()
    action_ms: list[int] = []
    compose_tokens = _zero_tokens()
    result: dict[str, Any] | None = None
    error: str | None = None
    purpose_resolved: str | None = None
    max_questions = 3  # Mode Seimbang (WF-T02)

    for step_idx in range(max_questions + 1):
        intent = "finalize" if step_idx == max_questions else "next"
        request_id = f"bench-{case['caseId']}-C-{step_idx + 1:02d}"
        started = time.monotonic()
        resp = await client.post(
            "/v1/compose",
            headers={"X-Install-Id": f"eval-bench-{case['caseId']}"},
            json={
                "schemaVersion": 1,
                "requestId": request_id,
                "intent": intent,
                "purpose": "auto",
                "depth": "balanced",
                "initialInput": case["teksPengguna"],
                "turns": turns,
            },
        )
        elapsed_ms = int(round((time.monotonic() - started) * 1000))
        action_ms.append(elapsed_ms)
        _add_tokens(compose_tokens, spy.last_usage)
        data = resp.json()

        if resp.status_code != 200:
            error = (data.get("error") or {}).get("code", f"HTTP_{resp.status_code}")
            break
        purpose_resolved = data.get("purposeResolved")
        kind = data.get("kind")
        if kind == "question":
            q = data["question"]
            if custom_answer_fn is not None:
                matched_key, ans = custom_answer_fn(case, used_keys, q["field"], q["text"], q.get("options", []))
            elif answer_mode == "interactive":
                matched_key, ans = interactive_answer_fn(case, used_keys, q["field"], q["text"], q.get("options", []))
            else:
                matched_key, ans = select_simulated_fact(case["faktaBolehDiberikan"], used_keys, q["field"], q["text"])
            if matched_key and matched_key in case["faktaBolehDiberikan"]:
                used_keys.add(matched_key)
            outcome = "skipped" if ans is None else "answered"
            turns.append({
                "questionId": q["id"],
                "field": q["field"],
                "question": q["text"],
                "outcome": outcome,
                "answer": ans,
            })
            turn_logs.append({
                "step": step_idx + 1,
                "field": q["field"],
                "question": q["text"],
                "options": q.get("options", []),
                "outcome": outcome,
                "answer": ans,
                "matchedFactKey": matched_key,
                "ms": elapsed_ms,
            })
            continue
        if kind == "result":
            result = data["result"]
            break
        error = "UNEXPECTED_KIND"
        break

    answered_count = sum(1 for t in turn_logs if t["outcome"] == "answered")
    skipped_count = sum(1 for t in turn_logs if t["outcome"] == "skipped")
    collected_facts = [
        {"key": t["matchedFactKey"], "field": t["field"], "answer": t["answer"]}
        for t in turn_logs
        if t["outcome"] == "answered" and t["answer"]
    ]
    return {
        "purposeResolved": purpose_resolved,
        "result": result,
        "turns": turn_logs,
        "collectedFacts": collected_facts,
        "questionsAsked": len(turn_logs),
        "questionsAnswered": answered_count,
        "questionsSkipped": skipped_count,
        "composeCalls": len(action_ms),
        "composeActionMs": action_ms,
        "composeMs": sum(action_ms),
        "composeTokens": compose_tokens,
        "error": error,
    }


async def execute_benchmark(
    split: str,
    variants: list[str],
    provider_name: str,
    compose_model: str,
    target_model: str,
    temperature: float,
    max_output_tokens: int,
    timeout_seconds: float,
    answer_mode: str,
    limit: int | None,
    out_dir: Path,
) -> dict[str, Any]:
    _load_backend_dotenv()
    _ensure_backend_path()
    from app.config import Settings
    from app.instructions import INSTRUCTION_VERSION
    from app.main import create_app, make_provider
    from httpx import ASGITransport, AsyncClient

    # Wajib memeriksa integritas dataset beku sebelum run apa pun.
    test_sha = validate_dataset.verify_frozen_test()
    source_name = "test.jsonl" if split == "test" else "dev.jsonl"
    cases = validate_dataset.read_jsonl(source_name)
    if limit is not None:
        cases = cases[:limit]

    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if provider_name == "gemini" and not api_key:
        raise RuntimeError(
            "GEMINI_API_KEY tidak ditemukan di lingkungan atau backend/.env. "
            "Pakai --provider fake untuk dry-run harness, atau sediakan kunci Gemini resmi tim."
        )

    target = TargetRunner(
        provider_name=provider_name,
        model=target_model,
        temperature=temperature,
        max_output_tokens=max_output_tokens,
        api_key=api_key,
        timeout_seconds=max(timeout_seconds, 45.0),
    )

    records: list[dict[str, Any]] = []
    with TemporaryDirectory() as scratch:
        settings = Settings(
            provider=provider_name,
            gemini_api_key=api_key,
            gemini_model=compose_model,
            gemini_timeout_seconds=timeout_seconds,
            daily_limit_global=10_000,
            daily_limit_install=1_000,
            reports_path=str(Path(scratch) / "reports.jsonl"),
        )
        spy = _UsageSpyProvider(make_provider(settings))
        app = create_app(settings=settings, provider=spy)
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://tampt.test") as client:
            for case in cases:
                cid = case["caseId"]
                variant_outputs: dict[str, Any] = {}
                c_data: dict[str, Any] | None = None

                if "A" in variants:
                    prompt_a = case["teksPengguna"]
                    ans_a, t_ms, t_tok, t_err = await asyncio.to_thread(target.answer, prompt_a)
                    variant_outputs["A"] = {
                        "variant": "A",
                        "prompt": prompt_a,
                        "readiness": None,
                        "placeholders": [],
                        "turns": [],
                        "questionsAsked": 0,
                        "questionsAnswered": 0,
                        "questionsSkipped": 0,
                        "composeCalls": 0,
                        "composeActionMs": [],
                        "composeMs": 0,
                        "targetMs": t_ms,
                        "totalMs": t_ms,
                        "composeTokens": _zero_tokens(),
                        "targetTokens": t_tok,
                        "targetAnswer": ans_a,
                        "error": t_err,
                    }

                if "B" in variants:
                    res_b, c_ms, c_tok, c_err = await _run_compose_finalize(
                        client, spy, f"bench-{cid}-B-01", f"eval-bench-{cid}-B", case["teksPengguna"]
                    )
                    prompt_b = (res_b or {}).get("prompt", "")
                    if prompt_b and c_err is None:
                        ans_b, t_ms, t_tok, t_err = await asyncio.to_thread(target.answer, prompt_b)
                    else:
                        ans_b, t_ms, t_tok, t_err = "", 0, _zero_tokens(), c_err
                    variant_outputs["B"] = {
                        "variant": "B",
                        "prompt": prompt_b,
                        "readiness": (res_b or {}).get("readiness"),
                        "placeholders": [u.get("placeholder") for u in (res_b or {}).get("unresolved", [])],
                        "turns": [],
                        "questionsAsked": 0,
                        "questionsAnswered": 0,
                        "questionsSkipped": 0,
                        "composeCalls": 1,
                        "composeActionMs": [c_ms],
                        "composeMs": c_ms,
                        "targetMs": t_ms,
                        "totalMs": c_ms + t_ms,
                        "composeTokens": c_tok,
                        "targetTokens": t_tok,
                        "targetAnswer": ans_b,
                        "error": c_err or t_err,
                    }

                if "C" in variants or "D" in variants:
                    c_data = await _run_variant_c(client, spy, case, answer_mode)

                if "C" in variants and c_data is not None:
                    res_c = c_data["result"]
                    prompt_c = (res_c or {}).get("prompt", "")
                    if prompt_c and c_data["error"] is None:
                        ans_c, t_ms, t_tok, t_err = await asyncio.to_thread(target.answer, prompt_c)
                    else:
                        ans_c, t_ms, t_tok, t_err = "", 0, _zero_tokens(), c_data["error"]
                    variant_outputs["C"] = {
                        "variant": "C",
                        "purposeResolved": c_data["purposeResolved"],
                        "prompt": prompt_c,
                        "readiness": (res_c or {}).get("readiness"),
                        "placeholders": [u.get("placeholder") for u in (res_c or {}).get("unresolved", [])],
                        "turns": c_data["turns"],
                        "questionsAsked": c_data["questionsAsked"],
                        "questionsAnswered": c_data["questionsAnswered"],
                        "questionsSkipped": c_data["questionsSkipped"],
                        "composeCalls": c_data["composeCalls"],
                        "composeActionMs": c_data["composeActionMs"],
                        "composeMs": c_data["composeMs"],
                        "targetMs": t_ms,
                        "totalMs": c_data["composeMs"] + t_ms,
                        "composeTokens": c_data["composeTokens"],
                        "targetTokens": t_tok,
                        "targetAnswer": ans_c,
                        "error": c_data["error"] or t_err,
                    }

                if "D" in variants and c_data is not None:
                    facts_lines = [f"- {item['answer']}" for item in c_data["collectedFacts"]]
                    d_input = case["teksPengguna"]
                    if facts_lines:
                        d_input = f"{d_input}\n\nKonteks tambahan:\n" + "\n".join(facts_lines)
                    d_input = clip_codepoints(d_input, 3000)
                    res_d, c_ms, c_tok, c_err = await _run_compose_finalize(
                        client, spy, f"bench-{cid}-D-01", f"eval-bench-{cid}-D", d_input
                    )
                    prompt_d = (res_d or {}).get("prompt", "")
                    if prompt_d and c_err is None:
                        ans_d, t_ms, t_tok, t_err = await asyncio.to_thread(target.answer, prompt_d)
                    else:
                        ans_d, t_ms, t_tok, t_err = "", 0, _zero_tokens(), c_err
                    variant_outputs["D"] = {
                        "variant": "D",
                        "inputWithContext": d_input,
                        "prompt": prompt_d,
                        "readiness": (res_d or {}).get("readiness"),
                        "placeholders": [u.get("placeholder") for u in (res_d or {}).get("unresolved", [])],
                        "turns": [],
                        "questionsAsked": 0,
                        "questionsAnswered": 0,
                        "questionsSkipped": 0,
                        "composeCalls": 1,
                        "composeActionMs": [c_ms],
                        "composeMs": c_ms,
                        "targetMs": t_ms,
                        "totalMs": c_ms + t_ms,
                        "composeTokens": c_tok,
                        "targetTokens": t_tok,
                        "targetAnswer": ans_d,
                        "error": c_err or t_err,
                    }

                records.append({
                    "caseId": cid,
                    "kategori": case["kategori"],
                    "perluBertanya": case["perluBertanya"],
                    "teksPengguna": case["teksPengguna"],
                    "variants": variant_outputs,
                })

    manifest = {
        "schema": "tampt.eval.benchmark.v1",
        "timestampWib": now_wib_iso(),
        "gitCommit": git_short_sha(),
        "split": split,
        "datasetFile": f"dataset/{source_name}",
        "datasetVersion": "AI-01.1",
        "datasetTestSha256": test_sha,
        "caseCount": len(records),
        "variants": variants,
        "provider": provider_name,
        "isRealGemini": provider_name == "gemini",
        "composeModel": spy.model,
        "targetModel": target.model,
        "instructionVersion": INSTRUCTION_VERSION,
        "targetTemperature": temperature,
        "targetMaxOutputTokens": max_output_tokens,
        "composeTimeoutSeconds": timeout_seconds,
        "answerMode": answer_mode,
    }

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    with (out_dir / "results.jsonl").open("w", encoding="utf-8", newline="\n") as handle:
        for row in records:
            handle.write(json.dumps(row, ensure_ascii=False) + "\n")
    return manifest


def parse_variants(raw: str) -> list[str]:
    allowed = ("A", "B", "C", "D")
    parts = [p.strip().upper() for p in raw.split(",") if p.strip()]
    if not parts or any(p not in allowed for p in parts) or len(parts) != len(set(parts)):
        raise argparse.ArgumentTypeError("Varian harus kombinasi unik dari A, B, C, D (mis. A,B,C).")
    return parts


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--split", choices=["dev", "test"], default="dev", help="Default dev agar test.jsonl tidak terpakai tanpa sengaja.")
    parser.add_argument("--variants", type=parse_variants, default=["A", "B", "C"])
    parser.add_argument("--provider", choices=["fake", "gemini"], default="fake")
    parser.add_argument("--compose-model", default=os.environ.get("GEMINI_MODEL", "gemini-3.1-flash-lite"))
    parser.add_argument("--target-model", default=os.environ.get("TAMPT_TARGET_MODEL", os.environ.get("GEMINI_MODEL", "gemini-3.1-flash-lite")))
    parser.add_argument("--temperature", type=float, default=0.2, help="Suhu identik untuk semua varian pada model tujuan.")
    parser.add_argument("--max-output-tokens", type=int, default=1024, help="Batas token identik pada model tujuan.")
    parser.add_argument("--timeout", type=float, default=25.0)
    parser.add_argument("--answer-mode", choices=["auto", "interactive"], default="auto")
    parser.add_argument("--limit", type=int, default=None, help="Batasi jumlah kasus awal (untuk uji coba cepat).")
    parser.add_argument("--out", type=Path, default=None)
    args = parser.parse_args()

    date_tag = datetime.now(WIB).strftime("%Y-%m-%d")
    out_dir = args.out or (EVALS_DIR / "runs" / f"{date_tag}-{args.split}-{args.provider}")

    try:
        manifest = asyncio.run(execute_benchmark(
            split=args.split,
            variants=args.variants,
            provider_name=args.provider,
            compose_model=args.compose_model,
            target_model=args.target_model,
            temperature=args.temperature,
            max_output_tokens=args.max_output_tokens,
            timeout_seconds=args.timeout,
            answer_mode=args.answer_mode,
            limit=args.limit,
            out_dir=out_dir,
        ))
    except (RuntimeError, ValueError, OSError) as exc:
        parser.exit(1, f"Benchmark gagal: {exc}\n")

    print(
        f"Selesai: {manifest['caseCount']} kasus ({manifest['split']}), "
        f"varian {','.join(manifest['variants'])}, provider={manifest['provider']} -> {out_dir}"
    )


if __name__ == "__main__":
    main()
