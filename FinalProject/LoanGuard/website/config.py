
import os


class Config:
    SECRET_KEY = os.environ.get("FLASK_SECRET_KEY")

    DB_USER = "LOANGUARD_APP"
    DB_PASSWORD = os.environ.get("LOANGUARD_DB_PASSWORD")
    DB_DSN = (
        os.environ.get("LOANGUARD_DB_DSN")
        or "localhost:1521/orclpdb"
    )

    SESSION_COOKIE_HTTPONLY = True
    SESSION_COOKIE_SAMESITE = "Lax"
    SESSION_COOKIE_SECURE = False  # Local development only

    OLLAMA_URL = os.environ.get(
        "OLLAMA_URL",
        "http://localhost:11434/api/chat"
    )
    OLLAMA_MODEL = os.environ.get("OLLAMA_MODEL", "llama3.2:3b")
