"""Sign in through Oracle and show who you are (manual end-to-end check).

Uses the same code the Streamlit app will use: password hashed here,
compared inside Oracle, session identity set by TIS_AUTH_PKG.login.
The attempt is recorded in LOGIN_HISTORY, like any login.

Run from the project root (venv active):
    python -m database.login_check
Evidence (no password, no hash): docs/evidence/phase5/login_check.txt
"""

from __future__ import annotations

import getpass
import sys
from datetime import datetime
from pathlib import Path

from database.auth import LoginError, login, logout, whoami
from database.connection import get_connection

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase5" / "login_check.txt"


def main() -> int:
    username = input("Username: ").strip()
    password = getpass.getpass("Password (hidden): ")
    lines = [f"=== Login check {datetime.now():%Y-%m-%d %H:%M:%S} (connected as TACTICAL_APP) ==="]
    with get_connection("app") as conn:
        try:
            user = login(conn, username, password)
        except LoginError as exc:
            print(f"[REFUSED] ORA-{exc.code}: {exc}")
            return 1
        lines += [f"[OK] signed in through Oracle as '{user.username}'",
                  f"     full name : {user.full_name}",
                  f"     role      : {user.role}",
                  f"     user_id   : {user.user_id}",
                  f"     club      : {user.team_id if user.team_id is not None else '-'}"]
        logout(conn)
        after = whoami(conn)
        lines.append(f"[OK] signed out; session identity now: {after.username if after else '(none)'}")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
