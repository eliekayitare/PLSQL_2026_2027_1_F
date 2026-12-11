"""Shared Oracle database connection helpers and ORA-20xxx error mapping."""

from __future__ import annotations

import os
import re
from pathlib import Path

import oracledb
from dotenv import load_dotenv


AQUATRACK_ROOT = Path(__file__).resolve().parents[1]
ENV_PATH = AQUATRACK_ROOT / ".env"

ERROR_MESSAGES: dict[int, str] = {
    20001: "Your account is inactive. Contact an administrator.",
    20002: "Your role cannot perform this action.",
    20003: "The coordinates are outside Rwanda.",
    20004: "This water point already has an open request.",
    20005: "This action is only allowed inside your district.",
    20006: "A closing note of at least 10 characters is required.",
    20007: "The install year must be between 1950 and the current year.",
    20008: "Audit records cannot be changed or deleted.",
    20009: "That water point does not exist.",
    20010: "That user does not exist.",
    20011: "This load run has already been processed.",
    20012: "The risk score must be between 0 and 1.",
    20013: "This request is not in a state that allows this action.",
    20014: "Imported WPdx records cannot be changed from the application.",
}

_ORA_CODE_RE = re.compile(r"ORA-(\d{5})")
_DESC_LEN_RE = re.compile(r"Fault description must be at least (\d+) characters", re.I)


def load_project_env() -> None:
    """Load environment variables from aquatrack/.env if present."""
    if ENV_PATH.exists():
        load_dotenv(ENV_PATH, override=False)


def get_app_connection() -> oracledb.Connection:
    """Open an Oracle connection as AQUATRACK_APP using .env configuration."""
    load_project_env()
    user = os.getenv("ORACLE_USER", "AQUATRACK_APP")
    password = os.getenv("ORACLE_PASSWORD", "")
    dsn = os.getenv("ORACLE_DSN", "localhost:1521/FREEPDB1")
    if not password:
        raise RuntimeError("ORACLE_PASSWORD is not set in aquatrack/.env")
    return oracledb.connect(user=user, password=password, dsn=dsn)


def get_ai_reader_connection() -> oracledb.Connection:
    """Open a read-only Oracle connection as AI_READER using .env configuration."""
    load_project_env()
    user = os.getenv("AI_READER_USER", "AI_READER")
    password = os.getenv("AI_READER_PASSWORD", "")
    dsn = os.getenv("ORACLE_DSN", "localhost:1521/FREEPDB1")
    if not password:
        raise RuntimeError("AI_READER_PASSWORD is not set in aquatrack/.env")
    return oracledb.connect(user=user, password=password, dsn=dsn)


def map_oracle_error(exc: Exception) -> str:
    """Map an ORA-20xxx application exception to its friendly user message."""
    raw = str(exc)
    match = _ORA_CODE_RE.search(raw)
    if match:
        code = int(match.group(1))
        if code == 20006:
            desc_match = _DESC_LEN_RE.search(raw)
            if desc_match:
                return f"Fault description must be at least {desc_match.group(1)} characters."
        if code in ERROR_MESSAGES:
            return ERROR_MESSAGES[code]
    return "The database rejected this operation. Check your inputs or permissions and try again."
