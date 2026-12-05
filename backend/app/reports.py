"""Penyimpanan laporan JSONL untuk satu proses backend lokal."""

import json
import logging
from datetime import datetime, timezone
from os import SEEK_END
from pathlib import Path
from threading import Lock
from uuid import uuid4

from .schemas import ReportRequest

log = logging.getLogger(__name__)


class ReportStore:
    def __init__(self, path: str):
        self._path = Path(path)
        self._lock = Lock()
        self._report_ids: dict[str, str] | None = None

    def _load_ids(self) -> dict[str, str]:
        ids: dict[str, str] = {}
        try:
            with self._path.open("rb") as records:
                for line in records:
                    try:
                        record = json.loads(line)
                    except (json.JSONDecodeError, UnicodeDecodeError):
                        log.warning("Melewati baris JSONL laporan yang rusak.")
                        continue
                    if isinstance(record, dict):
                        client_id, report_id = record.get("clientReportId"), record.get("reportId")
                        if isinstance(client_id, str) and isinstance(report_id, str):
                            ids.setdefault(client_id, report_id)
        except FileNotFoundError:
            pass
        return ids

    def save(self, report: ReportRequest) -> str:
        client_id = str(report.clientReportId)
        with self._lock:
            if self._report_ids is None:
                self._report_ids = self._load_ids()
            if client_id in self._report_ids:
                return self._report_ids[client_id]

            report_id = f"rep-{uuid4().hex[:12]}"
            record = {
                "reportId": report_id,
                "receivedAt": datetime.now(timezone.utc).isoformat(),
                **report.model_dump(mode="json", exclude_none=True),
            }
            line = (json.dumps(record, ensure_ascii=False) + "\n").encode("utf-8")
            self._path.parent.mkdir(parents=True, exist_ok=True)
            try:
                with self._path.open("a+b") as records:
                    if records.seek(0, SEEK_END) > 0:
                        records.seek(-1, SEEK_END)
                        if records.read(1) != b"\n":
                            records.write(b"\n")
                    records.write(line)
            except OSError:
                # Percobaan berikut membaca ulang data jika penulisan sempat masuk ke berkas.
                self._report_ids = None
                raise
            self._report_ids[client_id] = report_id
            return report_id
