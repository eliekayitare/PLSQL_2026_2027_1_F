"""Reads connection settings from .streamlit/secrets.toml.

The same file is used by the website (Streamlit reads it automatically)
and by the command-line test of the AI, so passwords live in one place
that is never committed to Git.
"""
import tomllib
from pathlib import Path

SECRETS_FILE = Path(__file__).resolve().parent.parent / ".streamlit" / "secrets.toml"


def load_settings() -> dict:
    if not SECRETS_FILE.exists():
        raise FileNotFoundError(
            f"{SECRETS_FILE} not found. Copy .streamlit/secrets.example.toml "
            "to .streamlit/secrets.toml and fill in your passwords."
        )
    with open(SECRETS_FILE, "rb") as f:
        return tomllib.load(f)
