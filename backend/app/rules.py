"""Aturan sesi dan validasi keluaran yang bersifat deterministik.

Model hanya mengusulkan; modul ini memutuskan apa yang boleh dikembalikan ke aplikasi.
"""

from __future__ import annotations

from pydantic import ValidationError

from .errors import model_invalid_output
from .providers.base import Draft
from .schemas import (
    PLACEHOLDER_RE,
    ComposeRequest,
    ComposeResponse,
    Purpose,
    Question,
    Readiness,
    ResolvedPurpose,
    Result,
)

_EXPLICIT = {
    Purpose.learning: ResolvedPurpose.learning,
    Purpose.writing: ResolvedPurpose.writing,
    Purpose.coding: ResolvedPurpose.coding,
}


def resolve_purpose(req: ComposeRequest, proposed: str | None) -> ResolvedPurpose:
    """Tujuan eksplisit selalu dihormati. Untuk auto, pakai usulan model atau general."""
    if req.purpose in _EXPLICIT:
        return _EXPLICIT[req.purpose]
    try:
        return ResolvedPurpose(proposed) if proposed else ResolvedPurpose.general
    except ValueError:
        return ResolvedPurpose.general


def next_question_id(req: ComposeRequest) -> str:
    used = {t.questionId for t in req.turns}
    n = len(req.turns) + 1
    while f"q{n}" in used:
        n += 1
    return f"q{n}"


def validate_result(result: Result) -> Result:
    """Cek konsistensi isian sesuai Spesifikasi Kualitas Prompt bagian 4."""
    placeholders = [u.placeholder for u in result.unresolved]
    fields = [u.field for u in result.unresolved]
    if len(set(placeholders)) != len(placeholders) or len(set(fields)) != len(fields):
        raise model_invalid_output()
    if result.readiness is Readiness.ready and result.unresolved:
        raise model_invalid_output()
    if result.readiness is Readiness.needs_input and not result.unresolved:
        raise model_invalid_output()
    for ph in placeholders:
        if ph not in result.prompt:
            raise model_invalid_output()
    stripped = result.prompt.strip()
    if not stripped or (stripped.startswith("```") and stripped.endswith("```")):
        raise model_invalid_output()
    return result


def _normalize_field(value: object) -> object:
    """Normalisasi spasi & huruf kapital pada field usulan model agar selaras FieldName."""
    return value.strip().lower() if isinstance(value, str) else value


def _normalize_result_draft(raw: dict) -> dict:
    unresolved = raw.get("unresolved")
    if not isinstance(unresolved, list):
        return raw
    normalized = [
        {**item, "field": _normalize_field(item.get("field"))} if isinstance(item, dict) else item
        for item in unresolved
    ]
    return {**raw, "unresolved": normalized}


def build_response(req: ComposeRequest, draft: Draft) -> ComposeResponse:
    purpose = resolve_purpose(req, draft.purpose)
    try:
        if draft.kind == "question":
            if req.must_finalize or draft.question is None:
                raise model_invalid_output()
            asked = {t.field.lower() for t in req.turns}
            field = _normalize_field(draft.question.get("field"))
            if field in asked:
                # Pertanyaan berulang pada field yang sama tidak diterbitkan.
                raise model_invalid_output()
            options = [o.strip() for o in draft.question.get("options") or [] if o and o.strip()]
            question = Question(
                id=next_question_id(req),
                field=field,
                text=draft.question["text"].strip(),
                options=list(dict.fromkeys(options))[:4],
            )
            return ComposeResponse(
                requestId=req.requestId, purposeResolved=purpose, kind="question", question=question
            )
        if draft.kind == "result" and draft.result is not None:
            result = validate_result(Result.model_validate(_normalize_result_draft(draft.result)))
            return ComposeResponse(
                requestId=req.requestId, purposeResolved=purpose, kind="result", result=result
            )
    except (ValidationError, KeyError, TypeError, AttributeError):
        raise model_invalid_output() from None
    raise model_invalid_output()


def placeholders_in(text: str) -> list[str]:
    return [f"[[{m}]]" for m in PLACEHOLDER_RE.findall(text)]
