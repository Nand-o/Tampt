import asyncio
import json
import time
from datetime import datetime, timezone

import pytest
from httpx import ASGITransport, AsyncClient

from app.config import Settings
from app.main import create_app
from app.providers import fake
from app.providers.base import Draft
from app.quota import QuotaStore
from app.schemas import MAX_REQUEST_BYTES, ComposeRequest, ComposeResponse, ErrorResponse
from conftest import INSTALL, SlowFakeProvider, answered, body, load_contract, skipped

CONTRACT = load_contract("compose")


def post(client, payload, headers=INSTALL):
    return client.post("/v1/compose", json=payload, headers=headers)


def test_healthz(client):
    assert client.get("/healthz").json() == {"status": "ok"}


def test_default_gemini_timeout_matches_contract(monkeypatch):
    monkeypatch.delenv("GEMINI_TIMEOUT_SECONDS", raising=False)
    timeouts = CONTRACT["timeouts"]
    assert Settings.from_env().gemini_timeout_seconds == timeouts["geminiSeconds"]
    assert timeouts["geminiSeconds"] < timeouts["clientSeconds"]


@pytest.mark.parametrize("case", CONTRACT["success"], ids=lambda case: case["name"])
def test_compose_success_contract(client, case):
    request = ComposeRequest.model_validate(case["request"])
    assert request.model_dump(mode="json") == case["request"]
    expected = ComposeResponse.model_validate(case["response"])
    response = post(client, case["request"])
    assert response.status_code == case["status"]
    assert response.json() == expected.model_dump(mode="json", exclude_none=True) == case["response"]


@pytest.mark.parametrize("case", CONTRACT["errors"], ids=lambda case: case["name"])
def test_compose_error_contract(make_client, case):
    name = case["name"]
    quota = QuotaStore(120, 1, clock=lambda: datetime(2026, 12, 3, 23, 58, 30, tzinfo=timezone.utc))
    if name == "RATE_LIMITED":
        quota.reserve(INSTALL["X-Install-Id"])
    payload = case["request"]
    if name == "PAYLOAD_TOO_LARGE":
        payload = {**payload, "initialInput": "x" * (MAX_REQUEST_BYTES + 1)}

    with make_client(
        quota=quota, generation_enabled=name != "GENERATION_DISABLED",
        app_key="kunci-tiruan" if name == "APP_CHECK_REQUIRED" else "",
    ) as client:
        response = post(client, payload)

    expected = ErrorResponse.model_validate(case["response"])
    assert response.status_code == case["status"]
    assert response.json() == expected.model_dump(mode="json") == case["response"]
    for header, value in case.get("headers", {}).items():
        assert response.headers[header] == value


def test_healthz_responds_during_slow_compose():
    async def run():
        loop = asyncio.get_running_loop()
        started = loop.create_future()

        def on_start(started_at: float) -> None:
            loop.call_soon_threadsafe(started.set_result, started_at)

        app = create_app(Settings(), provider=SlowFakeProvider(on_start))
        payload = body(intent="finalize")
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://tampt.test") as client:
            async def healthz_after_provider_starts():
                # Ukur dari awal panggilan provider, termasuk waktu event loop tertahan.
                started_at = await asyncio.wait_for(started, timeout=5)
                response = await client.get("/healthz")
                return response, (time.perf_counter() - started_at) * 1000

            compose, (health, elapsed_ms) = await asyncio.gather(
                post(client, payload), healthz_after_provider_starts()
            )

        assert compose.status_code == 200
        assert compose.json()["requestId"] == payload["requestId"]
        assert health.status_code == 200
        assert health.json() == {"status": "ok"}
        assert elapsed_ms < 200, f"/healthz butuh {elapsed_ms:.1f} ms saat provider berjalan"

    asyncio.run(run())


# ---------- Validasi input ----------

@pytest.mark.parametrize(
    "mutate",
    [
        lambda b: b.update(initialInput="   "),
        lambda b: b.update(initialInput="x" * 3001),
        lambda b: b.update(schemaVersion=2),
        lambda b: b.update(depth="extreme"),
        lambda b: b.update(purpose="music"),
        lambda b: b.update(turns=[answered(i, f"f{i}") for i in range(1, 7)]),
        lambda b: b.update(turns=[answered(1, "a"), answered(1, "b")]),
        lambda b: b.update(turns=[{**answered(1, "a"), "answer": ""}]),
        lambda b: b.update(turns=[answered(1, "a", " \t\n ")]),
        lambda b: b.update(turns=[{**skipped(1, "a"), "answer": "isi"}]),
        lambda b: b.update(turns=[answered(1, "a", "x" * 601)]),
        lambda b: b.update(extra="no"),
    ],
)
def test_invalid_input_rejected(client, mutate):
    b = body()
    mutate(b)
    r = post(client, b)
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "INVALID_INPUT"


