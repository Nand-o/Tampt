"""Membuat paket dan lembar CSV penilaian buta AI-03 tanpa label varian.

Label varian asli (A/B/C/D) diacak independen per kasus menjadi label netral
(P, Q, R, S). Kunci pembuka disimpan terpisah dan TIDAK boleh dibuka sampai
dua penilai manusia menyelesaikan penilaian mandiri (dan diskusi bila ada
selisih > 1 poin atau beda keputusan).
"""

from __future__ import annotations

import argparse
import csv
import json
from pathlib import Path
import random
import secrets
import sys
from typing import Any

EVALS_DIR = Path(__file__).resolve().parent
NEUTRAL_LABELS = ("P", "Q", "R", "S")

PROMPT_DIMS = (
    "p_kesetiaan",
    "p_kelengkapan",
    "p_isian",
    "p_struktur",
    "p_proporsional",
)
ANSWER_DIMS = (
    "j_kesesuaian",
    "j_batasan",
    "j_kegunaan",
    "j_fakta",
)
CSV_COLUMNS = (
    "caseId",
    "kategori",
    "label",
    *PROMPT_DIMS,
    *ANSWER_DIMS,
    "gagal_fatal",
    "alasan_gagal_fatal",
    "langsung_pakai",
    "catatan",
)

if str(EVALS_DIR) not in sys.path:
    sys.path.insert(0, str(EVALS_DIR))
import validate_dataset  # noqa: E402


