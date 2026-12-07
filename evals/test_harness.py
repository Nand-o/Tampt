"""Tes unit dan integrasi harness evaluasi AI-02 / AI-03 (provider fake & data sintetis)."""

from __future__ import annotations

import asyncio
import csv
import json
import math
from pathlib import Path
import sys

import pytest

EVALS_DIR = Path(__file__).resolve().parent
if str(EVALS_DIR) not in sys.path:
    sys.path.insert(0, str(EVALS_DIR))

import analyze  # noqa: E402
import blind_sheet  # noqa: E402
import run_benchmark  # noqa: E402
import run_smoke  # noqa: E402
import validate_dataset  # noqa: E402


def test_frozen_dataset_hash_unchanged() -> None:
    digest = validate_dataset.verify_frozen_test()
    assert digest == "740016ec3e70b14efed4c5f1acdf38fe4c5871afd61a6e2b8ee2786d5039c06f"


def test_exact_sign_test_matches_doc_05_anchors() -> None:
    # Rujukan 05_EVALUASI_AI_DAN_PILOT.md baris 99: 15/6 -> ~0,078; 15/9 -> ~0,31.
    assert math.isclose(analyze.exact_sign_test_two_sided(15, 6), 0.0783538818359375, rel_tol=1e-9)
    assert math.isclose(analyze.exact_sign_test_two_sided(15, 9), 0.30745625495910645, rel_tol=1e-9)
    assert analyze.exact_sign_test_two_sided(0, 0) == 1.0
    assert math.isclose(analyze.exact_sign_test_two_sided(6, 0), 2 / 64, rel_tol=1e-9)
    assert analyze.exact_sign_test_two_sided(3, 3) == 1.0


def test_cohens_kappa_perfect_mixed_and_degenerate() -> None:
    perf = analyze.cohens_kappa(["C_menang", "B_menang", "seri"], ["C_menang", "B_menang", "seri"])
    assert perf["percentAgree"] == 100.0
    assert perf["kappa"] == 1.0

    # 2x2/3x3 contoh: sepakat 4/6, marginal sama (3 C, 3 B -> p_e = 0.5, p_o = 2/3, kappa = 1/3).
    mixed = analyze.cohens_kappa(
        ["C_menang", "C_menang", "C_menang", "B_menang", "B_menang", "B_menang"],
        ["C_menang", "C_menang", "B_menang", "B_menang", "B_menang", "C_menang"],
    )
    assert mixed["agreeCount"] == 4
    assert math.isclose(mixed["kappa"], 1 / 3, abs_tol=1e-4)

    deg = analyze.cohens_kappa(["C_menang", "C_menang"], ["C_menang", "C_menang"])
    assert deg["kappa"] == 1.0
    assert "p_e = 1,0" in deg["note"]


def test_compare_pair_fatal_dominance_rules() -> None:
    c_high_fatal = {"answerTotal": 20, "gagalFatal": True}
    b_low_ok = {"answerTotal": 8, "gagalFatal": False}
    r1 = analyze.compare_pair(c_high_fatal, b_low_ok)
    assert r1["decision"] == "B_menang"
    assert not r1["bothFatal"]

    b_fatal = {"answerTotal": 20, "gagalFatal": True}
    c_ok = {"answerTotal": 10, "gagalFatal": False}
    r2 = analyze.compare_pair(c_ok, b_fatal)
    assert r2["decision"] == "C_menang"

    both = analyze.compare_pair(c_high_fatal, b_fatal)
    assert both["decision"] == "seri"
    assert both["bothFatal"] is True

    win = analyze.compare_pair({"answerTotal": 16, "gagalFatal": False}, {"answerTotal": 14, "gagalFatal": False})
    assert win["decision"] == "C_menang"


