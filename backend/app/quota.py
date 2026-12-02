"""Penghitung kuota harian (hari UTC) di memori.

Untuk versi tugas cukup satu proses. Slot dicadangkan SEBELUM memanggil model sehingga
setiap panggilan aktual (termasuk retry) tercatat.
"""

from __future__ import annotations

import hashlib
import threading
from datetime import datetime, timedelta, timezone

from .errors import rate_limited


def _seconds_until_utc_midnight(now: datetime) -> int:
    tomorrow = (now + timedelta(days=1)).replace(hour=0, minute=0, second=0, microsecond=0)
    return max(int((tomorrow - now).total_seconds()), 1)


class QuotaStore:
    def __init__(self, global_limit: int, install_limit: int, clock=lambda: datetime.now(timezone.utc)):
        self.global_limit = global_limit
        self.install_limit = install_limit
        self._clock = clock
        self._lock = threading.Lock()
        self._day: str | None = None
        self._global = 0
        self._per_install: dict[str, int] = {}

    def reserve(self, install_id: str) -> None:
        now = self._clock()
        key = hashlib.sha256(install_id.encode()).hexdigest()[:24]
        with self._lock:
            day = now.strftime("%Y-%m-%d")
            if day != self._day:
                self._day, self._global, self._per_install = day, 0, {}
            used = self._per_install.get(key, 0)
            if self._global >= self.global_limit or used >= self.install_limit:
                raise rate_limited(_seconds_until_utc_midnight(now))
            self._global += 1
            self._per_install[key] = used + 1
