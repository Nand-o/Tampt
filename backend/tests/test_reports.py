import json

from conftest import INSTALL


def test_report_saved(client, tmp_path):
    r = client.post("/v1/reports", headers=INSTALL, json={
        "schemaVersion": 1, "outputRef": "e82514cd-ccf5-4d7b", "outputKind": "result",
        "reason": "inaccurate", "excerpt": "Ringkas teks"})
    assert r.status_code == 200
    rid = r.json()["reportId"]
    lines = (tmp_path / "reports.jsonl").read_text().splitlines()
    saved = json.loads(lines[0])
    assert saved["reportId"] == rid
    assert saved["excerpt"] == "Ringkas teks"


def test_report_without_excerpt(client, tmp_path):
    r = client.post("/v1/reports", headers=INSTALL, json={
        "schemaVersion": 1, "outputRef": "abc12345", "outputKind": "question", "reason": "other"})
    assert r.status_code == 200
    saved = json.loads((tmp_path / "reports.jsonl").read_text())
    assert "excerpt" not in saved


def test_report_invalid_reason(client):
    r = client.post("/v1/reports", headers=INSTALL, json={
        "schemaVersion": 1, "outputRef": "abc12345", "outputKind": "result", "reason": "bad"})
    assert r.status_code == 422
