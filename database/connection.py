"""Oracle connection helpers for the Tactical Intelligence System.

Credentials are read from the project's .env file, never from source code.
Each *profile* maps to one Oracle account with its own privileges:

    app -> TACTICAL_APP  (Streamlit web app + ETL backend)
    ai  -> AI_READER     (read-only AI assistant, V_AI_* views only)

The schema owner (TACTICAL_ADMIN) has no profile on purpose: Python code
never needs to own or alter database objects.

Self-test (run from the project root, with the venv active):
    python -m database.connection
"""

from __future__ import annotations

import os
import sys
from dataclasses import dataclass, field
from pathlib import Path

import oracledb
from dotenv import load_dotenv

PROJECT_ROOT = Path(__file__).resolve().parent.parent
load_dotenv(PROJECT_ROOT / ".env")

# profile name -> prefix of its settings in .env
PROFILES: dict[str, str] = {
    "app": "TIS_APP",
    "ai": "TIS_AI",
}


class ConfigError(RuntimeError):
    """Raised when a required .env setting is missing."""


@dataclass(frozen=True)
class DbConfig:
    user: str
    dsn: str
    # repr=False: the password never appears when the object is printed/logged
    password: str = field(repr=False)


def _require(name: str) -> str:
    value = os.getenv(name, "").strip()
    if not value:
        raise ConfigError(f"Missing setting {name} in .env (see .env.example).")
    return value


def load_config(profile: str = "app") -> DbConfig:
    """Build the connection settings for one profile from .env."""
    if profile not in PROFILES:
        raise ValueError(f"Unknown profile '{profile}'. Use one of: {', '.join(PROFILES)}")
    prefix = PROFILES[profile]
    dsn = f"{_require('TIS_DB_HOST')}:{_require('TIS_DB_PORT')}/{_require('TIS_DB_SERVICE')}"
    return DbConfig(
        user=_require(f"{prefix}_USER"),
        dsn=dsn,
        password=_require(f"{prefix}_PASSWORD"),
    )


def get_connection(profile: str = "app") -> oracledb.Connection:
    """Open a new Oracle connection (python-oracledb Thin mode).

    Use it in a `with` block so the connection is always closed:
        with get_connection("app") as conn:
            ...
    """
    cfg = load_config(profile)
    return oracledb.connect(user=cfg.user, password=cfg.password, dsn=cfg.dsn)


_SESSION_QUERY = """
    SELECT SYS_CONTEXT('USERENV', 'SESSION_USER'),
           SYS_CONTEXT('USERENV', 'CON_NAME'),
           SYS_CONTEXT('USERENV', 'SERVICE_NAME')
    FROM   dual
"""


def _self_test() -> int:
    """Connect with every profile and report who/where we are."""
    print(f"python-oracledb {oracledb.__version__}")
    failures = 0
    for profile in PROFILES:
        try:
            with get_connection(profile) as conn, conn.cursor() as cur:
                cur.execute(_SESSION_QUERY)
                user, container, service = cur.fetchone()
                mode = "thin" if conn.thin else "thick"
                print(f"[OK]   {profile:<3} -> user={user}  container={container}  "
                      f"service={service}  mode={mode}")
        except (ConfigError, oracledb.Error) as exc:
            failures += 1
            print(f"[FAIL] {profile:<3} -> {exc}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(_self_test())