def test_payload_too_large(client):
    b = body()
    b["turns"] = []
    raw = '{"pad":"' + "x" * 40000 + '"}'
    r = client.post("/v1/compose", content=raw, headers={**INSTALL, "Content-Type": "application/json"})
    assert r.status_code == 413
    assert r.json()["error"]["code"] == "PAYLOAD_TOO_LARGE"


@pytest.mark.parametrize("length,status", [(3000, 200), (3001, 422)])
def test_input_counts_unicode_code_points(client, length, status):
    text = "x" * (length - 4) + "😀👩‍💻"
    r = post(client, body(text, intent="finalize"))
    assert r.status_code == status
    if status == 422:
        assert r.json()["error"]["code"] == "INVALID_INPUT"


@pytest.mark.parametrize("intent", ["next", "finalize"])
@pytest.mark.parametrize("prefix", ["", "😀" * 80 + " — "], ids=["catatan", "opsi-dan-catatan"])
@pytest.mark.parametrize("length,status", [(600, 200), (601, 422)])
def test_sent_answer_counts_unicode_code_points(client, intent, prefix, length, status):
    answer = prefix + "x" * (length - len(prefix) - 4) + "😀👩‍💻"
    r = post(client, body(intent=intent, turns=[answered(1, "output_format", answer)]))
    assert r.status_code == status
    if status == 422:
        assert r.json()["error"]["code"] == "INVALID_INPUT"


def test_payload_byte_limit_is_independent_of_character_limits(client):
    turns = [{**answered(i, f"f{i}", "😀" * 600), "question": "😀" * 500} for i in range(1, 6)]
    payload = body("😀" * 3000, depth="deep", intent="finalize", turns=turns)
    raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
    assert len(raw) > 32 * 1024
    r = client.post("/v1/compose", content=raw, headers={**INSTALL, "Content-Type": "application/json"})
    assert r.status_code == 413
    assert r.json()["error"]["code"] == "PAYLOAD_TOO_LARGE"


def test_missing_install_id(client):
    r = post(client, body(), headers={})
    assert r.status_code == 422


def test_app_key_enforced(make_client):
    c = make_client(app_key="rahasia")
    assert post(c, body()).json()["error"]["code"] == "APP_CHECK_REQUIRED"
    ok = post(c, body(), headers={**INSTALL, "X-Tampt-Key": "rahasia"})
    assert ok.status_code == 200


# ---------- Alur dan batas mode ----------

def test_ambiguous_learning_asks_one_question(client):
    r = post(client, body("Bantu aku belajar JOIN buat kuis"))
    data = r.json()
    assert r.status_code == 200
    assert data["kind"] == "question"
    assert data["purposeResolved"] == "learning"
    assert data["question"]["id"] == "q1"
    assert 0 < len(data["question"]["options"]) <= 4


def test_complete_prompt_goes_straight_to_result(client):
    text = ("Buat tiga soal latihan INNER JOIN untuk mahasiswa pemula dengan dua tabel contoh kecil, "
            "lalu letakkan kunci jawaban dan pembahasan setelah semua soal, dalam bahasa Indonesia yang santai")
    for depth in ("quick", "balanced", "deep"):
        data = post(client, body(text, depth=depth)).json()
        assert data["kind"] == "result", depth
        assert data["result"]["readiness"] == "ready"


@pytest.mark.parametrize("depth,limit", [("quick", 1), ("balanced", 3), ("deep", 5)])
def test_mode_limit_forces_result(client, depth, limit):
    text = "Bantu aku belajar #fake-always-ask"
    turns = []
    for i in range(1, limit + 1):
        data = post(client, body(text, depth=depth, turns=turns)).json()
        assert data["kind"] == "question", (depth, i)
        q = data["question"]
        turns.append(answered(i, q["field"]))
    data = post(client, body(text, depth=depth, turns=turns)).json()
    assert data["kind"] == "result"


def test_lowered_depth_accepts_history_and_finalizes(client):
    turns = [answered(1, "output_format"), answered(2, "level"), answered(3, "scope")]
    data = post(client, body("Bantu aku belajar #fake-always-ask", depth="quick", turns=turns)).json()
    assert data["kind"] == "result"


def test_finalize_returns_result_even_when_ambiguous(client):
    data = post(client, body("Bantu aku belajar", intent="finalize")).json()
    assert data["kind"] == "result"


