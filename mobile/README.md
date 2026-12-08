# Tampt Mobile (Flutter)

Aplikasi Android Tampt, dibangun dari desain Figma **Tampt — Susun Prompt AI (Revisi 2)**.

## Menjalankan

Butuh Flutter stable 3.50+ dan Android SDK 36. Jalankan backend terlebih dahulu (lihat `../backend/README.md`).

```bash
cd mobile
flutter pub get
flutter run --dart-define=TAMPT_API_URL=http://10.0.2.2:8000
```

- Emulator Android: `10.0.2.2` adalah alamat laptop (bawaan).
- HP fisik: gunakan IP laptop di Wi-Fi yang sama, misalnya `--dart-define=TAMPT_API_URL=http://192.168.1.10:8000`.
- Untuk demo lokal, jalankan backend dengan provider `fake`. Kunci Gemini dikelola di lingkungan backend.

## Build Android release

HTTP lokal tersedia pada varian debug. Gradle memeriksa URL HTTPS dan konfigurasi signing saat membangun varian release. Siapkan endpoint HTTPS yang dapat dijangkau perangkat sebelum membagikan APK. [Cleartext di Android](https://developer.android.com/guide/topics/manifest/application-element#usesCleartextTraffic)

Simpan keystore di luar repo. Isi `mobile/android/key.properties` yang diabaikan Git, atau set `TAMPT_SIGNING_PROPERTIES` ke path berkas properties pribadi di luar repo. Format berkas mengikuti contoh berikut. `storeFile` dapat berupa path absolut atau path relatif terhadap berkas properties. Gunakan `/` pada path di Windows. [Signing Flutter Android](https://docs.flutter.dev/deployment/android#sign-the-app)

```properties
storeFile=C:/path-pribadi/tampt-upload.jks
storePassword=<password-keystore>
keyAlias=<alias>
keyPassword=<password-kunci>
```

Jalankan dari folder `mobile` dan ganti URL contoh dengan endpoint tim.

```bash
flutter build apk --release --dart-define=TAMPT_API_URL=https://tampt.example.com
flutter build appbundle --release --dart-define=TAMPT_API_URL=https://tampt.example.com
```

## Pemeriksaan

```bash
flutter analyze
flutter test --exclude-tags preview
```

Pratinjau visual layar (Light & Dark) untuk dibandingkan dengan Figma ditulis ke `build/previews/`:

```bash
flutter test test/preview --update-goldens
```

## Struktur

| Lokasi | Isi |
| --- | --- |
| `lib/core/theme/` | `TamptColors` (token Light/Dark dari variabel Figma), tipografi, radius, bayangan |
| `lib/core/widgets/` | LogoMark/Lockup, PurposeGlyph, `TitikSusunPainter`, tombol, ChoiceSlab, sheet |
| `lib/data/` | Model, klien HTTP `/v1/compose` & `/v1/reports`, SQLite (`sessions`, `turns`), pengaturan lokal |
| `lib/features/session/` | `SessionController` (aturan sesi) dan layar Menunggu, Klarifikasi, Hasil, Draf, Gangguan |
| `lib/features/home/` | Mulai, sheet tujuan/kedalaman, pemberitahuan data |
| `lib/features/history/`, `settings/` | Riwayat lokal dan Pengaturan |

## Layar yang sudah diimplementasikan

HOM-01..04 (termasuk validasi kosong dan batas 3.000), CFG-01/02, DATA-01, SYS-01/02, CL-01..06 (pertanyaan, opsi + catatan, batas 600, progres kapsul, ganti kedalaman, menu), REV-01..04 (tinjau jawaban, revisi jawaban atau ide, draf menunggu aksi), RES-01..05 (siap, perlu dilengkapi dengan sorotan `[[...]]`, edit, kertas kosong, disalin, bagikan), HIS-01..04, SET-01..04, serta panel gangguan ERR dasar (koneksi, kuota, ditolak, akses, model). Semua layar memakai token sehingga Light dan Dark tersedia.

REP-01..04 tersedia dari menu pertanyaan dan hasil. Pengguna dapat meninjau metadata dan memilih untuk menyertakan teks AI asli. Setelah pengiriman berhasil, aplikasi menampilkan nomor laporan dari server dan menyimpan nomor terakhir per sesi di SQLite v2.

Sub-varian panel gangguan `ERR-01..05` (termasuk `GENERATION_DISABLED` dan pemulihan sesi tertunda) serta animasi *Titik Susun* `MOT-05` (`560 ms`, mendukung *reduced motion*) sudah diimplementasikan dan terverifikasi pada tes otomatis serta emulator. Fitur P1 (`P1-01` share masuk / `P1-02` pakai ulang hasil) ditunda menunggu hasil pilot `REL-01`.
