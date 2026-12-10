"""Reads the connection and model settings from the project .env file.

Keeps secrets (passwords, hosts) out of the code so nothing sensitive is committed.
Every other module imports these names instead of hard-coding values.
"""
import os
from pathlib import Path
from dotenv import load_dotenv

# .env sits in the project root, one level up from this app/ folder.
env_path = Path(__file__).resolve().parent.parent / ".env"
load_dotenv(env_path)

DB_DSN = os.getenv("DB_DSN")
APP_USER = os.getenv("APP_USER")
APP_PASSWORD = os.getenv("APP_PASSWORD")
AI_USER = os.getenv("AI_USER")
AI_PASSWORD = os.getenv("AI_PASSWORD")
OLLAMA_URL = os.getenv("OLLAMA_URL")
OLLAMA_MODEL = os.getenv("OLLAMA_MODEL")