def test_skipped_turn_counts_toward_limit(client):
    data = post(client, body("Bantu aku belajar #fake-always-ask", depth="quick", turns=[skipped(1, "output_format")])).json()
    assert data["kind"] == "result"


def test_does_not_repeat_answered_field(client):
    data = post(client, body("Bantu aku belajar JOIN", turns=[answered(1, "output_format", "Latihan soal")])).json()
    assert data["kind"] == "question"
    assert data["question"]["field"] != "output_format"
    assert data["question"]["id"] == "q2"


def test_summary_without_source_needs_input(client):
    text = "Buat prompt untuk merangkum teks berikut jadi lima poin singkat"
    data = post(client, body(text, depth="quick", turns=[skipped(1, "source_text")])).json()
    assert data["kind"] == "result"
    assert data["purposeResolved"] == "general"
    res = data["result"]
    assert res["readiness"] == "needs_input"
    assert res["unresolved"][0]["placeholder"] == "[[TEKS_SUMBER]]"
    assert "[[TEKS_SUMBER]]" in res["prompt"]


@pytest.mark.parametrize("purpose", ["learning", "writing", "coding"])
def test_explicit_purpose_respected(client, purpose):
    data = post(client, body("Bantu ringkas ini", purpose=purpose)).json()
    assert data["purposeResolved"] == purpose


@pytest.mark.parametrize(
    "text,expected",
    [
        ("Buat pengumuman latihan presentasi di grup", "writing"),
        ("Daftar Flutter saya tidak berubah saat refresh", "coding"),
        ("Bantu aku belajar normalisasi basis data", "learning"),
        ("Bantu aku rencanakan liburan", "general"),
    ],
)
def test_auto_routing(client, text, expected):
    assert post(client, body(text)).json()["purposeResolved"] == expected


# ---------- Kegagalan ----------

@pytest.mark.parametrize("intent,kind", [("next", "question"), ("finalize", "result")])
def test_slow_fake_delays_without_changing_response(client, monkeypatch, intent, kind):
    pauses = []
    monkeypatch.setattr(fake, "sleep", pauses.append, raising=False)
    # Input ini tetap perlu klarifikasi walau marker menjadikannya 28 kata.
    idea = "Buat latihan " + "graf " * 25
    plain = body(idea, intent=intent)
    normal = post(client, plain)
    assert normal.status_code == 200
    assert normal.json()["kind"] == kind
    assert pauses == []

    delayed = post(client, {**plain, "initialInput": f"{idea}#fake-slow"})
    assert delayed.status_code == 200
    assert delayed.json() == normal.json()
    assert pauses == [8]


@pytest.mark.parametrize(
    "tag,status,code",
    [
        ("#fake-timeout", 504, "MODEL_TIMEOUT"),
        ("#fake-blocked", 422, "CONTENT_BLOCKED"),
        ("#fake-broken", 502, "MODEL_INVALID_OUTPUT"),
        ("#fake-unavail", 503, "MODEL_UNAVAILABLE"),
    ],
)
def test_provider_failures(client, tag, status, code):
    b = body(f"Bantu aku {tag}")
    r = post(client, b)
    assert r.status_code == status
    assert r.json()["error"]["code"] == code
    assert r.json()["requestId"] == b["requestId"]


class StubProvider:
    name = "stub"
    model = "stub"

    def __init__(self, draft):
        self.draft = draft
        self.calls = 0

    def compose(self, req, allow_question):
        self.calls += 1
        return self.draft


def test_question_rejected_when_finalizing(make_client):
    stub = StubProvider(Draft(kind="question", question={"field": "x", "text": "?", "options": []}))
    r = post(make_client(stub), body(intent="finalize"))
    assert r.status_code == 502


def test_ready_with_unresolved_is_rejected(make_client):
    stub = StubProvider(Draft(kind="result", result={
        "prompt": "Ringkas [[TEKS]]", "readiness": "ready",
        "unresolved": [{"field": "t", "label": "Teks", "placeholder": "[[TEKS]]"}], "refinements": []}))
    assert post(make_client(stub), body()).status_code == 502


def test_placeholder_missing_from_prompt_is_rejected(make_client):
    stub = StubProvider(Draft(kind="result", result={
        "prompt": "Ringkas teks", "readiness": "needs_input",
        "unresolved": [{"field": "t", "label": "Teks", "placeholder": "[[TEKS]]"}], "refinements": []}))
    assert post(make_client(stub), body()).status_code == 502


