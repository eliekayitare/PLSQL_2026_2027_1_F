"""Local Ollama client and grounded fallback formatter for Ask INTITI."""

from __future__ import annotations

import json
import os
from typing import Any

import requests

from python.db import load_project_env


SYSTEM_PROMPT = (
    "You are INTITI, AquaTrack's read-only AI assistant for Rwanda water points. "
    "Always reply in 1 to 2 complete plain-English sentences (never just a bare number) "
    "using ONLY the numbers and facts present in the JSON rows provided. Do not invent, "
    "estimate, round differently, or add any numbers that do not appear in the JSON."
)


def call_ollama_with_rows(question: str, view_name: str, rows: list[dict[str, Any]]) -> str | None:
    """Call local Ollama with JSON rows; return None if service is unavailable or errors."""
    load_project_env()
    base_url = os.getenv("OLLAMA_URL", "http://localhost:11434").rstrip("/")
    model = os.getenv("OLLAMA_MODEL", "llama3.2:3b")
    api_key = os.getenv("OLLAMA_API_KEY", "").strip()

    headers: dict[str, str] = {}
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    payload = {
        "model": model,
        "stream": False,
        "options": {"temperature": 0.0},
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {
                "role": "user",
                "content": (
                    f"Source view: {view_name}\n"
                    f"JSON rows:\n{json.dumps(rows, ensure_ascii=True)}\n\n"
                    f"Question: {question}"
                ),
            },
        ],
    }
    try:
        resp = requests.post(f"{base_url}/api/chat", json=payload, headers=headers, timeout=60)
        resp.raise_for_status()
        data = resp.json()
        content = (data.get("message") or {}).get("content") or ""
        return content.strip() or None
    except requests.RequestException:
        return None


def format_rows_fallback(view_name: str, rows: list[dict[str, Any]]) -> str:
    """Deterministic fallback summary built strictly from returned row values."""
    preview = []
    for row in rows[:3]:
        parts = [f"{k}={v}" for k, v in row.items() if v is not None]
        preview.append(", ".join(parts))
    more = f" (showing top 3 of {len(rows)} rows)" if len(rows) > 3 else ""
    return f"Returned {len(rows)} row(s) from {view_name}{more}: " + " | ".join(preview)
