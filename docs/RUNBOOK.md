# Runbook Instalasi, Operasional & Verifikasi G7 · Tampt

Panduan ini mencakup instalasi dari nol, eksekusi tes, build Android debug/release, pemecahan masalah umum, SOP operasional (`OPS-02`), slot keputusan fitur P1, dan lembar uji serah terima **G7**.

---

## Bagian A · Instalasi, Tes & Build dari Nol (`OPS-01`)

### 1. Prasyarat toolchain (versi terverifikasi)

- **Git** (pastikan LF terjaga untuk `evals/dataset/test.jsonl`, SHA-256 `740016ec3e70b14efed4c5f1acdf38fe4c5871afd61a6e2b8ee2786d5039c06f`)
- **Python `3.13`** (venv di Windows wajib pada jalur **tanpa karakter `;`** — mitigasi **F-17**)
- **Flutter `3.50.1` / Dart `3.14.0`** (dipin di [mobile/.fvmrc](../mobile/.fvmrc))
- **JDK `17`** (`17.0.21.1+2` — hindari JDK 25 untuk Gradle Android saat ini)
- **Android SDK `36`** + `platform-tools` (`adb`)

### 2. Clone & siapkan backend (Windows PowerShell 5.1)

> Jika jalur folder lokal mengandung karakter `;`, buat *directory junction* pada jalur bersih (**F-17**):  
> `cmd /c mklink /J D:\src\tampt-repo "<path-ke-Tampt>"`

```powershell
git clone https://github.com/Nand-o/Tampt.git D:\src\tampt-repo
python -m venv D:\src\tampt-venv
& D:\src\tampt-venv\Scripts\pip.exe install -r D:\src\tampt-repo\backend\requirements.txt
```

*(Pada Linux/macOS, gunakan `python3 -m venv .venv`, `.venv/bin/pip install -r backend/requirements.txt`, dan `.venv/bin/uvicorn`.)*

### 3. Jalankan backend lokal

- **Mode `fake` (offline, tanpa biaya, deterministik — disarankan untuk demo & QA):**
  ```powershell
  Set-Location D:\src\tampt-repo\backend
  $env:TAMPT_PROVIDER = 'fake'
  & D:\src\tampt-venv\Scripts\uvicorn.exe app.main:app --host 127.0.0.1 --port 8000
  ```
- **Mode `gemini` (API nyata, wajib data sintetis saat uji tier gratis):**
  1. Salin `backend/.env.example` menjadi `backend/.env` *(sudah ter-`.gitignore`, **jangan pernah di-commit**)*.
  2. Isi `TAMPT_PROVIDER=gemini`, `GEMINI_API_KEY=<kunci-anda>`, dan `GEMINI_MODEL=gemini-3.5-flash` *(atau `gemini-3.5-flash-lite` / `gemini-3.1-flash-lite` bila tidak `503`)*.
  3. Jalankan `uvicorn` seperti di atas.
- **Cek kesehatan server:**
  ```powershell
  Invoke-WebRequest http://127.0.0.1:8000/healthz
  # Harapan: HTTP 200 {"status":"ok"}
  ```

### 4. Jalankan seluruh tes otomatis

```powershell
# Backend (112 tes pada origin/main 9080fac)
Set-Location D:\src\tampt-repo\backend
$env:TAMPT_PROVIDER = 'fake'
& D:\src\tampt-venv\Scripts\pytest.exe -q

# Dataset & harness evaluasi (12+3 fixture & 9 tes harness)
Set-Location D:\src\tampt-repo
& D:\src\tampt-venv\Scripts\python.exe evals\validate_dataset.py --fake
& D:\src\tampt-venv\Scripts\pytest.exe -q evals\test_harness.py

# Flutter (0 isu analyze & 172 tes unit/widget)
Set-Location D:\src\tampt-repo\mobile
flutter pub get
flutter analyze
flutter test --exclude-tags preview
```

### 5. Build APK debug & pasang ke Android

```powershell
Set-Location D:\src\tampt-repo\mobile
# Mitigasi cache Kotlin Windows (F-18)
Set-Item -LiteralPath 'Env:ORG_GRADLE_PROJECT_kotlin.incremental' -Value 'false'
# Samakan drive PUB_CACHE dengan repo bila muncul error lintas drive Kotlin

# HP fisik arm64 via USB + adb reverse:
adb reverse tcp:8000 tcp:8000
flutter build apk --debug --target-platform android-arm64 --dart-define=TAMPT_API_URL=http://127.0.0.1:8000
adb install -r build\app\outputs\flutter-apk\app-debug.apk
```

Untuk **emulator `x86_64`**, ganti `--target-platform android-x64` dan `--dart-define=TAMPT_API_URL=http://10.0.2.2:8000`.

