# Kontrak kesalahan HTTP v1 Tampt

Respons server memakai `schemaVersion: 1`, `requestId` (dapat bernilai `null`), dan `error` yang berisi `code` serta `message`. Flutter memilih jalur pemulihan dari `ApiFailureKind`. Jika kode server belum dikenali, Flutter memakai kategori `model`.

| Kode | HTTP | `ApiFailureKind` | Judul di layar penyusunan |
| --- | ---: | --- | --- |
| `INVALID_INPUT` | 422 | `invalid` | Permintaan tidak valid |
| `CONTENT_BLOCKED` | 422 | `blocked` | Permintaan ditolak |
| `PAYLOAD_TOO_LARGE` | 413 | `invalid` | Permintaan terlalu besar |
| `APP_CHECK_REQUIRED` | 403 | `access` | Akses belum terverifikasi |
| `RATE_LIMITED` | 429 + `Retry-After` | `quota` | Batas kuota |
| `GENERATION_DISABLED` | 503 | `disabled` | Sedang dihentikan |
| `MODEL_INVALID_OUTPUT` | 502 | `model` | Hasil belum lengkap |
| `MODEL_UNAVAILABLE` | 503 | `model` | Hasil belum lengkap |
| `MODEL_TIMEOUT` | 504 | `timeout` | Terlalu lama |
| `OFFLINE` | — | `offline` | Gangguan koneksi |
| `CLIENT_TIMEOUT` | — | `timeout` | Terlalu lama |
| `BAD_RESPONSE` | — | `model` | Gangguan respons |

`Retry-After` menyatakan detik. Flutter juga mengenali HTTP 413 dari proksi meskipun isi respons berupa HTML. `OFFLINE`, `CLIENT_TIMEOUT`, dan `BAD_RESPONSE` dibuat di klien. Tes memakai [fixture compose](compose.json) untuk memeriksa bentuk respons server serta kategori dan judul di Flutter.

Timeout baku Flutter adalah 30 detik untuk HTTP Tampt. Timeout baku panggilan Gemini di backend adalah 25 detik. Selisih 5 detik memberi waktu bagi backend untuk meneruskan `MODEL_TIMEOUT` sebelum timeout klien. Jaga urutan ini jika mengubah nilai baku. [Flutter](../mobile/lib/data/api/compose_api.dart) · [Backend](../backend/app/config.py)
