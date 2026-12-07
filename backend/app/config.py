from __future__ import annotations

import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    provider: str = "fake"
    gemini_api_key: str = ""
    gemini_model: str = "gemini-3.1-flash-lite"
    gemini_timeout_seconds: float = 25.0
    gemini_max_output_tokens: int = 4096
    gemini_thinking_level: str = ""
    app_key: str = ""
    daily_limit_global: int = 120
    daily_limit_install: int = 24
    reports_path: str = "data/reports.jsonl"
    generation_enabled: bool = True

    @classmethod
    def from_env(cls) -> "Settings":
        env = os.environ.get
        return cls(
            provider=env("TAMPT_PROVIDER", "fake").strip().lower(),
            gemini_api_key=env("GEMINI_API_KEY", "").strip(),
            gemini_model=env("GEMINI_MODEL", cls.gemini_model).strip(),
            gemini_timeout_seconds=float(env("GEMINI_TIMEOUT_SECONDS", "25")),
            gemini_max_output_tokens=int(env("GEMINI_MAX_OUTPUT_TOKENS", "4096")),
            gemini_thinking_level=env("GEMINI_THINKING_LEVEL", "").strip(),
            app_key=env("TAMPT_APP_KEY", "").strip(),
            daily_limit_global=int(env("TAMPT_DAILY_LIMIT_GLOBAL", "120")),
            daily_limit_install=int(env("TAMPT_DAILY_LIMIT_INSTALL", "24")),
            reports_path=env("TAMPT_REPORTS_PATH", cls.reports_path),
            generation_enabled=env("TAMPT_GENERATION_ENABLED", "true").lower() != "false",
        )
