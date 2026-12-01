"""Antarmuka penyedia model. Aturan sesi tetap di luar adapter vendor."""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Any, Literal, Protocol

from ..schemas import ComposeRequest


@dataclass
class Draft:
    """Usulan mentah dari model, divalidasi oleh rules.build_response."""

    kind: Literal["question", "result"]
    purpose: str | None = None
    question: dict[str, Any] | None = None
    result: dict[str, Any] | None = None
    usage: dict[str, int] = field(default_factory=dict)


class ProviderBlocked(Exception):
    """Konten ditolak oleh pemeriksaan keamanan penyedia."""


class ProviderTimeout(Exception):
    pass


class ProviderUnavailable(Exception):
    pass


class Provider(Protocol):
    name: str
    model: str

    def compose(self, req: ComposeRequest, allow_question: bool) -> Draft: ...
