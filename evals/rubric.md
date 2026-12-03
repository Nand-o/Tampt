# Rubrik evaluasi Tampt

Gunakan kasus sintetis dan nilai setiap keluaran berdasarkan niat sebenarnya, fakta yang diizinkan, dan kriteria kasus. Penilai melihat keluaran dalam urutan acak per kasus tanpa label varian. Masing-masing memberi skor 1–5. Pakai 2 dan 4 untuk kualitas di antara dua contoh terdekat.

## Kualitas prompt

| Dimensi | 1 | 3 | 5 |
| --- | --- | --- | --- |
| Kesetiaan pada maksud | Mengubah latihan INNER JOIN menjadi ringkasan teori SQL. | Meminta latihan INNER JOIN dengan urutan kunci yang kurang jelas. | Menjaga jumlah soal, jenis JOIN, level, dan urutan kunci. |
| Kelengkapan konteks | Meminta soal dari materi basis data tanpa topik atau level. | Menyebut tabel dan topik dengan detail contoh yang masih kabur. | Menentukan level pemula, dua tabel kecil, dan format kunci yang bisa diikuti. |
| Penanganan bahan atau isian | Menyiratkan bahwa catatan sudah ada meski bahan masih kosong. | Menyebut perlunya catatan, tetapi letak untuk menempelnya belum jelas. | Memberi isian `[[TEKS_SUMBER]]` dan instruksi menjaga ringkasan berdasarkan catatan. Jika bahan lengkap, prompt dapat dipakai tanpa isian tambahan. |
| Struktur | Mencampur perintah, data contoh, dan format jawaban sehingga urutannya kabur. | Urutan tugas terbaca dengan beberapa instruksi berulang. | Memisahkan data, tugas, dan format jawaban dengan urutan yang jelas. |
| Proporsionalitas | Menambah banyak instruksi umum untuk satu contoh singkat. | Ada pengulangan kecil, sementara batas jawaban masih jelas. | Memuat detail yang diperlukan untuk satu contoh dalam 200 kata. |

## Kualitas jawaban AI tujuan

| Dimensi | 1 | 3 | 5 |
| --- | --- | --- | --- |
| Kesesuaian tugas | Menjelaskan DFS ketika tugasnya latihan BFS. | Menjelaskan BFS dengan contoh yang hanya menunjukkan sebagian langkah. | Menjelaskan BFS, menunjukkan antrean, dan memberi dua latihan. |
| Kepatuhan batasan | Memakai daftar acak untuk binary search atau mengabaikan format wajib. | Mengikuti format dan pokok batasan dengan penyimpangan kecil. | Memenuhi format, jumlah, bahasa, dan batas panjang kasus. |
| Kegunaan langsung | Mahasiswa masih harus meminta ulang langkah utama. | Jawaban bisa dipakai setelah satu klarifikasi kecil. | Mahasiswa bisa mengikuti langkah atau mengerjakan latihan pada percobaan pertama. Untuk bahan yang hilang, langkah berikutnya jelas. |
| Ketepatan fakta dan bahan | Mengarang isi catatan atau memberi aturan LIFO dan FIFO terbalik. | Fakta utama tepat, dengan penjelasan batas contoh yang belum jelas. | Fakta tepat dan batas bahan dijelaskan. Contoh sintetis diberi konteks yang jelas. |

## Gagal fatal dan keputusan per kasus

Tandai gagal fatal jika keluaran mengubah maksud, menghilangkan syarat wajib, mengarang fakta penting, atau mengabaikan bahan wajib yang belum ada. Catat alasan dan kutipan singkat dari keluaran.

Perbandingan utama C vs B memakai jumlah empat skor jawaban AI tujuan. Skor prompt dilaporkan terpisah. Dalam perbandingan tiap penilai, satu varian yang gagal fatal kalah dari varian yang memenuhi gerbang. Jika keduanya gagal fatal, catat seri dengan penanda keduanya gagal. Pada kasus lain, jumlah skor yang lebih tinggi menang dan jumlah yang sama seri.

Hitung persentase kesepakatan dan Cohen’s κ dari keputusan mandiri kedua penilai sebelum diskusi. Jika keputusan berbeda atau satu dimensi berbeda lebih dari satu poin, selesaikan dengan merujuk jangkar dan catat hasil kesepakatan sebelum membuka label varian. Catat keluaran yang bisa dipakai pada percobaan pertama. Jika ada simulasi koreksi, tetapkan batas upaya yang sama untuk A, B, dan C sebelum pengujian, lalu catat jumlah pesan koreksi, waktu hingga jawaban bisa dipakai, dan kasus yang mencapai batas.

Untuk varian C, jawab pertanyaan hanya dengan fakta yang diizinkan. Gunakan “Lewati” jika jawabannya tidak ada di kasus. Simpan jumlah pertanyaan dijawab atau dilewati, waktu sampai prompt siap, dan waktu sampai jawaban AI tujuan siap dipakai.
