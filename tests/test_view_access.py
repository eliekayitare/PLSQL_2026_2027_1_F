"""Who can read which views (Phase 8): AI_READER and TACTICAL_APP.

AI_READER must read the V_AI_* views and NOTHING else; it can never write.
TACTICAL_APP reads all analytical views (dashboards) but still no tables.

Run from the project root (venv active):
    python -m tests.test_view_access
Evidence: docs/evidence/phase8/test_view_access.txt
"""

from __future__ import annotations

import sys
from pathlib import Path

import oracledb

from database.connection import get_connection

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase8" / "test_view_access.txt"
S = "tactical_admin."

AI_ALLOWED = ["v_ai_match_results", "v_ai_league_table", "v_ai_team_form", "v_ai_home_advantage",
              "v_ai_referee_stats", "v_ai_team_discipline", "v_ai_player_season_stats"]
AI_REFUSED = ["matches", "players", "app_users", "audit_log", "login_history", "injuries",
              "v_league_table", "v_squad_status"]
APP_ALLOWED = ["v_league_table", "v_team_form", "v_referee_stats", "v_player_season_stats",
               "v_squad_status", "v_ai_league_table"]


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str) -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<56}{detail}")

    def can_read(cur, obj: str) -> tuple[bool, str]:
        try:
            cur.execute(f"SELECT COUNT(*) FROM {S}{obj}")
            return True, f"{cur.fetchone()[0]:,} rows"
        except oracledb.DatabaseError as exc:
            return False, str(exc.args[0]).splitlines()[0]

    with get_connection("ai") as conn, conn.cursor() as cur:
        cur.execute("SELECT USER FROM dual")
        lines.append(f"=== as {cur.fetchone()[0]} ===")
        for v in AI_ALLOWED:
            ok, detail = can_read(cur, v)
            report(ok, f"AI may read {v}", detail)
        for t in AI_REFUSED:
            ok, detail = can_read(cur, t)
            report(not ok and "ORA-00942" in detail, f"AI may NOT read {t}", detail)
        try:
            cur.execute(f"DELETE FROM {S}v_ai_league_table")
            report(False, "AI may NOT delete through a view", "DELETE succeeded")
        except oracledb.DatabaseError as exc:
            message = str(exc.args[0]).splitlines()[0]
            report("ORA-01031" in message, "AI may NOT delete through a view", message)
        conn.rollback()

    with get_connection("app") as conn, conn.cursor() as cur:
        cur.execute("SELECT USER FROM dual")
        lines.append(f"=== as {cur.fetchone()[0]} ===")
        for v in APP_ALLOWED:
            ok, detail = can_read(cur, v)
            report(ok, f"app may read {v}", detail)
        ok, detail = can_read(cur, "matches")
        report(not ok and "ORA-00942" in detail, "app may still NOT read the MATCHES table", detail)

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
