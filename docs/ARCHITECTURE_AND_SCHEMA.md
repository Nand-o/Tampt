# Arsitektur, Kontrak HTTP & Skema Penyimpanan Lokal · Tampt

Dokumen ini merangkum antarmuka layanan backend (`Tampt/backend/`) dan skema penyimpanan lokal perangkat (`Tampt/mobile/`) sesuai kode pada `origin/main` **`9080fac`**.

---

## 1. Endpoint HTTP Backend (`FastAPI · app/main.py`)

| Metode | Path | Header wajib | Kegunaan |
| --- | --- | --- | --- |
| `GET` | `/healthz` | — | Pemeriksaan kesiapan proses (`{"status":"ok"}`) tanpa memanggil model. |
| `POST` | `/v1/compose` | `X-Install-Id` (`8`–`64` karakter) *(+ `X-Tampt-Key` bila `TAMPT_APP_KEY` diset)* | Mengembalikan satu pertanyaan klarifikasi (`question`) atau hasil *prompt* terstruktur (`result`). Dieksekusi via `run_in_threadpool`. |
| `POST` | `/v1/reports` | `X-Install-Id` *(+ `X-Tampt-Key` bila diset)* | Menyimpan laporan keluaran AI secara idempoten berdasarkan UUID `clientReportId` ke berkas JSONL (`TAMPT_REPORTS_PATH`). |

### Berkas kontrak bersama (`contracts/`)

- [contracts/compose.json](../contracts/compose.json) — contoh payload *request* & *response* `/v1/compose` (pertanyaan, hasil, dan error) yang diuji silang oleh backend dan Flutter.
- [contracts/reports.json](../contracts/reports.json) — contoh payload laporan keluaran `POST /v1/reports` (6 alasan: selaras dengan `REP-01` termasuk `personal_info`).
- [contracts/errors.md](../contracts/errors.md) — pemetaan kode error server & klien (`INVALID_INPUT`, `CONTENT_BLOCKED`, `PAYLOAD_TOO_LARGE`, `APP_CHECK_REQUIRED`, `RATE_LIMITED`, `GENERATION_DISABLED`, `MODEL_INVALID_OUTPUT`, `MODEL_UNAVAILABLE`, `MODEL_TIMEOUT`, `OFFLINE`, `CLIENT_TIMEOUT`, `BAD_RESPONSE`) ke HTTP status, `ApiFailureKind`, dan judul layar Flutter.

### Variabel lingkungan backend (`backend/app/config.py`)

| Variabel | Bawaan | Keterangan |
| --- | --- | --- |
| `TAMPT_PROVIDER` | `fake` | `fake` (tiruan offline) atau `gemini` (Gemini Developer API). |
| `GEMINI_API_KEY` | *(kosong)* | Wajib saat `TAMPT_PROVIDER=gemini`. Simpan di `backend/.env` (*ter-`.gitignore`*). |
| `GEMINI_MODEL` | `gemini-3.1-flash-lite` | Model Gemini aktif (teruji: `gemini-3.5-flash` & `gemini-3.5-flash-lite`). |
| `GEMINI_TIMEOUT_SECONDS` | `25` | Timeout klien *request* Gemini (header server di-*clamp* min. `10` dtk; klien Flutter `30` dtk). |
| `GEMINI_MAX_OUTPUT_TOKENS` | `4096` | Batas maksimum token keluaran + *thoughts* (`F-25`). |
| `GEMINI_THINKING_LEVEL` | *(kosong)* | Kosong memakai default `LOW` pada keluarga `gemini-3*` (`F-25`). |
| `TAMPT_APP_KEY` | *(kosong)* | Kunci bersama opsional (`X-Tampt-Key`). |
| `TAMPT_DAILY_LIMIT_GLOBAL` | `120` | Batas panggilan global per hari UTC (*in-memory*). |
| `TAMPT_DAILY_LIMIT_INSTALL` | `24` | Batas panggilan per `X-Install-Id` per hari UTC (*in-memory*). |
| `TAMPT_REPORTS_PATH` | `data/reports.jsonl` | Jalur penyimpanan laporan JSON Lines (tahan *restart* pada 1 proses). |
| `TAMPT_GENERATION_ENABLED` | `true` | *Kill switch* darurat; `false` menolak `/v1/compose` dengan `503 GENERATION_DISABLED`. |

---

## 2. Skema SQLite Lokal v2 (`tampt.db` · `mobile/lib/data/db/tampt_database.dart`)

