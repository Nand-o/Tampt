"""Penyedia tiruan yang deterministik untuk pengembangan, demo offline, dan pengujian.

Kata kunci khusus pada input awal memicu skenario uji:
  #fake-timeout   -> model timeout (504)
  #fake-blocked   -> konten ditolak (422 CONTENT_BLOCKED)
  #fake-broken    -> keluaran rusak (502)
  #fake-unavail   -> layanan tidak tersedia (503)
  #fake-slow      -> jeda 8 detik sebelum respons (uji WF-T07)
  #fake-always-ask -> terus bertanya sampai batas mode (uji WF-T02)
"""

from __future__ import annotations

import re
from time import sleep

from ..schemas import ComposeRequest, Outcome, Purpose
from .base import Draft, ProviderBlocked, ProviderTimeout, ProviderUnavailable

_KEYWORDS = {
    "coding": ["flutter", "kode", "code", "error", "bug", "fungsi", "function", "api", "python", "dart",
               "java", "widget", "debug", "program", "script", "sql query", "compile"],
    "writing": ["tulis", "pengumuman", "email", "surat", "caption", "artikel", "esai", "pesan",
                "undangan", "postingan", "paragraf", "kata pengantar"],
    "learning": ["belajar", "paham", "memahami", "latihan", "soal", "kuis", "ujian", "materi",
                 "jelaskan", "konsep", "join", "basis data", "normalisasi", "uts", "uas"],
}

_SUMMARY_RE = re.compile(r"\b(ringkas|rangkum|meringkas|merangkum|ringkasan|rangkuman)\b", re.I)
_MARKER_RE = re.compile(r"#fake-[a-z-]+")

# Urutan field = prioritas pertanyaan per tujuan.
_QUESTIONS: dict[str, list[dict]] = {
    "learning": [
        {"field": "output_format", "text": "Kamu mau belajar lewat bentuk apa?",
         "options": ["Penjelasan konsep dasar", "Latihan soal dan pembahasan", "Ringkasan poin cepat"]},
        {"field": "level", "text": "Sejauh mana kamu sudah memahami materinya?",
         "options": ["Baru mulai", "Sudah paham dasar", "Ingin pendalaman"]},
        {"field": "scope", "text": "Bagian mana yang paling ingin kamu kuasai?", "options": []},
        {"field": "quantity", "text": "Berapa banyak soal atau poin yang kamu inginkan?",
         "options": ["3", "5", "10"]},
        {"field": "constraints", "text": "Ada batasan lain, misalnya bahasa atau waktu belajar?",
         "options": ["Bahasa Indonesia santai", "Sertakan istilah Inggris", "Tidak ada"]},
    ],
    "writing": [
        {"field": "audience_channel", "text": "Tulisan ini untuk siapa dan dikirim lewat mana?",
         "options": ["Grup WhatsApp kelompok", "Email ke dosen", "Media sosial"]},
        {"field": "key_message", "text": "Informasi apa yang wajib ada di tulisan?", "options": []},
        {"field": "tone", "text": "Nada tulisan seperti apa yang kamu mau?",
         "options": ["Santai dan sopan", "Formal", "Ramah dan bersemangat"]},
        {"field": "length", "text": "Seberapa panjang hasilnya?",
         "options": ["Maksimal 75 kata", "Satu paragraf", "Beberapa paragraf"]},
        {"field": "format", "text": "Perlu format khusus?", "options": ["Satu pesan utuh", "Subjek dan isi", "Poin-poin"]},
    ],
    "coding": [
        {"field": "stack", "text": "Bahasa atau framework apa yang kamu pakai?",
         "options": ["Flutter/Dart", "Python", "JavaScript", "Java/Kotlin"]},
        {"field": "problem", "text": "Apa yang terjadi sekarang, dan apa yang seharusnya terjadi?", "options": []},
        {"field": "expected_help", "text": "Bantuan seperti apa yang kamu harapkan?",
         "options": ["Cari penyebab", "Perbaikan minimal", "Penjelasan konsep"]},
        {"field": "code_context", "text": "Apakah kamu akan menyertakan potongan kode?",
         "options": ["Ya, saya tempel di pesan", "Belum ada kodenya"]},
        {"field": "constraints", "text": "Ada batasan perubahan, misalnya tidak boleh menambah library?", "options": []},
    ],
    "general": [
        {"field": "goal", "text": "Hasil akhir seperti apa yang kamu harapkan dari AI?", "options": []},
        {"field": "source_text", "text": "Apakah bahannya sudah ada? Tempel di sini bila ada.", "options": []},
        {"field": "output_format", "text": "Dalam bentuk apa hasilnya ditampilkan?",
         "options": ["Poin-poin singkat", "Paragraf", "Tabel"]},
        {"field": "audience", "text": "Untuk siapa hasil ini?", "options": []},
        {"field": "constraints", "text": "Ada batasan lain yang harus dipatuhi?", "options": []},
    ],
}

