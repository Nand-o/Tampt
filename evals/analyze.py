"""Menganalisis hasil benchmark AI-03 dan skor dua penilai manusia sesuai rubric.md.

Menghitung:
- Skor prompt (5 dimensi, 5–25) dan skor jawaban AI tujuan (4 dimensi, 4–20) terpisah.
- Keputusan C vs B per kasus dengan aturan gagal fatal (`rubric.md`).
- Persentase kesepakatan dan Cohen's kappa pra-diskusi dari dua penilai mandiri.
- Daftar kasus yang wajib didiskusikan (beda keputusan atau selisih > 1 poin).
- Uji tanda binomial dua arah eksak (tanpa kasus seri).
- Efisiensi klarifikasi (median & sebaran jumlah pertanyaan per kategori).
- Proporsi jawaban langsung pakai pada percobaan pertama.
- Latensi p50/p95 (nearest-rank), panggilan per sesi, token, dan estimasi biaya.
- Tiga contoh kasus C menang dan tiga contoh kasus kalah/gagal, plus keterbatasan 24 kasus.
"""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import csv
import json
import math
from pathlib import Path
import statistics
import sys
from typing import Any

EVALS_DIR = Path(__file__).resolve().parent
if str(EVALS_DIR) not in sys.path:
    sys.path.insert(0, str(EVALS_DIR))
from blind_sheet import ANSWER_DIMS, PROMPT_DIMS  # noqa: E402

DECISIONS = ("C_menang", "seri", "B_menang")
_TRUE_VALUES = {"ya", "y", "yes", "true", "1"}
_FALSE_VALUES = {"tidak", "tdk", "t", "no", "false", "0"}


def parse_bool_flag(raw: str, where: str) -> bool:
    val = (raw or "").strip().lower()
    if val in _TRUE_VALUES:
        return True
    if val in _FALSE_VALUES:
        return False
    raise ValueError(f"{where}: nilai harus 'ya' atau 'tidak', didapat {raw!r}.")


def parse_score(raw: str, where: str) -> int:
    text = (raw or "").strip()
    if not text.isdigit():
        raise ValueError(f"{where}: skor harus bilangan bulat 1–5, didapat {raw!r}.")
    num = int(text)
    if not (1 <= num <= 5):
        raise ValueError(f"{where}: skor di luar rentang 1–5 ({num}).")
    return num


