# Ringkasan QA, CI & Temuan · Tampt

- **Diperbarui:** 8 Desember 2026 WIB
- **Basis kode terintegrasi (`origin/main`):** `9080face2d8ee79e02d70fe6640e90025457b3a3` (`9080fac`, setelah PR [#27](https://github.com/Nand-o/Tampt/pull/27) & [#28](https://github.com/Nand-o/Tampt/pull/28))
- **Tingkat bukti:** `kode` · `tes` · `emulator` · `perangkat` · `API Gemini nyata` *(seluruh data uji sintetis)*

---

## 1. Status gerbang (`G0`–`G7`)

| Gerbang | Kriteria singkat | Status | Tingkat bukti |
| --- | --- | --- | --- |
| **G0** | Toolchain pulih, tes jalan, smoke emulator Light/Dark | **Lulus** | tes + emulator |
| **G1** | Regresi stabilisasi `F-04..F-07` lulus | **Lulus** | tes + emulator |
| **G2** | `UC-01..12` berjalan di build lokal (`fake`) | **Lulus** | tes + emulator |
| **G3a** | Backend lokal stabil, konkurensi & laporan idempoten | **Lulus** | tes |
| **G3b** | Staging HTTPS *(opsional Jalur Kampus)* | Dilewati *(default Kampus)* | — |
| **G4a** | Matriks `WF-T01..10` + `5/5 ★` pada HP fisik (`fake`) | **Lulus / Tertutup** *(7 Des 2026 · 19:32 WIB)* | tes + emulator + **perangkat** |
| **G5** | Smoke Gemini + benchmark `24` kasus + 2 penilai manusia | **Berjalan** *(AI-02 `4/4` lulus; AI-03 `gemini-3.5-flash-lite` selesai `22/24` / `70/72` OK; 2 CSV penilai mandiri `72/72` × 2 lengkap, menunggu adjudikasi buta & `analyze.py`)* | tes + API Gemini nyata |
| **G4b** | QA kandidat rilis (`QA-05`) pasca-pilot | **Belum** | — |
| **G6** | APK release bertanda tangan terpasang di HP fisik + smoke | **Ditunda sementara (`REL-PAUSE`)** | — |
| **G7** | Anggota non-pembuat build mengulang clone/tes/build/demo | **Belum** | — |

---

## 2. Matriks penerimaan workflow (`WF-T01..10`)

- **Emulator:** `Tampt_Pixel7_API36` (Pixel 7, Android 16 / API 36, `1080×2400`, APK debug `android-x64` commit `3510164`, `139.203.284` B, SHA-256 `0903E9713A32AD2387BA9479AFE3FEA8607E6605C2C78AC726139CCA95D1EB7D`).
- **Perangkat fisik (`G4a`):** `realme narzo 20 Pro` (`RMX2163`, Android 12 / API 31, `arm64-v8a`, APK debug commit `0362103`, `119.198.744` B, SHA-256 `AA1CE83AE22D5D55116122412FBB33F49D37DDB7350B6203554C8917C6857287`, penguji: Ernando Febrian, `TAMPT_PROVIDER=fake` via `adb reverse`).

| ID | Skenario | Commit | Tingkat bukti | Status |
| --- | --- | --- | --- | --- |
| `WF-T01` | Prompt lengkap → `0` pertanyaan (`Cepat`/`Seimbang`/`Mendalam`) | `cfd6d2e` | tes + emulator | **Lulus** |
| `WF-T02` | `#fake-always-ask` berhenti tepat di `1`/`3`/`5` pertanyaan | `cfd6d2e` | tes + emulator | **Lulus** |
| `WF-T03` | Turun `Mendalam → Cepat` & naik tanpa request | `cfd6d2e` | tes + emulator | **Lulus** |
| `WF-T04` | `Lewati`, batas `600`/`601` *code point*, `Buat sekarang` | `cfd6d2e` | tes + emulator | **Lulus** |
| `WF-T05` | Revisi jawaban `REV-01/02/04` (batal, simpan, cabang baru) | `3510164` | tes + emulator | **Lulus** |
| **`WF-T06` ★** | Edit emoji/`\n`/spasi ganda/`[[TEKS_SUMBER]]` → salin lintas app + autosave `HOME` + batal share sheet | `0362103` | tes + **perangkat** | **Lulus** |
| **`WF-T07` ★** | `#fake-slow`: Mode pesawat (`ERR-01`) + *swipe kill* Recent Apps (`ERR-05`) → `Coba lagi` tanpa duplikat | `0362103` | tes + **perangkat** | **Lulus** |
| `WF-T08` | Hapus satu & hapus semua (termasuk draf Beranda) + force-stop | `cfd6d2e` | tes + emulator | **Lulus** |
| `WF-T09` | Laporan pertanyaan & hasil, dengan/tanpa cuplikan, offline → retry idempoten | `3510164` | tes + emulator | **Lulus** |
| `WF-T10` | `DATA-01` notice, `Nanti saja` jaga draf, `SET-04` salin offline | `cfd6d2e` | tes + emulator | **Lulus** |
| **`TALKBACK-CORE` ★** | `HOM-01 → CL-01 → RES-01 → Salin prompt` manual penuh tanpa melihat layar (TTS `ind-IDN`) | `0362103` | tes + **perangkat** | **Lulus** |

---

## 3. Cakupan tes otomatis & CI GitHub Actions

- **Backend (`pytest`):** **`112 passed`** (`TAMPT_PROVIDER=fake`)
- **Evaluasi (`evals/`):** **`9 passed`** (`evals/test_harness.py`) + **`12` fixture & `3` variasi Otomatis** (`evals/validate_dataset.py --fake`)
- **Flutter:** `flutter analyze` **`0` isu** · `flutter test --exclude-tags preview` **`172 passed`** · pratinjau visual **`20 passed`**

| Event / PR | Commit | Job `backend` | Job `mobile` | Run GitHub Actions |
| --- | --- | --- | --- | --- |
| PR #23 (`MVP-01..05` + `QA-04`) | `6f88d60` | Lulus | Lulus | [`47774743990`](https://github.com/Nand-o/Tampt/actions/runs/47774743990) |
| PR #24 (`AI-01` dataset beku) | `85bbe90` | Lulus | Lulus | [`47774754493`](https://github.com/Nand-o/Tampt/actions/runs/47774754493) |
| PR #26 (`AI-02/03` harness) | `b6e3980` | Lulus | Lulus | [`47775463195`](https://github.com/Nand-o/Tampt/actions/runs/47775463195) |
| Push `main` (terintegrasi) | `0362103` | Lulus | Lulus | [`47775844759`](https://github.com/Nand-o/Tampt/actions/runs/47775844759) |
| PR #27 (`F-25`, `F-26` · merged `CanLikez`) | `b1bea28` → `b1ba815` | Lulus | Lulus | [`47829673339`](https://github.com/Nand-o/Tampt/actions/runs/47829673339) |
| PR #28 (`F-28` · merged `makairon92`) | `96fe5a0` → **`9080fac`** | **Lulus** | **Lulus** | [`47989902932`](https://github.com/Nand-o/Tampt/actions/runs/47989902932) |

---

## 4. Ringkasan temuan utama (`F-01`–`F-28`)

### Tertutup di `main` / desain

- **`F-01`–`F-09`:** pemulihan toolchain, *thread pool* compose (`/healthz` `1,4 ms` saat provider sibuk `2 dtk`), validasi respons & ID sesi, batas *code point* (`DEC-06`), hapus riwayat/draf bersih, laporan JSONL idempoten, 6 alasan selaras (`DEC-05`).
- **`F-12`–`F-14` (`REL-02`):** izin *cleartext* HTTP hanya di debug; Gradle `preReleaseBuild` menolak *signing* kosong & URL non-HTTPS.
- **`F-16` (`DSN-01`):** `9/9` alur P0 Figma (`FLOW-01`–`09`) **lulus + diklik** pada Light & Dark (`86` frame, `135` reaksi/halaman; 2 cacat *wiring* `FLOW-07` diperbaiki & lulus `12/12` uji klik ulang 8 Des 2026).
- **`F-17`–`F-24`:** mitigasi jalur `;` & cache Kotlin Windows, overflow penghitung Beranda, *lifecycle* `TextEditingController` (`_editIdea`), IME overflow layar `360×640`, kontras status bar Rimba, skala teks `2,0×`, dan hasil langsung tampil frame 1 (`MOT-05`).
- **`F-25` & `F-26` (PR [#27](https://github.com/Nand-o/Tampt/pull/27), `b1ba815`):** `GEMINI_MAX_OUTPUT_TOKENS` default `4096` + `ThinkingLevel.LOW` untuk `gemini-3*`, serta *clamp* `X-Server-Timeout ≥ 10` dtk (smoke Gemini `AI-02` lulus **`4/4`** pada `gemini-3.5-flash`).
- **`F-28` (PR [#28](https://github.com/Nand-o/Tampt/pull/28), `9080fac`):** normalisasi `.strip().lower()` pada `question.field` dan `unresolved[].field` di `backend/app/rules.py` (`10/12` varian `AI-03` pulih → **`70/72` = `97,2%`**; sisa `2/72` adalah penolakan *guardrail* nyata `rules.py`).

### Terbuka / catatan minor

| ID | Tingkat | Status | Keterangan |
| --- | --- | --- | --- |
| `F-10`, `F-11` | Sedang | Terbuka | Penyimpanan kuota/laporan masih *single-process* lokal (memadai untuk Jalur Kampus). |
| `F-15` (`DEC-07`) | Blocker G6 | Kode selesai, nilai tim kosong | Placeholder uji debug & `"Belum tersedia"` di release lulus; URL privasi & email resmi tim belum diisi. |
| `F-27` | Minor | Terbuka | `429 RESOURCE_EXHAUSTED` upstream Gemini saat ini dipetakan ke `503 MODEL_UNAVAILABLE` bukan `429 RATE_LIMITED`. |
| *A11y minor* | Minor | Dicatat | Tooltip Flutter pada beberapa ikon aksi memancarkan pasangan node `View`+`Button` di `uiautomator`. |
