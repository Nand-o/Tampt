import json
import time
import uuid
from collections.abc import Callable
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app
from app.providers.base import Draft
from app.providers.fake import FakeProvider
from app.schemas import ComposeRequest

INSTALL = {"X-Install-Id": "install-test-0001"}
CONTRACTS = Path(__file__).resolve().parents[2] / "contracts"


def load_contract(name):
    return json.loads((CONTRACTS / f"{name}.json").read_text(encoding="utf-8"))


class SlowFakeProvider(FakeProvider):
    def __init__(self, on_start: Callable[[float], None]):
        self._on_start = on_start

    def compose(self, req: ComposeRequest, allow_question: bool) -> Draft:
        self._on_start(time.perf_counter())
        time.sleep(2)
        return super().compose(req, allow_question)


def body(text="Bantu aku belajar basis data", *, intent="next", purpose="auto", depth="balanced", turns=None):
    return {
        "schemaVersion": 1,
        "requestId": str(uuid.uuid4()),
        "intent": intent,
        "purpose": purpose,
        "depth": depth,
        "initialInput": text,
        "turns": turns or [],
    }


def answered(i, field, answer="jawaban"):
    return {"questionId": f"q{i}", "field": field, "question": f"Pertanyaan {i}?", "outcome": "answered", "answer": answer}


def skipped(i, field):
    return {"questionId": f"q{i}", "field": field, "question": f"Pertanyaan {i}?", "outcome": "skipped", "answer": None}


@pytest.fixture
def make_client(tmp_path):
    def _make(provider=None, *, quota=None, **overrides):
        settings = Settings(reports_path=str(tmp_path / "reports.jsonl"), **overrides)
        return TestClient(create_app(settings, provider or FakeProvider(), quota))

    return _make


@pytest.fixture
def client(make_client):
    return make_client()
