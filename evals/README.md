# Evaluasi AI Tampt

Paket AI-01 memisahkan data untuk penyetelan instruksi, benchmark Belajar, dan verifikasi alur aplikasi. Semua masukan, konteks, dan data contoh bersifat sintetis.

| Berkas | Isi dan penggunaan |
| --- | --- |
| `dataset/dev.jsonl` | 6 kasus pengembangan. Pakai untuk menyetel instruksi dan mencoba alat evaluasi. |
| `dataset/test.jsonl` | 24 kasus Belajar untuk benchmark A/B/C. Beku sejak 5 Desember 2026 WIB. |
| `dataset/functional.jsonl` | 12 fixture QA untuk empat tujuan efektif × tiga kedalaman. FX-LB, FX-WB, dan FX-CB juga dijalankan dengan tujuan Otomatis untuk menguji routing. |
| `rubric.md` | Rubrik prompt dan jawaban, jangkar skor 1/3/5, serta aturan gagal fatal. |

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

## Status evaluasi

AI-01 menyiapkan dan memvalidasi dataset serta rubrik. Smoke Gemini tercatat di AI-02. Benchmark, penilaian manusia, dan hasil G5 tercatat di AI-03.