def test_nearest_rank_and_cost_includes_thoughts_as_output() -> None:
    vals = [10, 20, 30, 40, 50, 60, 70, 80, 90, 100]
    assert analyze.nearest_rank(vals, 50) == 50.0
    assert analyze.nearest_rank(vals, 95) == 100.0
    assert analyze.nearest_rank([], 95) == 0.0

    cost = analyze.estimate_cost_usd({"input": 1_000_000, "output": 250_000, "thoughts": 250_000}, 0.25, 1.50)
    assert math.isclose(cost, 0.25 + 0.75, rel_tol=1e-9)


def test_simulated_fact_matcher_respects_used_keys_and_codepoint_limit() -> None:
    facts = {
        "level": "Pemula, baru belajar array.",
        "format": "Penjelasan + 2 latihan singkat.",
        "transkrip": "Transkrip kuliah belum tersedia.",
        "batasan": "😊" * 650,
    }
    used: set[str] = set()
    k1, a1 = run_benchmark.select_simulated_fact(facts, used, "level", "Sejauh mana paham?")
    assert k1 == "level" and a1 == "Pemula, baru belajar array."
    used.add(k1)

    # Kunci yang sudah dipakai tidak diulang -> Lewati (None).
    k2, a2 = run_benchmark.select_simulated_fact(facts, used, "level", "Sejauh mana paham?")
    assert (k2, a2) == (None, None)

    # Pencocokan langsung nama kunci pada teks pertanyaan.
    k3, a3 = run_benchmark.select_simulated_fact(facts, used, "misc", "Apakah transkrip sudah ada?")
    assert k3 == "transkrip" and "belum tersedia" in (a3 or "")
    used.add(k3)

    # Pemotongan tepat pada batas 600 code point (DEC-06).
    k4, a4 = run_benchmark.select_simulated_fact(facts, used, "constraints", "Ada batasan?")
    assert k4 == "batasan" and a4 is not None and len(a4) == 600

    # Kasus lengkap tanpa fakta selalu mengembalikan Lewati.
    assert run_benchmark.select_simulated_fact({}, set(), "output_format", "Bentuk apa?") == (None, None)


def test_smoke_fake_end_to_end(tmp_path: Path) -> None:
    out_dir = tmp_path / "smoke-fake"
    report = asyncio.run(run_smoke.execute_smoke(
        provider_name="fake",
        model="gemini-3.1-flash-lite",
        timeout_seconds=10.0,
        error_mode="both",
        forced_timeout_seconds=1.0,
        blocked_input="",
        check_model=False,
        out_dir=out_dir,
    ))
    assert report["isRealGemini"] is False
    assert report["summary"]["total"] == 5
    assert report["summary"]["passed"] == 5
    assert (out_dir / "smoke.json").is_file()
    md = (out_dir / "smoke.md").read_text(encoding="utf-8")
    assert "BUKAN" in md and "FX-LQ" in md and "FX-LB" in md and "FX-GQ" in md


def test_smoke_gemini_refuses_without_api_key(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    with pytest.raises(RuntimeError, match="GEMINI_API_KEY"):
        asyncio.run(run_smoke.execute_smoke(
            provider_name="gemini",
            model="gemini-3.1-flash-lite",
            timeout_seconds=5.0,
            error_mode="timeout",
            forced_timeout_seconds=1.0,
            blocked_input="",
            check_model=False,
            out_dir=tmp_path / "smoke-gemini",
        ))


def _fill_synthetic_scores(csv_path: Path, key_map: dict[str, dict[str, str]], overrides: dict[tuple[str, str], dict[str, str]]) -> None:
    with csv_path.open("r", encoding="utf-8-sig", newline="") as handle:
        rows = list(csv.DictReader(handle))
    for row in rows:
        cid = row["caseId"]
        variant = key_map[cid][row["label"]]
        base = "4" if variant == "C" else ("3" if variant == "B" else "2")
        for d in blind_sheet.PROMPT_DIMS + blind_sheet.ANSWER_DIMS:
            row[d] = base
        row["gagal_fatal"] = "tidak"
        row["alasan_gagal_fatal"] = ""
        row["langsung_pakai"] = "ya" if variant == "C" else "tidak"
        row["catatan"] = "uji sintetis"
        for k, v in overrides.get((cid, variant), {}).items():
            row[k] = v
    with csv_path.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=blind_sheet.CSV_COLUMNS)
        writer.writeheader()
        writer.writerows(rows)