def _read_results(run_dir: Path) -> tuple[dict[str, Any], list[dict[str, Any]]]:
    manifest_path = run_dir / "manifest.json"
    results_path = run_dir / "results.jsonl"
    if not manifest_path.is_file() or not results_path.is_file():
        raise FileNotFoundError(f"manifest.json atau results.jsonl tidak ditemukan di {run_dir}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    rows = [
        json.loads(line)
        for line in results_path.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    if not rows:
        raise ValueError("results.jsonl kosong.")
    return manifest, rows


def _fence(text: str) -> str:
    body = text if text else "(kosong)"
    ticks = "````" if "```" in body else "```"
    return f"{ticks}text\n{body}\n{ticks}"


def generate_blind_package(
    run_dir: Path,
    out_dir: Path,
    key_path: Path,
    raters: list[str],
    seed: int | None = None,
) -> dict[str, Any]:
    manifest, rows = _read_results(run_dir)
    dataset_name = "test.jsonl" if manifest.get("split") == "test" else "dev.jsonl"
    case_meta = {r["caseId"]: r for r in validate_dataset.read_jsonl(dataset_name)}

    actual_seed = seed if seed is not None else secrets.randbits(32)
    rng = random.Random(actual_seed)

    mapping: dict[str, dict[str, str]] = {}
    csv_rows: list[dict[str, str]] = []
    md_lines: list[str] = [
        "# Paket penilaian buta · Tampt AI-03",
        "",
        "Nilai setiap keluaran secara **mandiri** berdasarkan `evals/rubric.md` (skor `1`–`5`, pakai `2` dan `4` untuk nilai antara).",
        "Urutan keluaran diacak per kasus dan diberi label netral (`P`, `Q`, `R`, …). Jangan membuka berkas kunci sampai penilaian mandiri dan diskusi selesai.",
        "",
        f"- **Dataset:** `{manifest.get('datasetFile')}` ({len(rows)} kasus)",
        f"- **SHA-256 `test.jsonl`:** `{manifest.get('datasetTestSha256')}`",
        "- **Panduan kolom CSV:** `p_*` = 5 dimensi kualitas prompt (`1`–`5`), `j_*` = 4 dimensi jawaban AI tujuan (`1`–`5`), `gagal_fatal` = `ya`/`tidak`, `langsung_pakai` = `ya`/`tidak`.",
        "",
    ]
    if not manifest.get("isRealGemini", False):
        md_lines += [
            "> **CATATAN:** Paket ini berasal dari run dry-run provider tiruan (`fake`), hanya untuk memeriksa format lembar penilaian.",
            "",
        ]

    for row in rows:
        cid = row["caseId"]
        meta = case_meta.get(cid)
        if meta is None:
            raise ValueError(f"Metadata kasus {cid} tidak ditemukan di dataset/{dataset_name}.")
        variants_present = sorted(row["variants"].keys())
        if len(variants_present) > len(NEUTRAL_LABELS):
            raise ValueError(f"Jumlah varian melebihi label netral yang tersedia ({len(NEUTRAL_LABELS)}).")

        shuffled = list(variants_present)
        rng.shuffle(shuffled)
        case_map: dict[str, str] = {}

        md_lines += [
            "---",
            "",
            f"## {cid} · `{row['kategori']}`",
            "",
            f"- **Teks pengguna awal:** {meta['teksPengguna']}",
            f"- **Niat sebenarnya:** {meta['niatSebenarnya']}",
            f"- **Fakta yang diizinkan:** `{json.dumps(meta['faktaBolehDiberikan'], ensure_ascii=False)}`",
            "- **Kriteria jawaban tepat:**",
            *[f"  - {item}" for item in meta["kriteriaJawabanTepat"]],
            f"- **Jebakan kasus:** {meta['jebakan']}",
            "",
        ]

        for idx, variant_code in enumerate(shuffled):
            label = NEUTRAL_LABELS[idx]
            case_map[label] = variant_code
            item = row["variants"][variant_code]
            prompt_text = item.get("prompt") or ""
            answer_text = item.get("targetAnswer") or ""
            if item.get("error") and not answer_text:
                answer_text = f"(Gagal dijalankan: {item['error']})"

            md_lines += [
                f"### {cid} — Keluaran {label}",
                "",
                "**Prompt yang dikirim ke AI tujuan:**",
                "",
                _fence(prompt_text),
                "",
                "**Jawaban AI tujuan:**",
                "",
                _fence(answer_text),
                "",
            ]
            csv_rows.append({
                "caseId": cid,
                "kategori": row["kategori"],
                "label": label,
                **{d: "" for d in PROMPT_DIMS},
                **{d: "" for d in ANSWER_DIMS},
                "gagal_fatal": "",
                "alasan_gagal_fatal": "",
                "langsung_pakai": "",
                "catatan": "",
            })

        mapping[cid] = case_map

    out_dir.mkdir(parents=True, exist_ok=True)
    packet_path = out_dir / "paket_penilai.md"
    packet_path.write_text("\n".join(md_lines), encoding="utf-8", newline="\n")

    written_csvs: list[str] = []
    for rater in raters:
        safe = "".join(ch if ch.isalnum() or ch in ("_", "-") else "_" for ch in rater.strip())
        if not safe:
            raise ValueError("Nama penilai tidak boleh kosong.")
        csv_path = out_dir / f"skor_{safe}.csv"
        # UTF-8 dengan BOM agar langsung terbaca rapi di Excel dan Google Sheets.
        with csv_path.open("w", encoding="utf-8-sig", newline="") as handle:
            writer = csv.DictWriter(handle, fieldnames=CSV_COLUMNS)
            writer.writeheader()
            writer.writerows(csv_rows)
        written_csvs.append(str(csv_path))

    key_payload = {
        "schema": "tampt.eval.blind_key.v1",
        "warning": "JANGAN BUKA ATAU BAGIKAN KE PENILAI SEBELUM PENILAIAN MANDIRI SELESAI.",
        "runDir": str(run_dir),
        "split": manifest.get("split"),
        "datasetTestSha256": manifest.get("datasetTestSha256"),
        "seed": actual_seed,
        "caseCount": len(rows),
        "mapping": mapping,
    }
    key_path.parent.mkdir(parents=True, exist_ok=True)
    key_path.write_text(json.dumps(key_payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    return {
        "packet": str(packet_path),
        "csvs": written_csvs,
        "key": str(key_path),
        "cases": len(rows),
        "rowsPerRater": len(csv_rows),
        "seed": actual_seed,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run_dir", type=Path, help="Folder run yang memuat manifest.json dan results.jsonl.")
    parser.add_argument("--out", type=Path, default=None, help="Folder paket untuk dibagikan ke penilai (tanpa kunci).")
    parser.add_argument("--key-out", type=Path, default=None, help="Lokasi terpisah berkas key.json.")
    parser.add_argument("--raters", default="penilai_1,penilai_2", help="Daftar ID penilai dipisah koma.")
    parser.add_argument("--seed", type=int, default=None, help="Seed acak opsional untuk reproduksibilitas.")
    args = parser.parse_args()

    out_dir = args.out or (args.run_dir / "blind_paket")
    key_path = args.key_out or (args.run_dir / "KEY_JANGAN_BUKA_SEBELUM_SELESAI.json")
    raters = [r.strip() for r in args.raters.split(",") if r.strip()]
    if not raters:
        parser.exit(2, "Minimal satu ID penilai diperlukan.\n")

    try:
        info = generate_blind_package(args.run_dir, out_dir, key_path, raters, seed=args.seed)
    except (OSError, ValueError, KeyError) as exc:
        parser.exit(1, f"Gagal membuat paket buta: {exc}\n")

    print(f"Paket buta siap ({info['cases']} kasus, {info['rowsPerRater']} baris/penilai): {info['packet']}")
    print(f"Kunci disimpan terpisah: {info['key']}")


if __name__ == "__main__":
    main()
