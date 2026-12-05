"""Adapter Gemini Developer API dengan keluaran terstruktur."""

from __future__ import annotations

import json
import logging

from google import genai
from google.genai import errors as genai_errors
from google.genai import types

from ..instructions import SYSTEM_INSTRUCTION
from ..schemas import ComposeRequest
from .base import Draft, ProviderBlocked, ProviderTimeout, ProviderUnavailable

log = logging.getLogger("tampt.gemini")

_QUESTION_SCHEMA = {
    "type": "object",
    "properties": {
        "field": {"type": "string"},
        "text": {"type": "string"},
        "options": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["field", "text", "options"],
}

_RESULT_SCHEMA = {
    "type": "object",
    "properties": {
        "prompt": {"type": "string"},
        "readiness": {"type": "string", "enum": ["ready", "needs_input"]},
        "unresolved": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "field": {"type": "string"},
                    "label": {"type": "string"},
                    "placeholder": {"type": "string"},
                },
                "required": ["field", "label", "placeholder"],
            },
        },
        "refinements": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["prompt", "readiness", "unresolved", "refinements"],
}

_PURPOSES = ["learning", "writing", "coding", "general"]
_BLOCKED_FINISH_REASONS = {
    "SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII", "RECITATION",
    "IMAGE_SAFETY", "IMAGE_PROHIBITED_CONTENT", "IMAGE_RECITATION", "MODEL_ARMOR", "ESCALATION",
}


def response_schema(allow_question: bool) -> dict:
    if not allow_question:
        return {
            "type": "object",
            "properties": {
                "purposeResolved": {"type": "string", "enum": _PURPOSES},
                "kind": {"type": "string", "enum": ["result"]},
                "result": _RESULT_SCHEMA,
            },
            "required": ["purposeResolved", "kind", "result"],
        }
    return {
        "type": "object",
        "properties": {
            "purposeResolved": {"type": "string", "enum": _PURPOSES},
            "kind": {"type": "string", "enum": ["question", "result"]},
            "question": _QUESTION_SCHEMA,
            "result": _RESULT_SCHEMA,
        },
        "required": ["purposeResolved", "kind"],
    }


def user_payload(req: ComposeRequest, allow_question: bool) -> str:
    data = {
        "tujuan_dipilih": req.purpose.value,
        "kedalaman": req.depth.value,
        "boleh_bertanya": allow_question,
        "sisa_pertanyaan": max(req.limit - len(req.turns), 0) if allow_question else 0,
        "input_awal": req.initialInput,
        "turns": [t.model_dump(include={"field", "question", "outcome", "answer"}) for t in req.turns],
    }
    return "<data_pengguna>\n" + json.dumps(data, ensure_ascii=False) + "\n</data_pengguna>"


class GeminiProvider:
    name = "gemini"

    def __init__(self, api_key: str, model: str, timeout_seconds: float = 25.0, max_output_tokens: int = 2048):
        self.model = model
        self._max_tokens = max_output_tokens
        self._client = genai.Client(
            api_key=api_key,
            http_options=types.HttpOptions(timeout=int(timeout_seconds * 1000)),
        )

    def compose(self, req: ComposeRequest, allow_question: bool) -> Draft:
        config = types.GenerateContentConfig(
            system_instruction=SYSTEM_INSTRUCTION,
            response_mime_type="application/json",
            response_json_schema=response_schema(allow_question),
            max_output_tokens=self._max_tokens,
            temperature=0.3,
        )
        try:
            resp = self._client.models.generate_content(
                model=self.model, contents=user_payload(req, allow_question), config=config
            )
        except genai_errors.APIError as exc:
            log.warning("gemini api error code=%s", getattr(exc, "code", "?"))
            if getattr(exc, "code", None) in (408, 504):
                raise ProviderTimeout() from None
            raise ProviderUnavailable() from None
        except Exception as exc:  # jaringan, timeout httpx, dsb.
            if "timeout" in type(exc).__name__.lower() or "timed out" in str(exc).lower():
                raise ProviderTimeout() from None
            log.warning("gemini transport error type=%s", type(exc).__name__)
            raise ProviderUnavailable() from None

        feedback = getattr(resp, "prompt_feedback", None)
        if feedback is not None and getattr(feedback, "block_reason", None):
            raise ProviderBlocked()
        candidate = (resp.candidates or [None])[0]
        finish = str(getattr(candidate, "finish_reason", "") or "").rsplit(".", 1)[-1]
        if finish in _BLOCKED_FINISH_REASONS:
            raise ProviderBlocked()

        usage = {}
        meta = getattr(resp, "usage_metadata", None)
        if meta is not None:
            usage = {
                "input": getattr(meta, "prompt_token_count", 0) or 0,
                "output": getattr(meta, "candidates_token_count", 0) or 0,
                "thoughts": getattr(meta, "thoughts_token_count", 0) or 0,
            }

        if finish in {"MAX_TOKENS", "CONTINUATION"}:
            return Draft(kind="result", usage=usage)  # terpotong -> ditolak validator
        try:
            data = json.loads(resp.text or "")
        except (json.JSONDecodeError, TypeError):
            return Draft(kind="result", usage=usage)
        if not isinstance(data, dict):
            return Draft(kind="result", usage=usage)
        kind, purpose = data.get("kind"), data.get("purposeResolved")
        question, result = data.get("question"), data.get("result")
        if kind == "question" and isinstance(question, dict) and result is None:
            return Draft(kind="question", purpose=purpose, question=question, usage=usage)
        if kind == "result" and isinstance(result, dict) and question is None:
            return Draft(kind="result", purpose=purpose, result=result, usage=usage)
        return Draft(kind="result", usage=usage)
