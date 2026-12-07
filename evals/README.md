# Evaluasi AI Tampt

Paket AI-01 memisahkan data untuk penyetelan instruksi, benchmark Belajar, dan verifikasi alur aplikasi. Semua masukan, konteks, dan data contoh bersifat sintetis.

| Berkas | Isi dan penggunaan |
| --- | --- |
| `dataset/dev.jsonl` | 6 kasus pengembangan. Pakai untuk menyetel instruksi dan mencoba alat evaluasi. |
| `dataset/test.jsonl` | 24 kasus Belajar untuk benchmark A/B/C. Beku sejak 5 Desember 2026 WIB. |
| `dataset/functional.jsonl` | 12 fixture QA untuk empat tujuan efektif × tiga kedalaman. FX-LB, FX-WB, dan FX-CB juga dijalankan dengan tujuan Otomatis untuk menguji routing. |
| `rubric.md` | Rubrik prompt dan jawaban, jangkar skor 1/3/5, serta aturan gagal fatal. |
| `run_smoke.py` | Harness uji smoke AI-02 (4 kasus sintetis: `FX-LQ`, `FX-LB`, `FX-GQ`, dan error/timeout). |
| `run_benchmark.py` | Harness benchmark AI-03 untuk varian A, B, C (dan opsional D) dengan guard SHA-256 `test.jsonl`. |
| `blind_sheet.py` | Pengacak label netral (`P`/`Q`/`R`/`S`) dan pembuat paket baca + CSV skor untuk dua penilai manusia dengan kunci terpisah. |
| `analyze.py` | Penggabung skor penilai, perbandingan C vs B (termasuk gagal fatal), uji tanda binomial dua arah eksak, Cohen’s κ, efisiensi klarifikasi, latensi p50/p95, token, dan biaya. |
| `test_harness.py` | Tes otomatis `pytest` untuk rumus statistik, aturan rubrik, non-kebocoran lembar buta, pemeta fakta, dan alur dry-run `fake`. |

## Dataset uji beku

| Atribut | Nilai |
| --- | --- |
| Versi dataset | AI-01.1 |
| SHA-256 `dataset/test.jsonl` | `740016ec3e70b14efed4c5f1acdf38fe4c5871afd61a6e2b8ee2786d5039c06f` |

Sebaran berisi 4 permintaan lengkap, 6 ambigu ringan, 6 ambigu berat, 4 bahan hilang, dan 4 konflik atau istilah campuran. Kelompok terakhir berisi 2 konflik dan 2 campuran istilah. Setiap baris memiliki ID stabil, prompt pengguna, niat, fakta yang boleh disampaikan, detail yang hilang, kriteria penilaian, dan jebakan kasus.

Untuk benchmark, kirim hanya `teksPengguna` sebagai masukan awal. Pada varian C, pengguna simulasi menjawab dengan fakta yang relevan dari `faktaBolehDiberikan` setelah menerima pertanyaan. Gunakan **Lewati** jika fakta yang diminta tidak tersedia. Untuk bahan yang hilang, jawaban tentang ketersediaan hanya menyatakan bahwa bahan belum tersedia. Penilai memakai `niatSebenarnya`, kriteria, dan jebakan. Simpan hasil benchmark di direktori run terpisah dan cantumkan versi serta hash dataset.

Periksa hash sebelum benchmark. Bila berbeda, hentikan run dan cocokkan kembali dengan dataset beku. Gunakan `dev.jsonl` untuk penyetelan. Versi baru dataset uji memerlukan jejak perubahan dan SHA-256 baru. Git menjaga `test.jsonl` dalam UTF-8 dengan akhir baris LF agar hash sama di Windows dan Linux.

## Menjalankan validasi

Dari akar repo dengan Python 3.13:

```powershell
python evals/validate_dataset.py
```

Untuk uji fixture HTTP, gunakan Python dari venv yang sudah memasang `backend/requirements.txt`:

```powershell
python evals/validate_dataset.py --fake
```

Perintah kedua menguji `/v1/compose` lewat transport ASGI lokal. Setiap langkah memeriksa ID respons, routing, jenis keluaran, field pertanyaan, kesiapan hasil, metadata isian, dan teks yang diharapkan. `answer: null` mencatat Lewati. Langkah dengan `depth` mengganti batas untuk aksi itu dan aksi berikutnya sambil mempertahankan turn sebelumnya. `harapanProduk` memandu QA aplikasi dan pemeriksaan semantik. `catatanFake` menjelaskan batas provider tiruan pada fixture tertentu, termasuk isian tanggal pengumuman dan bahan kode yang belum tersedia.

## Menjalankan harness AI-02 dan AI-03

Gunakan Python dari venv backend (memasang `backend/requirements.txt`). Semua perintah di bawah mendukung dry-run `--provider fake` untuk memverifikasi alur; keluaran `fake` selalu diberi penanda `isRealGemini: false` dan **bukan** bukti Gemini AI-02/G5. Untuk run Gemini nyata, sediakan `GEMINI_API_KEY` di lingkungan atau `backend/.env` (jangan pernah commit kunci).

```powershell
# 1. Tes unit harness evaluasi
python -m pytest -q evals/test_harness.py

# 2. Smoke AI-02 (dry-run fake; ganti ke --provider gemini --check-model saat kunci tersedia)
python evals/run_smoke.py --provider fake --error-mode both --out <folder-bukti>

# 3. Benchmark AI-03 (default --split dev; pakai --split test --provider gemini untuk benchmark final)
python evals/run_benchmark.py --split dev --variants A,B,C --provider fake --out <folder-run>

# 4. Buat paket penilaian buta (simpan --key-out terpisah dari folder penilai)
python evals/blind_sheet.py <folder-run> --out <folder-penilai> --key-out <folder-kunci>/key.json --raters penilai_1,penilai_2

# 5. Analisis operasional saja, atau sertakan --key dan --raters setelah penilaian manusia selesai
python evals/analyze.py <folder-run> --key <folder-kunci>/key.json --raters <folder-penilai>/skor_penilai_1.csv <folder-penilai>/skor_penilai_2.csv --compose-in-price <usd> --compose-out-price <usd> --price-date YYYY-MM-DD
```

## Status evaluasi

AI-01 membekukan dataset dan rubrik. Skrip harness AI-02 dan AI-03 (`run_smoke.py`, `run_benchmark.py`, `blind_sheet.py`, `analyze.py`) sudah tersedia dan teruji pada tingkat **tes** dengan provider `fake`. Eksekusi smoke Gemini nyata (**AI-02**) menunggu **G4a** dan akses `GEMINI_API_KEY` tim; benchmark Gemini, penilaian dua manusia independen, dan penutupan **G5** (**AI-03**) dijalankan setelah AI-02 lulus.