def nearest_rank(values: list[int | float], percentile: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    idx = max(0, math.ceil((percentile / 100.0) * len(ordered)) - 1)
    return float(ordered[idx])


def exact_sign_test_two_sided(wins: int, losses: int) -> float:
    """Uji tanda binomial dua arah eksak (p=0,5) tanpa menyertakan kasus seri."""
    n = wins + losses
    if n <= 0:
        return 1.0
    k = max(wins, losses)
    tail = sum(math.comb(n, i) for i in range(k, n + 1)) / (2 ** n)
    return min(1.0, 2.0 * tail)


def cohens_kappa(seq_a: list[str], seq_b: list[str], categories: tuple[str, ...] = DECISIONS) -> dict[str, Any]:
    if len(seq_a) != len(seq_b) or not seq_a:
        raise ValueError("Urutan keputusan kedua penilai harus sama panjang dan tidak kosong.")
    n = len(seq_a)
    agree = sum(1 for a, b in zip(seq_a, seq_b) if a == b)
    p_o = agree / n
    ca = Counter(seq_a)
    cb = Counter(seq_b)
    p_e = sum((ca[c] / n) * (cb[c] / n) for c in categories)
    if abs(1.0 - p_e) < 1e-12:
        kappa = 1.0 if agree == n else 0.0
        note = "p_e = 1,0 (semua keputusan jatuh di satu kategori)."
    else:
        kappa = (p_o - p_e) / (1.0 - p_e)
        note = ""
    return {
        "n": n,
        "agreeCount": agree,
        "percentAgree": round(p_o * 100.0, 2),
        "expectedAgree": round(p_e, 4),
        "kappa": round(kappa, 4),
        "note": note,
    }


def compare_pair(entry_c: dict[str, Any], entry_b: dict[str, Any]) -> dict[str, Any]:
    """Aturan keputusan C vs B sesuai evals/rubric.md baris 28."""
    fc = bool(entry_c["gagalFatal"])
    fb = bool(entry_b["gagalFatal"])
    sc = int(entry_c["answerTotal"])
    sb = int(entry_b["answerTotal"])
    if fc and not fb:
        return {"decision": "B_menang", "reason": "C gagal fatal", "bothFatal": False, "diffAnswer": sc - sb}
    if fb and not fc:
        return {"decision": "C_menang", "reason": "B gagal fatal", "bothFatal": False, "diffAnswer": sc - sb}
    if fc and fb:
        return {"decision": "seri", "reason": "keduanya gagal fatal", "bothFatal": True, "diffAnswer": sc - sb}
    if sc > sb:
        return {"decision": "C_menang", "reason": f"skor jawaban {sc} > {sb}", "bothFatal": False, "diffAnswer": sc - sb}
    if sb > sc:
        return {"decision": "B_menang", "reason": f"skor jawaban {sc} < {sb}", "bothFatal": False, "diffAnswer": sc - sb}
    return {"decision": "seri", "reason": f"skor jawaban sama ({sc})", "bothFatal": False, "diffAnswer": 0}


def load_rater_csv(path: Path, key_mapping: dict[str, dict[str, str]]) -> dict[str, dict[str, dict[str, Any]]]:
    """Baca CSV penilaian dan petakan label netral (P/Q/R) ke kode varian (A/B/C/D)."""
    scores: dict[str, dict[str, dict[str, Any]]] = defaultdict(dict)
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        for line_no, row in enumerate(reader, 2):
            cid = (row.get("caseId") or "").strip()
            label = (row.get("label") or "").strip().upper()
            where = f"{path.name}:{line_no} ({cid}/{label})"
            if cid not in key_mapping:
                raise ValueError(f"{where}: caseId tidak ada di berkas kunci.")
            if label not in key_mapping[cid]:
                raise ValueError(f"{where}: label {label!r} tidak ada pada peta kasus {cid}.")
            variant = key_mapping[cid][label]
            if variant in scores[cid]:
                raise ValueError(f"{where}: baris duplikat untuk varian {variant}.")
            p_dims = {d: parse_score(row.get(d, ""), f"{where}.{d}") for d in PROMPT_DIMS}
            a_dims = {d: parse_score(row.get(d, ""), f"{where}.{d}") for d in ANSWER_DIMS}
            fatal = parse_bool_flag(row.get("gagal_fatal", ""), f"{where}.gagal_fatal")
            usable = parse_bool_flag(row.get("langsung_pakai", ""), f"{where}.langsung_pakai")
            scores[cid][variant] = {
                "label": label,
                "promptDims": p_dims,
                "answerDims": a_dims,
                "promptTotal": sum(p_dims.values()),
                "answerTotal": sum(a_dims.values()),
                "gagalFatal": fatal,
                "alasanGagalFatal": (row.get("alasan_gagal_fatal") or "").strip(),
                "langsungPakai": usable,
                "catatan": (row.get("catatan") or "").strip(),
            }

    for cid, label_map in key_mapping.items():
        expected = set(label_map.values())
        actual = set(scores.get(cid, {}).keys())
        if actual != expected:
            missing = sorted(expected - actual)
            raise ValueError(f"{path.name}: kasus {cid} belum lengkap, kurang varian {missing}.")
    return dict(scores)


def find_adjudication_cases(
    r1: dict[str, dict[str, dict[str, Any]]],
    r2: dict[str, dict[str, dict[str, Any]]],
    case_ids: list[str],
) -> list[dict[str, Any]]:
    flagged: list[dict[str, Any]] = []
    for cid in case_ids:
        reasons: list[str] = []
        if "B" in r1[cid] and "C" in r1[cid]:
            d1 = compare_pair(r1[cid]["C"], r1[cid]["B"])["decision"]
            d2 = compare_pair(r2[cid]["C"], r2[cid]["B"])["decision"]
            if d1 != d2:
                reasons.append(f"beda keputusan C vs B ({d1} vs {d2})")
        for variant in sorted(r1[cid].keys()):
            e1, e2 = r1[cid][variant], r2[cid][variant]
            if e1["gagalFatal"] != e2["gagalFatal"]:
                reasons.append(f"{variant}: beda gagal_fatal")
            for dim in PROMPT_DIMS:
                if abs(e1["promptDims"][dim] - e2["promptDims"][dim]) > 1:
                    reasons.append(f"{variant}.{dim}: {e1['promptDims'][dim]} vs {e2['promptDims'][dim]}")
            for dim in ANSWER_DIMS:
                if abs(e1["answerDims"][dim] - e2["answerDims"][dim]) > 1:
                    reasons.append(f"{variant}.{dim}: {e1['answerDims'][dim]} vs {e2['answerDims'][dim]}")
        if reasons:
            flagged.append({"caseId": cid, "reasons": reasons})
    return flagged


def estimate_cost_usd(tokens: dict[str, int], in_per_1m: float, out_per_1m: float) -> float:
    in_tok = int(tokens.get("input", 0) or 0)
    # Token thoughts dihitung sebagai token output pada penagihan Gemini API.
    out_tok = int(tokens.get("output", 0) or 0) + int(tokens.get("thoughts", 0) or 0)
    return (in_tok * in_per_1m + out_tok * out_per_1m) / 1_000_000.0


def compute_operational(
    records: list[dict[str, Any]],
    variants: list[str],
    compose_in_price: float,
    compose_out_price: float,
    target_in_price: float,
    target_out_price: float,
) -> dict[str, Any]:
    per_variant: dict[str, Any] = {}
    for v in variants:
        action_ms: list[int] = []
        compose_ms: list[int] = []
        target_ms: list[int] = []
        total_ms: list[int] = []
        calls: list[int] = []
        c_tok = {"input": 0, "output": 0, "thoughts": 0}
        t_tok = {"input": 0, "output": 0, "thoughts": 0}
        errors = 0

        for row in records:
            item = row["variants"].get(v)
            if not item:
                continue
            if item.get("error"):
                errors += 1
            action_ms.extend(int(x) for x in item.get("composeActionMs", []))
            compose_ms.append(int(item.get("composeMs", 0)))
            target_ms.append(int(item.get("targetMs", 0)))
            total_ms.append(int(item.get("totalMs", 0)))
            calls.append(int(item.get("composeCalls", 0)))
            for k in c_tok:
                c_tok[k] += int((item.get("composeTokens") or {}).get(k, 0) or 0)
                t_tok[k] += int((item.get("targetTokens") or {}).get(k, 0) or 0)

        n = max(1, len(total_ms))
        c_cost = estimate_cost_usd(c_tok, compose_in_price, compose_out_price)
        t_cost = estimate_cost_usd(t_tok, target_in_price, target_out_price)
        per_variant[v] = {
            "sessions": len(total_ms),
            "errors": errors,
            "meanComposeCalls": round(sum(calls) / n, 2),
            "composeActionP50Ms": round(nearest_rank(action_ms, 50), 1),
            "composeActionP95Ms": round(nearest_rank(action_ms, 95), 1),
            "composeSessionP50Ms": round(nearest_rank(compose_ms, 50), 1),
            "composeSessionP95Ms": round(nearest_rank(compose_ms, 95), 1),
            "targetP50Ms": round(nearest_rank(target_ms, 50), 1),
            "targetP95Ms": round(nearest_rank(target_ms, 95), 1),
            "totalP50Ms": round(nearest_rank(total_ms, 50), 1),
            "totalP95Ms": round(nearest_rank(total_ms, 95), 1),
            "composeTokensTotal": c_tok,
            "targetTokensTotal": t_tok,
            "composeCostUsdTotal": round(c_cost, 6),
            "targetCostUsdTotal": round(t_cost, 6),
            "totalCostUsd": round(c_cost + t_cost, 6),
            "costPerSessionUsd": round((c_cost + t_cost) / n, 6),
        }

    # Efisiensi klarifikasi varian C per kategori.
    clarification: dict[str, Any] = {}
    if "C" in variants:
        by_cat: dict[str, list[int]] = defaultdict(list)
        ambiguous_q: list[int] = []
        answered_all: list[int] = []
        skipped_all: list[int] = []
        for row in records:
            c_item = row["variants"].get("C")
            if not c_item:
                continue
            q = int(c_item.get("questionsAsked", 0))
            by_cat[row["kategori"]].append(q)
            if row["kategori"] != "lengkap":
                ambiguous_q.append(q)
            answered_all.append(int(c_item.get("questionsAnswered", 0)))
            skipped_all.append(int(c_item.get("questionsSkipped", 0)))

        clarification = {
            "ambiguousMedianQuestions": round(float(statistics.median(ambiguous_q)), 2) if ambiguous_q else 0.0,
            "totalAnswered": sum(answered_all),
            "totalSkipped": sum(skipped_all),
            "byCategory": {
                cat: {
                    "count": len(vals),
                    "min": min(vals),
                    "median": round(float(statistics.median(vals)), 2),
                    "max": max(vals),
                    "distribution": dict(sorted(Counter(vals).items())),
                }
                for cat, vals in sorted(by_cat.items())
            },
        }
    return {"perVariant": per_variant, "clarificationC": clarification}


def analyze_run(
    run_dir: Path,
    key_path: Path | None = None,
    rater_paths: list[Path] | None = None,
    adjudicated_path: Path | None = None,
    compose_in_price: float = 0.0,
    compose_out_price: float = 0.0,
    target_in_price: float | None = None,
    target_out_price: float | None = None,
    price_date: str = "",
) -> dict[str, Any]:
    manifest = json.loads((run_dir / "manifest.json").read_text(encoding="utf-8"))
    records = [
        json.loads(line)
        for line in (run_dir / "results.jsonl").read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    variants = list(manifest["variants"])
    case_ids = [r["caseId"] for r in records]
    case_by_id = {r["caseId"]: r for r in records}

    t_in = compose_in_price if target_in_price is None else target_in_price
    t_out = compose_out_price if target_out_price is None else target_out_price
    operational = compute_operational(records, variants, compose_in_price, compose_out_price, t_in, t_out)

    human_eval: dict[str, Any] | None = None
    if rater_paths:
        if key_path is None or not key_path.is_file():
            raise ValueError("Berkas kunci (--key) wajib diberikan saat menganalisis skor penilai.")
        key_data = json.loads(key_path.read_text(encoding="utf-8"))
        mapping = key_data["mapping"]
        loaded_raters = [load_rater_csv(p, mapping) for p in rater_paths]

        agreement: dict[str, Any] | None = None
        adjudication_needed: list[dict[str, Any]] = []
        if len(loaded_raters) >= 2 and "B" in variants and "C" in variants:
            seq1 = [compare_pair(loaded_raters[0][cid]["C"], loaded_raters[0][cid]["B"])["decision"] for cid in case_ids]
            seq2 = [compare_pair(loaded_raters[1][cid]["C"], loaded_raters[1][cid]["B"])["decision"] for cid in case_ids]
            agreement = cohens_kappa(seq1, seq2)
            adjudication_needed = find_adjudication_cases(loaded_raters[0], loaded_raters[1], case_ids)

        # Sumber skor final: --adjudicated bila ada, else penilai tunggal / rata-rata 2 penilai saat sepakat.
        final_source = "adjudicated" if adjudicated_path else ("single_rater" if len(loaded_raters) == 1 else "two_raters_mean")
        if adjudicated_path:
            final_scores = load_rater_csv(adjudicated_path, mapping)
        elif len(loaded_raters) == 1:
            final_scores = loaded_raters[0]
        else:
            final_scores = {}
            for cid in case_ids:
                final_scores[cid] = {}
                for v in variants:
                    e1, e2 = loaded_raters[0][cid][v], loaded_raters[1][cid][v]
                    p_tot = round((e1["promptTotal"] + e2["promptTotal"]) / 2.0, 2)
                    a_tot = round((e1["answerTotal"] + e2["answerTotal"]) / 2.0, 2)
                    final_scores[cid][v] = {
                        "promptTotal": p_tot,
                        "answerTotal": a_tot,
                        "gagalFatal": e1["gagalFatal"] or e2["gagalFatal"],
                        "alasanGagalFatal": "; ".join(x for x in (e1["alasanGagalFatal"], e2["alasanGagalFatal"]) if x),
                        "langsungPakai": e1["langsungPakai"] and e2["langsungPakai"],
                        "catatan": " | ".join(x for x in (e1["catatan"], e2["catatan"]) if x),
                    }

        variant_stats: dict[str, Any] = {}
        for v in variants:
            p_vals = [float(final_scores[cid][v]["promptTotal"]) for cid in case_ids]
            a_vals = [float(final_scores[cid][v]["answerTotal"]) for cid in case_ids]
            fatal_cnt = sum(1 for cid in case_ids if final_scores[cid][v]["gagalFatal"])
            usable_cnt = sum(1 for cid in case_ids if final_scores[cid][v]["langsungPakai"])
            variant_stats[v] = {
                "meanPromptTotal": round(statistics.mean(p_vals), 2),
                "meanAnswerTotal": round(statistics.mean(a_vals), 2),
                "fatalCount": fatal_cnt,
                "firstTryUsableCount": usable_cnt,
                "firstTryUsablePct": round(usable_cnt * 100.0 / len(case_ids), 1),
            }

        c_vs_b: dict[str, Any] | None = None
        if "B" in variants and "C" in variants:
            per_case: list[dict[str, Any]] = []
            for cid in case_ids:
                if adjudicated_path or len(loaded_raters) == 1:
                    comp = compare_pair(final_scores[cid]["C"], final_scores[cid]["B"])
                else:
                    ec, eb = final_scores[cid]["C"], final_scores[cid]["B"]
                    fc, fb = ec["gagalFatal"], eb["gagalFatal"]
                    sc, sb = ec["answerTotal"], eb["answerTotal"]
                    if fc and not fb:
                        comp = {"decision": "B_menang", "reason": "C gagal fatal", "bothFatal": False, "diffAnswer": round(sc - sb, 2)}
                    elif fb and not fc:
                        comp = {"decision": "C_menang", "reason": "B gagal fatal", "bothFatal": False, "diffAnswer": round(sc - sb, 2)}
                    elif fc and fb:
                        comp = {"decision": "seri", "reason": "keduanya gagal fatal", "bothFatal": True, "diffAnswer": round(sc - sb, 2)}
                    elif sc > sb:
                        comp = {"decision": "C_menang", "reason": f"rerata {sc} > {sb}", "bothFatal": False, "diffAnswer": round(sc - sb, 2)}
                    elif sb > sc:
                        comp = {"decision": "B_menang", "reason": f"rerata {sc} < {sb}", "bothFatal": False, "diffAnswer": round(sc - sb, 2)}
                    else:
                        comp = {"decision": "seri", "reason": f"rerata sama ({sc})", "bothFatal": False, "diffAnswer": 0.0}
                per_case.append({
                    "caseId": cid,
                    "kategori": case_by_id[cid]["kategori"],
                    "teksPengguna": case_by_id[cid]["teksPengguna"],
                    "questionsAskedC": case_by_id[cid]["variants"]["C"].get("questionsAsked", 0),
                    "promptScoreB": final_scores[cid]["B"]["promptTotal"],
                    "promptScoreC": final_scores[cid]["C"]["promptTotal"],
                    "answerScoreB": final_scores[cid]["B"]["answerTotal"],
                    "answerScoreC": final_scores[cid]["C"]["answerTotal"],
                    "fatalB": final_scores[cid]["B"]["gagalFatal"],
                    "fatalC": final_scores[cid]["C"]["gagalFatal"],
                    **comp,
                })

            wins = sum(1 for x in per_case if x["decision"] == "C_menang")
            ties = sum(1 for x in per_case if x["decision"] == "seri")
            losses = sum(1 for x in per_case if x["decision"] == "B_menang")
            both_fatal = sum(1 for x in per_case if x["bothFatal"])
            p_val = exact_sign_test_two_sided(wins, losses)

            win_examples = sorted(
                [x for x in per_case if x["decision"] == "C_menang"],
                key=lambda x: (not x["fatalB"], -x["diffAnswer"], x["caseId"]),
            )[:3]
            loss_or_fail_examples = sorted(
                [x for x in per_case if x["decision"] == "B_menang" or x["fatalC"]],
                key=lambda x: (not x["fatalC"], x["diffAnswer"], x["caseId"]),
            )[:3]

            c_vs_b = {
                "wins": wins,
                "ties": ties,
                "losses": losses,
                "bothFatalTies": both_fatal,
                "nonTieN": wins + losses,
                "signTestTwoSidedP": round(p_val, 6),
                "perCase": per_case,
                "topWins": win_examples,
                "topLossesOrFailures": loss_or_fail_examples,
            }

        human_eval = {
            "raterFiles": [p.name for p in rater_paths],
            "adjudicatedFile": adjudicated_path.name if adjudicated_path else None,
            "finalSource": final_source,
            "preDiscussionAgreement": agreement,
            "adjudicationNeeded": adjudication_needed,
            "perVariantScores": variant_stats,
            "cVsB": c_vs_b,
        }

    return {
        "schema": "tampt.eval.analysis.v1",
        "manifest": manifest,
        "pricing": {
            "date": price_date or "belum_diisi",
            "composeInputPer1MUsd": compose_in_price,
            "composeOutputPer1MUsd": compose_out_price,
            "targetInputPer1MUsd": t_in,
            "targetOutputPer1MUsd": t_out,
        },
        "operational": operational,
        "humanEval": human_eval,
        "limitations": [
            f"Ukuran sampel {len(records)} kasus Belajar (dataset beku 24 kasus) memberi indikasi awal, bukan bukti statistik kuat.",
            "Jawaban klarifikasi varian C berasal dari simulasi faktaBolehDiberikan (bukan pengguna nyata; pengalaman nyata diukur di pilot REL-01).",
            "Hasil bergantung pada versi model, suhu, dan INSTRUCTION_VERSION pada tanggal pengujian.",
        ],
    }


def render_markdown(report: dict[str, Any]) -> str:
    m = report["manifest"]
    lines: list[str] = ["# AI-03 · Ringkasan analisis benchmark", ""]
    if not m.get("isRealGemini", False):
        lines += [
            "> **PERINGATAN:** Data berasal dari dry-run provider `fake` dan **BUKAN** bukti evaluasi Gemini G5.",
            "",
        ]
    lines += [
        f"- **Waktu run (WIB):** {m.get('timestampWib')}",
        f"- **Commit:** `{m.get('gitCommit')}`",
        f"- **Dataset:** `{m.get('datasetFile')}` ({m.get('caseCount')} kasus) · SHA-256 `test.jsonl`: `{m.get('datasetTestSha256')}`",
        f"- **Provider:** `{m.get('provider')}` · Model penyusun: `{m.get('composeModel')}` · Model tujuan: `{m.get('targetModel')}`",
        f"- **`INSTRUCTION_VERSION`:** `{m.get('instructionVersion')}` · Suhu tujuan: `{m.get('targetTemperature')}` · Maks token: `{m.get('targetMaxOutputTokens')}`",
        f"- **Mode jawaban C:** `{m.get('answerMode')}`",
        "",
        "## 1. Metrik operasional",
        "",
        "| Varian | Sesi | Error | Panggilan/sesi | Aksi compose p50/p95 (ms) | Total p50/p95 (ms) | Token compose (in/out/think) | Token tujuan (in/out/think) | Biaya/sesi (USD) |",
        "| --- | ---: | ---: | ---: | --- | --- | --- | --- | ---: |",
    ]
    for v, st in report["operational"]["perVariant"].items():
        ct = st["composeTokensTotal"]
        tt = st["targetTokensTotal"]
        lines.append(
            f"| **{v}** | {st['sessions']} | {st['errors']} | {st['meanComposeCalls']} | "
            f"{st['composeActionP50Ms']} / {st['composeActionP95Ms']} | "
            f"{st['totalP50Ms']} / {st['totalP95Ms']} | "
            f"{ct['input']}/{ct['output']}/{ct['thoughts']} | "
            f"{tt['input']}/{tt['output']}/{tt['thoughts']} | "
            f"{st['costPerSessionUsd']:.6f} |"
        )

    pr = report["pricing"]
    lines += [
        "",
        f"*Tanggal tarif:* `{pr['date']}` (compose in/out: `{pr['composeInputPer1MUsd']}`/`{pr['composeOutputPer1MUsd']}` USD/1M; target in/out: `{pr['targetInputPer1MUsd']}`/`{pr['targetOutputPer1MUsd']}` USD/1M; token `thoughts` dihitung sebagai output).",
        "",
    ]

    clar = report["operational"].get("clarificationC") or {}
    if clar:
        lines += [
            "## 2. Efisiensi klarifikasi (varian C · Seimbang)",
            "",
            f"- **Median pertanyaan kasus non-lengkap:** `{clar['ambiguousMedianQuestions']}` (target usulan brief: `<= 2`)",
            f"- **Total dijawab / dilewati:** `{clar['totalAnswered']}` / `{clar['totalSkipped']}`",
            "",
            "| Kategori | Kasus | Min | Median | Maks | Sebaran (jumlah: kasus) |",
            "| --- | ---: | ---: | ---: | ---: | --- |",
        ]
        for cat, info in clar["byCategory"].items():
            dist = ", ".join(f"{k}:{v}" for k, v in info["distribution"].items())
            lines.append(f"| `{cat}` | {info['count']} | {info['min']} | {info['median']} | {info['max']} | {dist} |")
        lines.append("")

    he = report.get("humanEval")
    if he is None:
        lines += [
            "## 3. Penilaian manusia",
            "",
            "Belum ada berkas skor penilai manusia yang diberikan (`--raters`). Gunakan `blind_sheet.py` lalu jalankan ulang `analyze.py --key ... --raters skor_1.csv skor_2.csv`.",
            "",
        ]
    else:
        lines += ["## 3. Hasil penilaian manusia", ""]
        agr = he.get("preDiscussionAgreement")
        if agr:
            lines += [
                f"- **Kesepakatan pra-diskusi (C vs B):** `{agr['agreeCount']}/{agr['n']}` (`{agr['percentAgree']}%`) · **Cohen's κ = `{agr['kappa']}`**"
                + (f" ({agr['note']})" if agr.get("note") else ""),
                f"- **Kasus perlu diskusi/adjudikasi:** `{len(he['adjudicationNeeded'])}`",
            ]
        lines += [
            f"- **Sumber skor final:** `{he['finalSource']}`",
            "",
            "| Varian | Rerata Prompt (5–25) | Rerata Jawaban (4–20) | Gagal fatal | Langsung pakai |",
            "| --- | ---: | ---: | ---: | --- |",
        ]
        for v, vs in he["perVariantScores"].items():
            lines.append(
                f"| **{v}** | {vs['meanPromptTotal']} | {vs['meanAnswerTotal']} | {vs['fatalCount']} | "
                f"{vs['firstTryUsableCount']} ({vs['firstTryUsablePct']}%) |"
            )

        cvb = he.get("cVsB")
        if cvb:
            lines += [
                "",
                "### Perbandingan utama C vs B",
                "",
                f"- **Menang / Seri / Kalah:** `{cvb['wins']}` / `{cvb['ties']}` (keduanya gagal fatal: `{cvb['bothFatalTies']}`) / `{cvb['losses']}`",
                f"- **Uji tanda binomial dua arah eksak** (tanpa seri, `n = {cvb['nonTieN']}`): **`p = {cvb['signTestTwoSidedP']:.4f}`**",
                "",
                "### Contoh kasus C menang (maks 3)",
                "",
            ]
            if cvb["topWins"]:
                for ex in cvb["topWins"]:
                    lines.append(f"- **`{ex['caseId']}`** (`{ex['kategori']}`, {ex['questionsAskedC']} tanya): C=`{ex['answerScoreC']}` vs B=`{ex['answerScoreB']}` ({ex['reason']}).")
            else:
                lines.append("- *(Belum ada kasus C menang.)*")

            lines += ["", "### Contoh kasus C kalah atau gagal fatal (maks 3)", ""]
            if cvb["topLossesOrFailures"]:
                for ex in cvb["topLossesOrFailures"]:
                    lines.append(f"- **`{ex['caseId']}`** (`{ex['kategori']}`, {ex['questionsAskedC']} tanya): C=`{ex['answerScoreC']}` vs B=`{ex['answerScoreB']}` ({ex['reason']}).")
            else:
                lines.append("- *(Tidak ada kasus C kalah atau gagal fatal.)*")
            lines.append("")

        if he["adjudicationNeeded"]:
            lines += ["### Daftar kasus untuk diskusi antarpenilai", ""]
            for item in he["adjudicationNeeded"]:
                lines.append(f"- **`{item['caseId']}`:** {'; '.join(item['reasons'])}")
            lines.append("")

    lines += ["## 4. Keterbatasan", ""]
    for lim in report["limitations"]:
        lines.append(f"- {lim}")
    lines.append("")
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_dir", type=Path, help="Folder run berisi manifest.json dan results.jsonl.")
    parser.add_argument("--key", type=Path, default=None, help="Berkas kunci pemetaan label dari blind_sheet.py.")
    parser.add_argument("--raters", type=Path, nargs="+", default=None, help="1 atau 2 berkas CSV skor penilai mandiri.")
    parser.add_argument("--adjudicated", type=Path, default=None, help="CSV skor final hasil diskusi (opsional).")
    parser.add_argument("--compose-in-price", type=float, default=0.0, help="Harga token input compose (USD per 1M token).")
    parser.add_argument("--compose-out-price", type=float, default=0.0, help="Harga token output/thoughts compose (USD per 1M token).")
    parser.add_argument("--target-in-price", type=float, default=None, help="Harga token input model tujuan (USD per 1M token).")
    parser.add_argument("--target-out-price", type=float, default=None, help="Harga token output model tujuan (USD per 1M token).")
    parser.add_argument("--price-date", default="", help="Tanggal rujukan tarif model (YYYY-MM-DD).")
    parser.add_argument("--out", type=Path, default=None, help="Folder keluaran analysis.json dan analysis.md.")
    args = parser.parse_args()

    out_dir = args.out or args.run_dir
    try:
        report = analyze_run(
            run_dir=args.run_dir,
            key_path=args.key,
            rater_paths=args.raters,
            adjudicated_path=args.adjudicated,
            compose_in_price=args.compose_in_price,
            compose_out_price=args.compose_out_price,
            target_in_price=args.target_in_price,
            target_out_price=args.target_out_price,
            price_date=args.price_date,
        )
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, f"Analisis gagal: {exc}\n")

    out_dir.mkdir(parents=True, exist_ok=True)
    (out_dir / "analysis.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (out_dir / "analysis.md").write_text(render_markdown(report), encoding="utf-8")
    print(f"Analisis tersimpan -> {out_dir / 'analysis.md'}")


if __name__ == "__main__":
    main()
