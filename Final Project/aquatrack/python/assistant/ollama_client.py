"""Local Ollama client and grounded fallback formatter for Ask INTITI."""

from __future__ import annotations

import json
import os
from typing import Any

import requests

from python.assistant.formatter import fmt_int
from python.db import load_project_env


SYSTEM_PROMPT = (
    "You are INTITI, AquaTrack's read-only AI assistant for Rwanda water points. "
    "Write ONE short, clear direct-answer sentence using ONLY numbers from the JSON rows. "
    "Put the single most important number or figure in **bold** (e.g., '**12 water points** are non-functional in Gasabo.'). "
    "Use thousands commas for large numbers (e.g., 6,108) and one decimal place for percentages (e.g., 34.9%). "
    "NEVER mention SQL, view names (v_ai_*), database column names, JSON, or technical terms."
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

    topic = view_name.replace("v_ai_", "").replace("_", " ")
    payload = {
        "model": model,
        "stream": False,
        "options": {"temperature": 0.0},
        "messages": [
            {"role": "system", "content": SYSTEM_PROMPT},
            {
                "role": "user",
                "content": (
                    f"Topic: {topic}\n"
                    f"Data rows:\n{json.dumps(rows[:10], ensure_ascii=True)}\n\n"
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
    """Clean human-readable fallback summary without raw database internals."""
    _ = view_name
    return f"Found **{fmt_int(len(rows))} matching water-point records**. Source: AquaTrack water point records."
