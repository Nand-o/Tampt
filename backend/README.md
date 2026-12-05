# Tampt Backend

Layanan FastAPI yang memilih satu pertanyaan klarifikasi atau menyusun prompt, sesuai kontrak di Project Brief bagian 6.

## Menjalankan

```bash
cd backend
python3 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env          # isi bila memakai Gemini
.venv/bin/uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

`TAMPT_PROVIDER=fake` (bawaan) berjalan tanpa internet dan tanpa biaya. Untuk Gemini, set `TAMPT_PROVIDER=gemini` dan isi `GEMINI_API_KEY` dari Google AI Studio. Gunakan data sintetis saat memakai tier gratis.

Dari emulator Android, backend lokal dapat diakses di `http://10.0.2.2:8000`. Dari HP fisik di Wi-Fi yang sama, gunakan IP laptop, misalnya `http://192.168.1.10:8000`.

## Pengujian

```bash
.venv/bin/pytest -q
```

## Endpoint

| Metode | Path | Kegunaan |
| --- | --- | --- |
| GET | `/healthz` | Pemeriksaan proses tanpa memanggil model |
| POST | `/v1/compose` | Pertanyaan berikutnya atau hasil prompt |
| POST | `/v1/reports` | Laporan keluaran AI, disimpan ke `TAMPT_REPORTS_PATH` |

Header wajib: `X-Install-Id` (ID instalasi acak, 8–64 karakter). Bila `TAMPT_APP_KEY` diisi, aplikasi juga harus mengirim `X-Tampt-Key`.

`POST /v1/reports` mewajibkan UUID `clientReportId`. Klien membuat satu UUID per laporan dan mempertahankannya saat kirim ulang. Server mengembalikan `reportId` pertama dengan HTTP 200 saat UUID yang sama diterima lagi. Penyimpanan JSONL memakai satu proses backend lokal dan membaca kembali ID tersimpan setelah proses dimulai ulang. [Contoh payload laporan](../contracts/reports.json)

## Aturan yang diterapkan server

- Batas pertanyaan: `quick` 1, `balanced` 3, `deep` 5. Riwayat hingga 5 turn tetap diterima walau kedalaman diturunkan.
- Saat `intent=finalize` atau jumlah turn mencapai batas, model dibatasi ke skema hasil dan respons yang berhasil selalu `result`.
- ID pertanyaan dibuat server (`q1`, `q2`, ...). Field yang sudah ditanyakan tidak diterbitkan ulang.
- Hasil divalidasi: `ready` wajib tanpa `unresolved`, `needs_input` wajib punya isian, setiap `[[ISIAN]]` harus ada di prompt dan unik, maksimal 3 `refinements`, tanpa pagar kode yang membungkus seluruh prompt.
- Kuota per hari UTC dicadangkan sebelum memanggil model, sehingga panggilan yang gagal ikut terhitung.
- Log hanya mencatat request ID, kode hasil, model, versi instruksi, latensi, dan token. Isi prompt tidak dicatat.

## Kontrak HTTP

Contoh request dan respons yang diuji oleh backend dan Flutter ada di [fixture compose](../contracts/compose.json) dan [fixture laporan](../contracts/reports.json). Pemetaan HTTP ke kategori Flutter, judul layar, dan timeout tercatat di [kontrak kesalahan](../contracts/errors.md).

## Skenario uji fake provider

Tambahkan kata kunci ke input awal: `#fake-timeout`, `#fake-blocked`, `#fake-broken`, `#fake-unavail`, atau `#fake-always-ask` (terus bertanya sampai batas mode).

Untuk WF-T07, tambahkan `#fake-slow` ke ide sintetis. Provider `fake` menunggu 8 detik sebelum menjawab, sehingga penguji dapat memutus jaringan atau menutup aplikasi saat permintaan berjalan. Saat sesi dibuka lagi dan dicoba ulang, respons mengikuti alur biasa setelah jeda yang sama.
