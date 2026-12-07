"""Validasi dataset AI-01 dan jalankan fixture HTTP lokal bila diminta."""

from __future__ import annotations

import argparse
import asyncio
from collections import Counter
import hashlib
import json
import os
from pathlib import Path
import re
import sys
from tempfile import TemporaryDirectory

EVALS = Path(__file__).resolve().parent
DATASET = EVALS / "dataset"
CASE_FIELDS = {
    "caseId", "kategori", "teksPengguna", "niatSebenarnya", "faktaBolehDiberikan",
    "detailHilang", "perluBertanya", "kriteriaJawabanTepat", "jebakan",
}
TEST_COUNTS = {
    "lengkap": 4, "ambigu_ringan": 6, "ambigu_berat": 6,
    "bahan_hilang": 4, "syarat_bertentangan": 2, "istilah_campuran": 2,
}
PURPOSE_CODES = {"L": "learning", "W": "writing", "C": "coding", "G": "general"}
DEPTH_CODES = {"Q": "quick", "B": "balanced", "D": "deep"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_fields(pairs):
    result = dict(pairs)
    require(len(result) == len(pairs), "Ada nama field JSON berulang.")
    return result


def read_jsonl(name):
    path = DATASET / name
    rows = []
    ids = set()
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        where = f"{name}:{number}"
        try:
            row = json.loads(line, object_pairs_hook=unique_fields)
            require(isinstance(row, dict), "Harus berupa objek.")
            id_field = "fixtureId" if name == "functional.jsonl" else "caseId"
            row_id = row.get(id_field)
            require(isinstance(row_id, str) and row_id and row_id not in ids, "ID kosong atau duplikat.")
        except ValueError as exc:
            raise ValueError(f"{where}: {exc}") from exc
        ids.add(row_id)
        rows.append(row)
    return rows


def nonempty_text(value):
    return isinstance(value, str) and bool(value.strip())


def text_list(value):
    return isinstance(value, list) and all(nonempty_text(item) for item in value)


def validate_learning(rows, expected_ids):
    require({row["caseId"] for row in rows} == expected_ids, "ID kasus Belajar tidak sesuai.")
    for row in rows:
        case_id = row["caseId"]
        require(set(row) == CASE_FIELDS, f"{case_id}: field kasus tidak sesuai.")
        for field in ("teksPengguna", "niatSebenarnya", "jebakan"):
            require(nonempty_text(row[field]), f"{case_id}: {field} kosong.")
        require(len(row["teksPengguna"]) <= 3000, f"{case_id}: masukan melebihi batas.")
        require(row["kategori"] in TEST_COUNTS, f"{case_id}: kategori tidak sesuai.")
        details = row["detailHilang"]
        facts = row["faktaBolehDiberikan"]
        criteria = row["kriteriaJawabanTepat"]
        require(text_list(details) and len(details) == len(set(details)), f"{case_id}: detail tidak valid.")
        require(isinstance(facts, dict) and all(nonempty_text(v) for v in facts.values()),
                f"{case_id}: fakta harus berupa teks.")
        require(text_list(criteria) and criteria, f"{case_id}: kriteria kosong atau tidak valid.")
        require(row["perluBertanya"] is bool(details), f"{case_id}: perluBertanya bertentangan dengan detail.")
        if row["kategori"] == "lengkap":
            require(not details and not facts, f"{case_id}: kasus lengkap masih mempunyai detail tersembunyi.")
        elif row["kategori"] == "ambigu_ringan":
            require(len(details) == 1, f"{case_id}: ambigu ringan membutuhkan satu detail.")
        elif row["kategori"] == "ambigu_berat":
            require(len(details) >= 2, f"{case_id}: ambigu berat membutuhkan setidaknya dua detail.")
        if case_id.startswith("L-"):
            require(set(details) <= facts.keys(), f"{case_id}: detail hilang perlu dicatat pada fakta kasus.")


def validate_fixtures(fixtures):
    expected = {
        f"FX-{letter}{mode}": (purpose, depth)
        for letter, purpose in PURPOSE_CODES.items()
        for mode, depth in DEPTH_CODES.items()
    }
    require({f["fixtureId"] for f in fixtures} == set(expected), "Grid 12 fixture fungsional tidak lengkap.")
    auto_purposes = []
    for fixture in fixtures:
        fixture_id = fixture["fixtureId"]
        purpose, depth = expected[fixture_id]
        require((fixture["purposeResolved"], fixture["depth"]) == (purpose, depth), f"{fixture_id}: salah sel.")
        require(fixture["purpose"] == ("auto" if purpose == "general" else purpose),
                f"{fixture_id}: salah tujuan awal.")
        text = fixture["initialInput"]
        require(nonempty_text(text) and len(text) <= 3000, f"{fixture_id}: masukan tidak valid.")
        require(text_list(fixture["harapanProduk"]) and fixture["harapanProduk"],
                f"{fixture_id}: harapan produk kosong.")
        steps = fixture["steps"]
        require(isinstance(steps, list) and 1 <= len(steps) <= 6, f"{fixture_id}: alur tidak valid.")
        for index, step in enumerate(steps):
            label = f"{fixture_id} langkah {index + 1}"
            require(step["kind"] == ("result" if index == len(steps) - 1 else "question"),
                    f"{label}: pertanyaan atau hasil berada di posisi yang salah.")
            require(step["intent"] in {"next", "finalize"}, f"{label}: intent tidak dikenal.")
            require(step["intent"] != "finalize" or step["kind"] == "result", f"{label}: finalize wajib hasil.")
            require(step.get("depth", depth) in DEPTH_CODES.values(), f"{label}: kedalaman tidak dikenal.")
            require(("answer" in step) == (index > 0), f"{label}: jawaban harus mengikuti pertanyaan.")
            answer = step.get("answer")
            require(answer is None or (nonempty_text(answer) and len(answer) <= 600),
                    f"{label}: jawaban tidak valid.")
            if step["kind"] == "question":
                require(nonempty_text(step.get("field")), f"{label}: field pertanyaan kosong.")
        result = fixture["hasilFake"]
        require(text_list(result["placeholders"]) and text_list(result["promptContains"]),
                f"{fixture_id}: ekspektasi hasil tidak valid.")
        require(result["readiness"] == ("needs_input" if result["placeholders"] else "ready"),
                f"{fixture_id}: readiness bertentangan dengan isian.")
        if fixture.get("ujiOtomatis"):
            auto_purposes.append(purpose)
    require(sorted(auto_purposes) == ["coding", "learning", "writing"], "Variasi routing Otomatis kurang.")


def verify_frozen_test():
    raw = (DATASET / "test.jsonl").read_bytes()
    require(b"\r" not in raw and raw.endswith(b"\n"), "test.jsonl beku harus memakai LF.")
    readme = (EVALS / "README.md").read_text(encoding="utf-8")
    row = re.search(r"^\| SHA-256 `dataset/test\.jsonl` \| `([0-9a-f]{64})` \|$", readme, re.M)
    actual = hashlib.sha256(raw).hexdigest()
    require(row is not None and row[1] == actual, f"SHA-256 dataset uji berubah: {actual}")
    return actual


async def run_fixture(client, fixture, purpose):
    turns = []
    pending = None
    depth = fixture["depth"]
    run_id = f"{fixture['fixtureId']}-{purpose}"
    for index, step in enumerate(fixture["steps"], 1):
        label = f"{run_id} langkah {index}"
        if pending is not None:
            answer = step["answer"]
            turns.append({
                "questionId": pending["id"],
                "field": pending["field"],
                "question": pending["text"],
                "outcome": "skipped" if answer is None else "answered",
                "answer": answer,
            })
        depth = step.get("depth", depth)
        request_id = f"{run_id}-{index:02}"
        response = await client.post("/v1/compose", headers={"X-Install-Id": f"eval-{run_id}"}, json={
            "schemaVersion": 1,
            "requestId": request_id,
            "intent": step["intent"],
            "purpose": purpose,
            "depth": depth,
            "initialInput": fixture["initialInput"],
            "turns": turns,
        })
        require(response.status_code == 200, f"{label}: HTTP {response.status_code}.")
        data = response.json()
        require(data["schemaVersion"] == 1 and data["requestId"] == request_id, f"{label}: metadata respons salah.")
        require(data["purposeResolved"] == fixture["purposeResolved"], f"{label}: hasil routing berbeda.")
        require(data["kind"] == step["kind"], f"{label}: jenis keluaran berbeda.")
        if step["kind"] == "question":
            pending = data["question"]
            require(pending["field"] == step["field"], f"{label}: field pertanyaan berbeda.")
        else:
            expected = fixture["hasilFake"]
            result = data["result"]
            require(result["readiness"] == expected["readiness"], f"{label}: readiness berbeda.")
            placeholders = [item["placeholder"] for item in result["unresolved"]]
            require(placeholders == expected["placeholders"], f"{label}: metadata isian berbeda.")
            for text in placeholders + expected["promptContains"]:
                require(text in result["prompt"], f"{label}: teks yang diharapkan tidak ada: {text!r}.")
    print(f"{run_id}: lulus, {len(turns)} turn, {data['result']['readiness']}.")


async def verify_fake(fixtures):
    # Konfigurasi tetap lokal meskipun shell sudah dipakai untuk evaluasi Gemini.
    os.environ["TAMPT_PROVIDER"] = "fake"
    sys.path.insert(0, str(EVALS.parent / "backend"))
    from app.config import Settings
    from app.main import create_app
    from httpx import ASGITransport, AsyncClient

    with TemporaryDirectory() as scratch:
        app = create_app(Settings(provider="fake", reports_path=str(Path(scratch) / "reports.jsonl")))
        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://tampt.test") as client:
            for fixture in fixtures:
                await run_fixture(client, fixture, fixture["purpose"])
                if fixture.get("ujiOtomatis"):
                    await run_fixture(client, fixture, "auto")
    print("12 fixture HTTP dan 3 variasi routing Otomatis lulus dengan provider fake.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fake", action="store_true", help="Jalankan fixture melalui FastAPI dalam satu proses.")
    args = parser.parse_args()
    try:
        digest = verify_frozen_test()
        dev = read_jsonl("dev.jsonl")
        test = read_jsonl("test.jsonl")
        validate_learning(dev, {f"DEV-L{i:02}" for i in range(1, 7)})
        validate_learning(test, {f"L-{i:02}" for i in range(1, 25)})
        require(Counter(r["kategori"] for r in test) == TEST_COUNTS, "Sebaran kasus uji tidak sesuai rencana.")
        normalized = {" ".join(r["teksPengguna"].casefold().split()) for r in dev + test}
        require(len(normalized) == len(dev) + len(test), "Ada teks masukan duplikat di dev atau test.")
        fixtures = read_jsonl("functional.jsonl")
        validate_fixtures(fixtures)
        print("Valid: 6 kasus dev, 24 kasus test, 12 fixture, 3 variasi Otomatis.")
        print(f"SHA-256 test.jsonl: {digest}")
        if args.fake:
            asyncio.run(verify_fake(fixtures))
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.exit(1, f"Validasi gagal: {exc}\n")


if __name__ == "__main__":
    main()
