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
- Bila backend memakai `TAMPT_APP_KEY`, tambahkan `--dart-define=TAMPT_APP_KEY=...`.

Build APK untuk dipasang langsung:

```bash
flutter build apk --release --dart-define=TAMPT_API_URL=http://192.168.1.10:8000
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

HOM-01..04 (termasuk validasi kosong dan batas 3.000), CFG-01/02, DATA-01, SYS-01/02, CL-01..06 (pertanyaan, opsi + catatan, batas 600, progres kapsul, ganti kedalaman, menu), REV-03/04 (ubah ide atau tujuan, draf menunggu aksi), RES-01..05 (siap, perlu dilengkapi dengan sorotan `[[...]]`, edit, kertas kosong, disalin, bagikan), HIS-01..04, SET-01..04, serta panel gangguan ERR dasar (koneksi, kuota, ditolak, akses, model). Semua layar memakai token sehingga Light dan Dark tersedia.

Belum: REV-01/02 (tinjau dan ubah satu jawaban lama), alur Laporkan (REP-01..04), sub-varian ERR yang lebih rinci, motion MOT-05, dan konsep P1.