def test_benchmark_blind_and_analyze_pipeline_with_fake(tmp_path: Path) -> None:
    run_dir = tmp_path / "run-dev"
    manifest = asyncio.run(run_benchmark.execute_benchmark(
        split="dev",
        variants=["A", "B", "C", "D"],
        provider_name="fake",
        compose_model="gemini-3.1-flash-lite",
        target_model="gemini-3.1-flash-lite",
        temperature=0.2,
        max_output_tokens=512,
        timeout_seconds=10.0,
        answer_mode="auto",
        limit=3,
        out_dir=run_dir,
    ))
    assert manifest["isRealGemini"] is False
    assert manifest["caseCount"] == 3
    assert manifest["variants"] == ["A", "B", "C", "D"]

    blind_dir = tmp_path / "blind"
    key_path = tmp_path / "secret_key.json"
    info = blind_sheet.generate_blind_package(run_dir, blind_dir, key_path, ["r1", "r2"], seed=42)
    assert info["rowsPerRater"] == 12
    # Pastikan berkas kunci tidak masuk folder penilai dan tidak ada label "Varian C" bocor.
    assert not (blind_dir / "secret_key.json").exists()
    packet = (blind_dir / "paket_penilai.md").read_text(encoding="utf-8")
    assert "Keluaran P" in packet and "Keluaran S" in packet
    assert "Varian C" not in packet and "questionsAsked" not in packet

    key_data = json.loads(key_path.read_text(encoding="utf-8"))
    mapping = key_data["mapping"]
    r1_csv = blind_dir / "skor_r1.csv"
    r2_csv = blind_dir / "skor_r2.csv"

    # R1: DEV-L01 C menang, DEV-L02 C kalah (B menang), DEV-L03 C gagal fatal.
    _fill_synthetic_scores(r1_csv, mapping, {
        ("DEV-L02", "B"): {"j_kesesuaian": "5", "j_batasan": "5", "j_kegunaan": "5", "j_fakta": "5"},
        ("DEV-L03", "C"): {"gagal_fatal": "ya", "alasan_gagal_fatal": "fakta uji"},
    })
    # R2: sama kecuali DEV-L01 beda 2 poin pada p_struktur -> harus masuk daftar adjudikasi.
    _fill_synthetic_scores(r2_csv, mapping, {
        ("DEV-L01", "C"): {"p_struktur": "2"},
        ("DEV-L02", "B"): {"j_kesesuaian": "5", "j_batasan": "5", "j_kegunaan": "5", "j_fakta": "5"},
        ("DEV-L03", "C"): {"gagal_fatal": "ya", "alasan_gagal_fatal": "fakta uji"},
    })

    report = analyze.analyze_run(
        run_dir=run_dir,
        key_path=key_path,
        rater_paths=[r1_csv, r2_csv],
        compose_in_price=0.25,
        compose_out_price=1.50,
        price_date="2026-12-07",
    )
    he = report["humanEval"]
    assert he["preDiscussionAgreement"]["percentAgree"] == 100.0
    assert len(he["adjudicationNeeded"]) == 1
    assert he["adjudicationNeeded"][0]["caseId"] == "DEV-L01"
    cvb = he["cVsB"]
    assert (cvb["wins"], cvb["ties"], cvb["losses"]) == (1, 0, 2)
    assert len(cvb["topWins"]) == 1 and cvb["topWins"][0]["caseId"] == "DEV-L01"
    assert len(cvb["topLossesOrFailures"]) == 2

    md = analyze.render_markdown(report)
    assert "BUKAN" in md and "Cohen's κ" in md and "Keterbatasan" in md
