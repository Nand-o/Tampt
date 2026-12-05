import json
import re
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest

from app.schemas import ReportReason, ReportRequest, ReportResponse
from conftest import INSTALL, load_contract

CONTRACT = load_contract("reports")


def report_body(**overrides):
    return {
        "schemaVersion": 1, "clientReportId": str(uuid4()),
        "outputRef": "abc12345", "outputKind": "result", "reason": "inaccurate", **overrides,
    }


def post_report(client, payload):
    return client.post("/v1/reports", headers=INSTALL, json=payload)


def saved_reports(tmp_path):
    return [json.loads(line) for line in (tmp_path / "reports.jsonl").read_text(encoding="utf-8").splitlines()]


def test_report_saved(client, tmp_path):
    payload = report_body(excerpt="Ringkas teks 😀")
    r = post_report(client, payload)
    assert r.status_code == 200
    rid = r.json()["reportId"]
    saved, = saved_reports(tmp_path)
    assert saved["reportId"] == rid
    assert saved["excerpt"] == payload["excerpt"]
    assert saved["clientReportId"] == payload["clientReportId"]


def test_report_without_excerpt(client, tmp_path):
    r = post_report(client, report_body(outputKind="question", reason="other"))
    assert r.status_code == 200
    saved, = saved_reports(tmp_path)
    assert "excerpt" not in saved


def test_report_invalid_reason(client):
    r = post_report(client, report_body(reason="bad"))
    assert r.status_code == 422
    assert r.json()["error"]["code"] == "INVALID_INPUT"


def test_all_report_reasons_are_in_contract():
    assert {reason.value for reason in ReportReason} == set(CONTRACT["reasons"])


@pytest.mark.parametrize("case", CONTRACT["cases"], ids=lambda case: case["name"])
def test_report_contract(client, tmp_path, case):
    request = ReportRequest.model_validate(case["request"])
    assert request.model_dump(mode="json", exclude_none=True) == case["request"]
    expected = ReportResponse.model_validate(case["response"])
    response = post_report(client, case["request"])
    assert response.status_code == 200
    report_id = response.json()["reportId"]
    assert re.fullmatch(r"rep-[a-f0-9]{12}", report_id)
    assert response.json() == expected.model_copy(update={"reportId": report_id}).model_dump()
    saved, = saved_reports(tmp_path)
    assert {key: val for key, val in saved.items() if key not in {"reportId", "receivedAt"}} == case["request"]


@pytest.mark.parametrize("reason", CONTRACT["reasons"])
def test_report_reason(client, tmp_path, reason):
    assert post_report(client, report_body(reason=reason)).status_code == 200
    assert saved_reports(tmp_path)[0]["reason"] == reason


@pytest.mark.parametrize("client_id", [None, "bukan-uuid"])
def test_report_requires_uuid(client, client_id):
    payload = report_body(clientReportId=client_id)
    if client_id is None:
        del payload["clientReportId"]
    response = post_report(client, payload)
    assert response.status_code == 422
    assert response.json()["error"]["code"] == "INVALID_INPUT"


def test_report_retries_keep_the_first_record(client, tmp_path):
    payload = report_body(reason="personal_info")
    response = post_report(client, payload)
    assert response.status_code == 200

    retry = post_report(client, {**payload, "clientReportId": payload["clientReportId"].upper(), "reason": "other"})
    assert retry.status_code == 200
    assert retry.json() == response.json()
    saved, = saved_reports(tmp_path)
    assert saved["reason"] == "personal_info"

    second = post_report(client, report_body(reason="personal_info"))
    assert second.status_code == 200
    assert second.json()["reportId"] != response.json()["reportId"]
    assert len(saved_reports(tmp_path)) == 2


def test_report_retries_survive_restart_and_keep_legacy_records(make_client, tmp_path):
    path = tmp_path / "reports.jsonl"
    legacy = {"schemaVersion": 1, "reportId": "rep-lama", "reason": "other"}
    path.write_text(json.dumps(legacy) + "\n", encoding="utf-8")
    payload = report_body()
    with make_client() as client:
        original = post_report(client, payload)
        assert original.status_code == 200

    with make_client() as restarted:
        retry = post_report(restarted, payload)
    assert retry.status_code == 200
    assert retry.json() == original.json()
    old, new = saved_reports(tmp_path)
    assert old == legacy
    assert new["clientReportId"] == payload["clientReportId"]


def test_simultaneous_report_retries_store_one_record(client, tmp_path):
    payload = report_body()
    with ThreadPoolExecutor(max_workers=4) as executor:
        responses = list(executor.map(lambda _: post_report(client, payload), range(8)))
    assert all(response.status_code == 200 for response in responses)
    saved, = saved_reports(tmp_path)
    assert {response.json()["reportId"] for response in responses} == {saved["reportId"]}


def test_append_after_an_interrupted_record(make_client, tmp_path):
    path = tmp_path / "reports.jsonl"
    path.write_bytes(b'{"reportId": "rep-interrupted"')
    payload = report_body()
    first = post_report(make_client(), payload)
    retry = post_report(make_client(), payload)
    assert first.status_code == retry.status_code == 200
    assert first.json() == retry.json()
    lines = path.read_text(encoding="utf-8").splitlines()
    assert len(lines) == 2
    assert json.loads(lines[1])["reportId"] == first.json()["reportId"]
