"""Kontrak API v1 Tampt (lihat Project Brief bagian 6)."""

from __future__ import annotations

import re
from enum import Enum
from typing import Annotated, Literal
from uuid import UUID

from pydantic import BaseModel, ConfigDict, Field, StringConstraints, field_validator, model_validator

SCHEMA_VERSION = 1
MAX_INPUT_CHARS = 3000
MAX_ANSWER_CHARS = 600
MAX_TURNS = 5
MAX_REQUEST_BYTES = 32 * 1024
MAX_PROMPT_CHARS = 12000
MAX_REFINEMENTS = 3

PLACEHOLDER_RE = re.compile(r"\[\[([A-Z0-9_]+)\]\]")


class Intent(str, Enum):
    next = "next"
    finalize = "finalize"


class Purpose(str, Enum):
    auto = "auto"
    learning = "learning"
    writing = "writing"
    coding = "coding"


class ResolvedPurpose(str, Enum):
    learning = "learning"
    writing = "writing"
    coding = "coding"
    general = "general"


class Depth(str, Enum):
    quick = "quick"
    balanced = "balanced"
    deep = "deep"


DEPTH_LIMIT: dict[Depth, int] = {Depth.quick: 1, Depth.balanced: 3, Depth.deep: 5}


class Outcome(str, Enum):
    answered = "answered"
    skipped = "skipped"


ShortId = Annotated[str, StringConstraints(min_length=1, max_length=64, pattern=r"^[A-Za-z0-9_\-]+$")]
FieldName = Annotated[str, StringConstraints(min_length=1, max_length=64, pattern=r"^[a-z0-9_]+$")]


class _Strict(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Turn(_Strict):
    questionId: ShortId
    field: FieldName
    question: Annotated[str, StringConstraints(min_length=1, max_length=500)]
    outcome: Outcome
    answer: str | None = Field(default=None, max_length=MAX_ANSWER_CHARS)

    @model_validator(mode="after")
    def _answer_matches_outcome(self) -> "Turn":
        if self.outcome is Outcome.answered:
            if self.answer is None or not self.answer.strip():
                raise ValueError("turn 'answered' wajib memiliki jawaban terisi")
        elif self.answer is not None:
            raise ValueError("turn 'skipped' wajib memiliki answer null")
        return self


class ComposeRequest(_Strict):
    schemaVersion: Literal[1]
    requestId: Annotated[str, StringConstraints(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9\-]+$")]
    intent: Intent
    purpose: Purpose
    depth: Depth
    initialInput: str = Field(max_length=MAX_INPUT_CHARS)
    turns: list[Turn] = Field(default_factory=list, max_length=MAX_TURNS)

    @field_validator("initialInput")
    @classmethod
    def _not_blank(cls, v: str) -> str:
        if not v.strip():
            raise ValueError("initialInput tidak boleh kosong")
        return v

    @model_validator(mode="after")
    def _unique_question_ids(self) -> "ComposeRequest":
        ids = [t.questionId for t in self.turns]
        if len(ids) != len(set(ids)):
            raise ValueError("questionId harus unik di dalam turns")
        return self

    @property
    def limit(self) -> int:
        return DEPTH_LIMIT[self.depth]

    @property
    def must_finalize(self) -> bool:
        return self.intent is Intent.finalize or len(self.turns) >= self.limit


class Question(_Strict):
    id: ShortId
    field: FieldName
    text: Annotated[str, StringConstraints(min_length=1, max_length=300)]
    options: list[Annotated[str, StringConstraints(min_length=1, max_length=80)]] = Field(
        default_factory=list, max_length=4
    )


class Unresolved(_Strict):
    field: FieldName
    label: Annotated[str, StringConstraints(min_length=1, max_length=120)]
    placeholder: Annotated[str, StringConstraints(pattern=r"^\[\[[A-Z0-9_]+\]\]$")]


class Readiness(str, Enum):
    ready = "ready"
    needs_input = "needs_input"


class Result(_Strict):
    prompt: Annotated[str, StringConstraints(min_length=1, max_length=MAX_PROMPT_CHARS)]
    readiness: Readiness
    unresolved: list[Unresolved] = Field(default_factory=list)
    refinements: list[Annotated[str, StringConstraints(min_length=1, max_length=160)]] = Field(
        default_factory=list, max_length=MAX_REFINEMENTS
    )


class ComposeResponse(_Strict):
    schemaVersion: Literal[1] = SCHEMA_VERSION
    requestId: str
    purposeResolved: ResolvedPurpose
    kind: Literal["question", "result"]
    question: Question | None = None
    result: Result | None = None


class ReportReason(str, Enum):
    inaccurate = "inaccurate"
    harmful = "harmful"
    offensive = "offensive"
    irrelevant = "irrelevant"
    personal_info = "personal_info"
    other = "other"


class ReportRequest(_Strict):
    schemaVersion: Literal[1]
    clientReportId: UUID
    outputRef: ShortId  # requestId respons yang dilaporkan
    outputKind: Literal["question", "result"]
    reason: ReportReason
    note: str | None = Field(default=None, max_length=MAX_ANSWER_CHARS)
    excerpt: str | None = Field(default=None, max_length=MAX_PROMPT_CHARS)


class ReportResponse(_Strict):
    schemaVersion: Literal[1] = SCHEMA_VERSION
    reportId: str


class ErrorDetail(_Strict):
    code: str
    message: str


class ErrorResponse(_Strict):
    schemaVersion: Literal[1] = SCHEMA_VERSION
    requestId: str | None
    error: ErrorDetail