### 6. Build APK / AAB release bertanda tangan (`REL-02` / G6)

> **Catatan:** pada Jalur Kampus saat ini, rilis final **G6** sementara ditunda (`REL-PAUSE`). Prosedur & guard Gradle berikut sudah terverifikasi pada build uji `REL-02`.

1. Buat *upload keystore* **sekali** di luar repo (simpan cadangan offline + *password manager* tim):
   ```powershell
   keytool -genkey -v -keystore $env:USERPROFILE\tampt-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias tampt
   ```
2. Isi `mobile/android/key.properties` *(ter-`.gitignore`)* atau arahkan `TAMPT_SIGNING_PROPERTIES` ke berkas *properties* di luar repo (format lengkap di [mobile/README.md](../mobile/README.md#build-android-release)).
3. Naikkan versi di `mobile/pubspec.yaml` (angka setelah `+` wajib naik).
4. Bangun dengan URL **HTTPS** valid serta URL privasi & email dukungan resmi (`DEC-07`):
   ```powershell
   flutter build apk --release `
     --dart-define=TAMPT_API_URL=https://<host-backend-tim> `
     --dart-define=TAMPT_PRIVACY_URL=https://<halaman-privasi-tim> `
     --dart-define=TAMPT_SUPPORT_EMAIL=<email-kelompok>
   Get-FileHash build\app\outputs\flutter-apk\app-release.apk -Algorithm SHA256
   ```

### 7. Masalah umum & solusinya

| Gejala | Penyebab | Solusi |
| --- | --- | --- |
| `venv` / Gradle gagal di Windows (`;` pada path) | **F-17** — karakter `;` pada nama folder | Buat *junction* `D:\src\tampt-repo` dan `venv` pada jalur tanpa `;`. |
| Build Kotlin *incremental* / error lintas drive | **F-18** — cache Kotlin Windows / `PUB_CACHE` beda drive | Set `ORG_GRADLE_PROJECT_kotlin.incremental=false` dan samakan drive `PUB_CACHE`. |
| Gradle gagal dengan `JAVA_HOME` JDK 25 | Versi Java global terlalu baru | Arahkan `JAVA_HOME` ke JDK 17 (`17.0.21.1+2`). |
| `503 MODEL_UNAVAILABLE` pada `gemini-3.1-flash-lite` | Lonjakan *high demand* server Google | Alihkan ke `GEMINI_MODEL=gemini-3.5-flash` (atau `fake` untuk demo offline). |
| `502 MODEL_INVALID_OUTPUT` dengan `thoughts` tinggi | **F-25** — token *thinking* menghabiskan `max_output_tokens=2048` | Sudah ditutup di `main` (`b1ba815` / PR #27: default `4096` + `ThinkingLevel.LOW` pada `gemini-3*`). |
| `ERR-TIMEOUT` mengembalikan `503` (bukan `504`) | **F-26** — Gemini API v1 menolak `X-Server-Timeout < 10` | Sudah ditutup di `main` (`b1ba815` / PR #27: *clamp* header server ke `10` dtk, timeout klien tetap sesuai `GEMINI_TIMEOUT_SECONDS`). |
| `502 MODEL_INVALID_OUTPUT` (`unresolved[].field` kapital) | **F-28** — model ringan mengembalikan `field` huruf besar | Sudah ditutup di `main` (`9080fac` / PR #28: normalisasi `.strip().lower()` di `backend/app/rules.py`). |
| `adb reverse` tetap tersambung saat Mode pesawat | Terowongan USB tidak diputus oleh Mode pesawat | Cabut kabel USB bersamaan dengan Mode pesawat saat uji offline. |
| `ERR-02` batas kuota saat latihan `fake` berulang | Penghitung *in-memory* mencapai `24/install` atau `120/global` | Restart `uvicorn` (`Ctrl+C` lalu jalankan ulang). |

---

## Bagian B · Operasional & Pembagian PJ (`OPS-02`)

### 1. Matriks Penanggung Jawab *(ISI TIM — belum ditetapkan final)*

| Area tanggung jawab | PJ Utama | PJ Cadangan | Catatan akses |
| --- | --- | --- | --- |
| **Repo GitHub & peninjauan PR** | _isi nama_ | _isi nama_ | Peninjau per PR **bukan** pembuat PR; tanpa *push* langsung ke `main`. |
| **Backend & lingkungan (`uvicorn`/Cloud Run)** | _isi nama_ | _isi nama_ | Mengelola `.env` / Secret Manager & `/healthz`. |
| **Kunci API Gemini & pantau biaya** | _isi nama_ | _isi nama_ | Rotasi segera bila curiga bocor; pantau kuota Google AI Studio. |
| **Tindak lanjut laporan keluaran (`REP-01..04`)** | _isi nama_ | _isi nama_ | Memeriksa `TAMPT_REPORTS_PATH` (`reports.jsonl`) berkala. |
| **QA perangkat & rilis APK (`G6`)** | Ernando Febrian *(QA-04)* | _isi nama_ | Simpan cadangan keystore `tampt-upload.jks` offline di 2 tempat. |
| **Data, evaluasi AI & pilot (`G5`/`REL-01`)** | _isi nama_ | _isi nama_ | Menjaga hash beku `test.jsonl` & mengoordinasi 2 penilai independen. |

### 2. Prosedur operasional standar (SOP)

1. **Memeriksa error & estimasi biaya:**
   - Pantau log `tampt.api` (`request`, `code`, `provider`, `model`, `instr`, `turns`, `depth`, `ms`, `tokens`). Isi *prompt* tidak pernah dicatat di log.
   - Hitung estimasi biaya = `(input × harga_in + (output + thoughts) × harga_out) / 1.000.000` sesuai tarif Google AI Studio tanggal berjalan (`thoughts` dihitung sebagai token keluaran pada Gemini 3.x).
2. **Mengubah kuota harian (per hari UTC):**
   - Ubah `TAMPT_DAILY_LIMIT_GLOBAL` (bawaan `120`) dan `TAMPT_DAILY_LIMIT_INSTALL` (bawaan `24`) di `backend/.env`, lalu *restart* backend.
3. **Mematikan generasi AI secara darurat (*kill switch*):**
   - Set **`TAMPT_GENERATION_ENABLED=false`** di `backend/.env` lalu *restart* backend.
   - Dampak terverifikasi (`MVP-04`): `/v1/compose` mengembalikan `503 GENERATION_DISABLED`, sementara **Riwayat**, edit, salin, dan hapus lokal di perangkat tetap berjalan.
4. **Menangani laporan masuk (`reports.jsonl`):**
   - Baca berkas `TAMPT_REPORTS_PATH` (`reportId`, `clientReportId`, `reason`, `outputKind`, `outputRef`, `snippet` opsional). Hapus cuplikan berkala sesuai kebijakan privasi resmi tim (`DEC-07`).
5. **Rotasi kunci API & rilis ulang:**
   - Bila kunci bocor: *revoke* di Google AI Studio → buat kunci baru → perbarui `backend/.env` / Secret Manager → *restart* backend (**tidak perlu** build ulang APK karena kunci hanya ada di backend).
   - Bila aplikasi diperbarui: branch dari `main` → PR + *review* + CI hijau → naikkan `versionCode` di `mobile/pubspec.yaml` → QA-05 → build release dengan keystore sama → publikasikan tag + SHA-256.

---

## Bagian C · Slot Keputusan P1 Pasca-Pilot (`OPS-02`)

> **Status: MENUNGGU PILOT `REL-01`.** Pilih **paling banyak satu** fitur P1 setelah pilot selesai (atau `NONE` bila waktu tidak mencukupi).

| Opsi | Fitur | Ringkasan lingkup & syarat tes | Keputusan |
| --- | --- | --- | --- |
| **`P1-01`** | **Share masuk** | Intent filter `ACTION_SEND text/plain` → teks masuk ke *composer* `HOM-01`, **tanpa kirim otomatis**, konfirmasi bila menimpa draf aktif. | `[ ] Pilih` |
| **`P1-02`** | **Pakai ulang hasil** | Dari Riwayat, *"Pakai sebagai draf baru"* menyalin `initialInput` ke sesi baru; hasil lama tetap utuh. | `[ ] Pilih` |
| **`NONE`** | **Fokus stabilisasi P0** | Tunda seluruh P1 ke pasca-penilaian. | `[ ] Pilih` |

---

## Bagian D · Lembar Verifikasi Gerbang G7 *(Kosong — Isi Anggota Non-Pembuat Build)*

**Kriteria G7:** satu anggota tim yang **bukan** pembuat build berhasil meng-clone repo, menjalankan tes, membangun APK, dan memutar demo hanya dengan mengikuti [README.md](../README.md) dan runbook ini, lalu mencatat waktunya.

| Hal | Isi |
| --- | --- |
| **Nama penguji G7** *(bukan pembuat build)* | _isi_ |
| **Tanggal & OS laptop** | _isi_ |
| **Commit yang di-clone** | _isi_ |
| **Langkah lulus?** | `[ ] Clone` · `[ ] Tes backend` · `[ ] Tes Flutter` · `[ ] Build APK debug` · `[ ] Putar demo lokal` |
| **Total waktu dibutuhkan (menit)** | _isi_ |
| **Kendala dokumentasi yang ditemukan** | _isi_ |
