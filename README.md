# Tampt · Susun Prompt AI

**Tampt** (*TataPrompt*) adalah aplikasi Android berbahasa Indonesia (**Flutter + FastAPI + Gemini API**) yang membantu mahasiswa (18+) mengubah ide singkat menjadi *prompt* AI yang terstruktur, jujur terhadap bahan yang belum ada (`[[ISIAN]]`), dan siap disalin atau dibagikan melalui **klarifikasi adaptif** — hanya bertanya bila konteks penentu masih hilang (`Cepat ≤1`, `Seimbang ≤3`, `Mendalam ≤5`, dan **0 pertanyaan** jika permintaan sudah lengkap).

> **Proyek Akhir Mobile Computing (3 SKS) · Kelompok 8 · Ilmu Komputer, FMIPA Universitas Negeri Jakarta**  
> Dosen pengampu: Ari Hendarno, S.Pd., M.Kom. · Keterkaitan: SDG 9 (*Industry, Innovation, and Infrastructure*)  
> Anggota: Ernando Febrian (`1313624021`) · Candra Afriansyah (`1313624023`) · Nandana Ammar Triabimanyu (`1313624030`) · Sukarno Adi Prasetyo (`1313624010`)

---

## Arsitektur singkat

Aplikasi memisahkan data pribadi pengguna secara lokal di perangkat (tanpa akun) dari pengelolaan kunci API, validasi kontrak, dan kuota harian di server. Klien **Flutter** menyimpan sesi, *turn* klarifikasi, draf autosave, dan riwayat di **SQLite lokal v2** (`tampt.db`) serta preferensi tema/notifikasi di `SharedPreferences`. Layanan **FastAPI** mengeksekusi penyusunan *prompt* pada *thread pool*, memvalidasi keluaran terstruktur melalui `rules.py`, menerapkan kuota harian UTC serta penyimpanan laporan idempoten (`reports.jsonl`), dan mendukung dua *provider*: **`FakeProvider`** (offline, deterministik, biaya `$0`) serta **`GeminiProvider`** (`google-genai` JSON terstruktur).

```mermaid
flowchart LR
  User["Pengguna Android (18+)"] --> App["Flutter 3.50.1\nSessionController + MOT-05"]
  App --> DB["SQLite v2\n(sessions, turns)"]
  App --> Prefs["SharedPreferences\n(tema, notice, draf)"]
  App -->|"HTTP debug / HTTPS release"| API["FastAPI (Python 3.13)\n/healthz · /v1/compose · /v1/reports"]
  API --> Rules["rules.py + Kuota UTC\n+ ReportStore JSONL"]
  API --> Fake["FakeProvider (offline)"]
  API --> Gemini["GeminiProvider (Gemini API)"]
```

Rincian endpoint, variabel lingkungan, dan skema tabel ada di [docs/ARCHITECTURE_AND_SCHEMA.md](docs/ARCHITECTURE_AND_SCHEMA.md).

---

## Menjalankan lokal (≤10 perintah · Windows PowerShell 5.1)