Seluruh sesi, *turn* klarifikasi, dan hasil *prompt* hanya disimpan di perangkat (`PRAGMA foreign_keys = ON`).

### Tabel `sessions`

| Kolom | Tipe & constraint | Keterangan |
| --- | --- | --- |
| `id` | `TEXT PRIMARY KEY` | UUID sesi lokal. |
| `initial_input` | `TEXT NOT NULL` | Ide awal pengguna (maks. `3.000` *code point*). |
| `purpose` | `TEXT NOT NULL` | Tujuan pilihan pengguna (`auto`, `learn`, `write`, `code`). |
| `purpose_resolved` | `TEXT` | Tujuan aktual hasil resolusi server (termasuk fallback umum). |
| `depth` | `TEXT NOT NULL` | Kedalaman klarifikasi (`quick`, `balanced`, `deep`). |
| `status` | `TEXT NOT NULL` | Status siklus sesi lokal (draf, klarifikasi, hasil, tertunda, dll.). |
| `revision` | `INTEGER NOT NULL DEFAULT 0` | Nomor revisi cabang untuk menolak respons terlambat dari cabang lama (`F-07`). |
| `pending_question` | `TEXT` | JSON pertanyaan aktif (`CL-01`) bila sedang menunggu jawaban. |
| `draft_answer` | `TEXT` | JSON draf jawaban yang belum dikirim (autosave lokal). |
| `pending_action` | `TEXT` | Aksi tertunda untuk pemulihan `ERR-01` / `ERR-05` pasca putus jaringan atau *force-stop*. |
| `generated_result` | `TEXT` | JSON hasil *prompt* asli dari AI (dipakai untuk pemulihan & cuplikan laporan opt-in). |
| `edited_prompt` | `TEXT` | Teks *prompt* suntingan pengguna (*verbatim*, autosave `500 ms`). |
| `created_at` | `INTEGER NOT NULL` | Waktu buat (epoch ms). |
| `updated_at` | `INTEGER NOT NULL` | Waktu ubah terakhir (epoch ms). Diindeks oleh `idx_sessions_updated (updated_at DESC)`. |
| `last_report_id` | `TEXT` | *(Ditambahkan pada migrasi v1 → v2)* Nomor laporan terakhir dari server untuk sesi ini. |

### Tabel `turns`

| Kolom | Tipe & constraint | Keterangan |
| --- | --- | --- |
| `session_id` | `TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE` | Relasi ke `sessions.id` (hapus kaskade). |
| `position` | `INTEGER NOT NULL` | Urutan *turn* (`PRIMARY KEY (session_id, position)`). |
| `question_id` | `TEXT NOT NULL` | ID pertanyaan dari server (`q1`, `q2`, ...). |
| `field` | `TEXT NOT NULL` | Nama *field* yang diklarifikasi (huruf kecil `^[a-z0-9_]+$`). |
| `question` | `TEXT NOT NULL` | Teks pertanyaan klarifikasi. |
| `options` | `TEXT` | JSON daftar opsi jawaban dari server. |
| `answer` | `TEXT` | Jawaban gabungan pengguna (maks. `600` *code point*) bila dijawab. |
| `outcome` | `TEXT NOT NULL` | Status *turn* (mis. dijawab / dilewati). |

### Riwayat migrasi

- **v0 → v1:** membuat tabel `sessions` (14 kolom), tabel `turns`, dan indeks `idx_sessions_updated`.
- **v1 → v2 (`MVP-02`):** `ALTER TABLE sessions ADD COLUMN last_report_id TEXT` (terverifikasi pada emulator menjaga hash seluruh kolom data lama tetap identik).

---

## 3. Kunci `SharedPreferences` (`mobile/lib/data/settings_store.dart`)

| Kunci | Tipe | Keterangan |
| --- | --- | --- |
| `install_id` | `String` | UUID v4 acak per instalasi (dikirim pada header `X-Install-Id`). |
| `notice_version` | `int` | Versi pemberitahuan data `DATA-01` yang telah disetujui (`currentNoticeVersion = 1`). |
| `theme_mode` | `String` | `light`, `dark`, atau `system` (`DEC-04`). |
| `home_purpose` | `String` | Pilihan bawaan tujuan di Beranda (`HOM-01`). |
| `home_depth` | `String` | Pilihan bawaan kedalaman di Beranda (`HOM-01`). |
| `home_draft` | `String` | Draf ide awal Beranda yang tersimpan otomatis (`WF-T08`). |