_LABELS = {
    "output_format": "Bentuk keluaran", "level": "Tingkat pemahaman", "scope": "Fokus materi",
    "quantity": "Jumlah", "constraints": "Batasan", "audience_channel": "Pembaca dan kanal",
    "key_message": "Informasi wajib", "tone": "Nada", "length": "Panjang", "format": "Format",
    "stack": "Bahasa/framework", "problem": "Masalah", "expected_help": "Bantuan yang diharapkan",
    "code_context": "Konteks kode", "goal": "Hasil akhir", "source_text": "Teks sumber",
    "audience": "Pembaca",
}

_PURPOSE_LABEL = {"learning": "belajar", "writing": "menulis", "coding": "coding", "general": "umum"}


def classify(text: str) -> str:
    lower = text.lower()
    if _SUMMARY_RE.search(lower) and not any(k in lower for k in _KEYWORDS["learning"]):
        return "general"
    scores = {p: sum(1 for k in kws if k in lower) for p, kws in _KEYWORDS.items()}
    best = max(scores, key=lambda p: scores[p])
    return best if scores[best] > 0 else "general"


def _is_detailed(text: str) -> bool:
    return len(text.split()) >= 28


class FakeProvider:
    name = "fake"
    model = "fake-v1"

    def compose(self, req: ComposeRequest, allow_question: bool) -> Draft:
        text = req.initialInput
        if "#fake-slow" in text:
            sleep(8)
        if "#fake-timeout" in text:
            raise ProviderTimeout()
        if "#fake-blocked" in text:
            raise ProviderBlocked()
        if "#fake-unavail" in text:
            raise ProviderUnavailable()
        if "#fake-broken" in text:
            return Draft(kind="result", result={"prompt": "", "readiness": "ready"})

        always_ask = "#fake-always-ask" in text
        text = _MARKER_RE.sub("", text).strip()
        context = " ".join([text] + [t.answer for t in req.turns if t.answer])
        purpose = req.purpose.value if req.purpose is not Purpose.auto else classify(context)

        if allow_question and (always_ask or not _is_detailed(text)):
            asked = {t.field for t in req.turns}
            for q in _QUESTIONS[purpose]:
                if q["field"] in asked:
                    continue
                if q["field"] == "source_text" and not _SUMMARY_RE.search(context) and not always_ask:
                    continue
                return Draft(kind="question", purpose=purpose, question=dict(q))
        return Draft(kind="result", purpose=purpose, result=_build_result(req, purpose, text))


def _build_result(req: ComposeRequest, purpose: str, text: str) -> dict:
    answers = {t.field: t.answer.strip() for t in req.turns if t.outcome is Outcome.answered and t.answer}
    skipped = {t.field for t in req.turns if t.outcome is Outcome.skipped}
    unresolved: list[dict] = []
    refinements: list[str] = []

    lines = ["Tujuan", f"Bantu saya dengan permintaan berikut: {text}", ""]

    ctx = [f"- {_LABELS.get(f, f.replace('_', ' ').capitalize())}: {a}" for f, a in answers.items()
           if f != "source_text"]
    if ctx:
        lines += ["Konteks dan preferensi", *ctx, ""]

    lines += ["Instruksi"]
    if purpose == "learning":
        lines.append("- Sesuaikan penjelasan dengan tingkat pemahaman saya dan gunakan contoh yang konkret.")
        if "latihan" in answers.get("output_format", "").lower():
            lines.append("- Letakkan kunci jawaban dan pembahasan setelah semua soal.")
    elif purpose == "writing":
        lines.append("- Gunakan hanya fakta yang saya berikan. Jangan menambah nama, jadwal, atau tautan baru.")
    elif purpose == "coding":
        lines.append("- Dasarkan analisis pada kode yang saya sertakan. Jika bukti belum cukup, sebutkan bagian yang perlu diperiksa.")
    else:
        lines.append("- Gunakan hanya informasi dari bahan yang diberikan.")
    lines.append("")

    needs_source = _SUMMARY_RE.search(text) and "source_text" not in answers
    if needs_source or "source_text" in answers:
        lines += ["Teks sumber", answers.get("source_text", "[[TEKS_SUMBER]]"), ""]
        if needs_source:
            unresolved.append({"field": "source_text", "label": "Teks yang ingin diringkas",
                               "placeholder": "[[TEKS_SUMBER]]"})
    if purpose == "coding" and "belum" in answers.get("code_context", "").lower():
        lines += ["Potongan kode", "[[POTONGAN_KODE]]", ""]
        unresolved.append({"field": "code_context", "label": "Potongan kode yang bermasalah",
                           "placeholder": "[[POTONGAN_KODE]]"})

    fmt = answers.get("output_format") or answers.get("format")
    lines += ["Format keluaran", f"- {fmt}." if fmt else "- Susun jawaban dengan heading singkat dan poin yang mudah dibaca."]

    for f in list(answers)[:3]:
        refinements.append(f"{_LABELS.get(f, f)} ditetapkan dari jawabanmu")
    if not refinements and skipped:
        refinements.append("Bagian yang dilewati memakai pilihan netral")

    return {
        "prompt": "\n".join(lines).strip(),
        "readiness": "needs_input" if unresolved else "ready",
        "unresolved": unresolved,
        "refinements": refinements[:3],
    }