Mode bawaan memakai **`TAMPT_PROVIDER=fake`** (tanpa internet dan tanpa kunci API). Jika jalur folder proyek mengandung karakter `;` di Windows, buat *junction* di jalur bersih terlebih dahulu (lihat [docs/RUNBOOK.md](docs/RUNBOOK.md#7-masalah-umum--solusinya)).

```powershell
# 1. Clone repo & siapkan virtual environment Python (jalur tanpa ';')
git clone https://github.com/Nand-o/Tampt.git D:\src\tampt-repo
python -m venv D:\src\tampt-venv
& D:\src\tampt-venv\Scripts\pip.exe install -r D:\src\tampt-repo\backend\requirements.txt

# 2. Jalankan backend FastAPI lokal (terminal 1)
Set-Location D:\src\tampt-repo\backend
$env:TAMPT_PROVIDER = 'fake'
& D:\src\tampt-venv\Scripts\uvicorn.exe app.main:app --host 127.0.0.1 --port 8000

# 3. Jalankan aplikasi Flutter di emulator Android (terminal 2)
Set-Location D:\src\tampt-repo\mobile
flutter pub get
flutter run --dart-define=TAMPT_API_URL=http://10.0.2.2:8000
```

- Untuk **HP fisik via USB**: jalankan `adb reverse tcp:8000 tcp:8000` dan gunakan `--dart-define=TAMPT_API_URL=http://127.0.0.1:8000`.
- Untuk **Gemini API nyata**: salin `backend/.env.example` ke `backend/.env` (*jangan pernah di-commit*), set `TAMPT_PROVIDER=gemini`, `GEMINI_API_KEY=<kunci>`, dan `GEMINI_MODEL=gemini-3.5-flash`. Gunakan **data sintetis** saat pengujian.

---

## Versi toolchain terverifikasi

| Komponen | Versi | Catatan |
| --- | --- | --- |
| **Flutter / Dart** | `3.50.1` / `3.14.0` | Dipin di [mobile/.fvmrc](mobile/.fvmrc) & dipakai CI |
| **Python** | `3.13` | Venv wajib pada jalur tanpa `;` di Windows (`F-17`) |
| **JDK** | `17` (`17.0.21.1+2`) | Hindari JDK 25 untuk Gradle Android |
| **Android SDK** | `minSdk 24` · `targetSdk 36` | APK debug & release terverifikasi |
| **Versi aplikasi** | `0.1.0+1` | Lihat [mobile/pubspec.yaml](mobile/pubspec.yaml) |

---

## Tata letak repositori

| Jalur | Isi |
| --- | --- |
| [backend/](backend/) | Layanan FastAPI (`/healthz`, `/v1/compose`, `/v1/reports`), `rules.py`, kuota, laporan JSONL, `FakeProvider`, `GeminiProvider`, dan `112` tes `pytest`. |
| [mobile/](mobile/) | Aplikasi Android Flutter (token R2 Light/Dark, *Titik Susun* `MOT-05`, SQLite v2, `HOM`/`CFG`/`DATA`/`SYS`/`CL`/`REV`/`RES`/`HIS`/`SET`/`REP`/`ERR`), `172` tes unit/widget + `20` pratinjau UI. |
| [contracts/](contracts/) | Fixture HTTP bersama ([compose.json](contracts/compose.json), [reports.json](contracts/reports.json)) dan pemetaan kesalahan ([errors.md](contracts/errors.md)). |
| [evals/](evals/) | Dataset beku Belajar (`6` dev, `24` test `SHA-256 740016ec…06f`, `12+3` fixture), rubrik jangkar `1/3/5`, serta harness `AI-02`/`AI-03` (`9` tes). |
| [docs/](docs/) | Dokumentasi serah terima: [RUNBOOK.md](docs/RUNBOOK.md), [QA.md](docs/QA.md), dan [ARCHITECTURE_AND_SCHEMA.md](docs/ARCHITECTURE_AND_SCHEMA.md). |
| [.github/workflows/ci.yml](.github/workflows/ci.yml) | CI GitHub Actions untuk job `backend` dan `mobile`. |

---

## Fitur MVP & ringkasan status

- **Fitur inti:** empat tujuan (`Belajar`, `Menulis`, `Coding`, `Otomatis`), tiga kedalaman (`Cepat`/`Seimbang`/`Mendalam`), `0` pertanyaan untuk permintaan lengkap, opsi + catatan bebas (batas `3.000` / `600` *code point*), `Lewati`, `Buat sekarang`, revisi jawaban (`REV-01..04`), sorotan isian `[[...]]`, edit verbatim dengan autosave `500 ms`, salin & bagikan, riwayat lokal luring, laporan keluaran idempoten 6 alasan (`REP-01..04`), pemberitahuan data (`DATA-01`), tema Terang/Gelap/Sistem, aksesibilitas TalkBack, dan animasi *Titik Susun* (`MOT-05`).
- **Status gerbang (per 8 Desember 2026, `origin/main` `9080fac`):**
  - **Lulus / Tertutup:** `G0`, `G1`, `G2`, `G3a`, **`G4a` (`5/5 ★` uji HP fisik `realme narzo 20 Pro`, termasuk TalkBack)**, **audit Figma `DSN-01` (`9/9` alur P0 Light & Dark)**, **`AI-02` smoke Gemini nyata (`4/4`)**, dan **CI `main` hijau**.
  - **Berjalan / Belum final:** **`G5`** (eksekusi benchmark `AI-03` `22/24` kasus / `70/72` varian valid selesai; 2 CSV penilai mandiri `72/72` lengkap, menunggu adjudikasi buta & `analyze.py`), **`REL-01`** (pilot 6–10 mahasiswa 18+ non-tim belum dijalankan), **`G6`** (APK release sementara ditunda / `REL-PAUSE`), dan **`G7`** (uji ulang clone/tes/build/demo oleh anggota non-pembuat build).

Lihat [docs/QA.md](docs/QA.md) untuk matriks `WF-T01..10`, riwayat CI, dan daftar temuan lengkap.
