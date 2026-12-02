"""Kode kesalahan stabil yang dibaca aplikasi (Project Brief bagian 6)."""

from __future__ import annotations


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str, retry_after: int | None = None):
        super().__init__(message)
        self.status = status
        self.code = code
        self.message = message
        self.retry_after = retry_after


def invalid_input(message: str = "Permintaan tidak valid.") -> ApiError:
    return ApiError(422, "INVALID_INPUT", message)


def payload_too_large() -> ApiError:
    return ApiError(413, "PAYLOAD_TOO_LARGE", "Ukuran permintaan melebihi batas.")


def app_check_required() -> ApiError:
    return ApiError(403, "APP_CHECK_REQUIRED", "Akses aplikasi belum terverifikasi.")


def content_blocked() -> ApiError:
    return ApiError(422, "CONTENT_BLOCKED", "Permintaan ini tidak dapat diproses. Coba sunting teksnya.")


def rate_limited(retry_after: int) -> ApiError:
    return ApiError(429, "RATE_LIMITED", "Batas pemakaian hari ini tercapai.", retry_after=retry_after)


def generation_disabled() -> ApiError:
    return ApiError(503, "GENERATION_DISABLED", "Penyusunan sedang dihentikan sementara.")


def model_invalid_output() -> ApiError:
    return ApiError(502, "MODEL_INVALID_OUTPUT", "Model memberi jawaban yang tidak lengkap. Coba lagi.")


def model_unavailable() -> ApiError:
    return ApiError(503, "MODEL_UNAVAILABLE", "Layanan model sedang tidak tersedia. Coba lagi.")


def model_timeout() -> ApiError:
    return ApiError(504, "MODEL_TIMEOUT", "Model terlalu lama merespons. Coba lagi.")