def test_fenced_prompt_rejected(make_client):
    stub = StubProvider(Draft(kind="result", result={
        "prompt": "```\nhalo\n```", "readiness": "ready", "unresolved": [], "refinements": []}))
    assert post(make_client(stub), body()).status_code == 502


def test_blank_prompt_rejected(make_client):
    stub = StubProvider(Draft(kind="result", result={"prompt": " \n\t", "readiness": "ready"}))
    response = post(make_client(stub), body(intent="finalize"))
    assert response.status_code == 502
    assert response.json()["error"]["code"] == "MODEL_INVALID_OUTPUT"


def test_explicit_purpose_overrides_model(make_client):
    stub = StubProvider(Draft(kind="result", purpose="coding", result={
        "prompt": "Halo", "readiness": "ready", "unresolved": [], "refinements": []}))
    assert post(make_client(stub), body(purpose="writing")).json()["purposeResolved"] == "writing"


def test_uppercase_unresolved_and_question_fields_normalized_f28(make_client):
    # Regresi F-28: model flash-lite sering mengembalikan field unresolved huruf kapital.
    stub_res = StubProvider(Draft(kind="result", purpose="learning", result={
        "prompt": "Ringkas [[CATATAN_KULIAH]].",
        "readiness": "needs_input",
        "unresolved": [{"field": " CATATAN_KULIAH ", "label": "Catatan kuliah", "placeholder": "[[CATATAN_KULIAH]]"}],
        "refinements": [],
    }))
    r = post(make_client(stub_res), body(intent="finalize"))
    assert r.status_code == 200
    assert r.json()["result"]["unresolved"][0]["field"] == "catatan_kuliah"

    stub_q = StubProvider(Draft(kind="question", purpose="learning", question={
        "field": " OUTPUT_FORMAT ", "text": "Bentuk apa?", "options": ["Ringkasan"],
    }))
    rq = post(make_client(stub_q), body())
    assert rq.status_code == 200
    assert rq.json()["question"]["field"] == "output_format"


def test_case_insensitive_duplicate_or_invalid_fields_still_rejected_f28(make_client):
    dup_res = StubProvider(Draft(kind="result", purpose="learning", result={
        "prompt": "Ringkas [[A]] dan [[B]].",
        "readiness": "needs_input",
        "unresolved": [
            {"field": "TEKS", "label": "A", "placeholder": "[[A]]"},
            {"field": "teks", "label": "B", "placeholder": "[[B]]"},
        ],
        "refinements": [],
    }))
    assert post(make_client(dup_res), body(intent="finalize")).status_code == 502

    rep_q = StubProvider(Draft(kind="question", purpose="learning", question={
        "field": "LEVEL", "text": "Tingkat?", "options": ["Pemula"],
    }))
    assert post(make_client(rep_q), body(turns=[answered(1, "level", "Pemula")])).status_code == 502

    bad_sym = StubProvider(Draft(kind="result", purpose="learning", result={
        "prompt": "Ringkas [[TEKS]].",
        "readiness": "needs_input",
        "unresolved": [{"field": "teks sumber!", "label": "Teks", "placeholder": "[[TEKS]]"}],
        "refinements": [],
    }))
    assert post(make_client(bad_sym), body(intent="finalize")).status_code == 502


# ---------- Kuota ----------

def test_quota_per_install(make_client):
    c = make_client(daily_limit_install=2)
    assert post(c, body()).status_code == 200
    assert post(c, body()).status_code == 200
    r = post(c, body())
    assert r.status_code == 429
    assert r.json()["error"]["code"] == "RATE_LIMITED"
    assert int(r.headers["Retry-After"]) > 0
    other = post(c, body(), headers={"X-Install-Id": "install-lain-0002"})
    assert other.status_code == 200


def test_quota_counts_failed_calls(make_client):
    c = make_client(daily_limit_install=1)
    assert post(c, body("x #fake-timeout")).status_code == 504
    assert post(c, body()).status_code == 429


def test_quota_global(make_client):
    c = make_client(daily_limit_global=1)
    assert post(c, body()).status_code == 200
    assert post(c, body(), headers={"X-Install-Id": "install-lain-0002"}).status_code == 429


def test_invalid_request_does_not_consume_quota(make_client):
    c = make_client(daily_limit_install=1)
    assert post(c, body("   ")).status_code == 422
    assert post(c, body()).status_code == 200


def test_generation_kill_switch(make_client):
    r = post(make_client(generation_enabled=False), body())
    assert r.status_code == 503
    assert r.json()["error"]["code"] == "GENERATION_DISABLED"
