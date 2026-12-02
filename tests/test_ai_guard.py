"""The three safety layers of the AI assistant (Phase 10). No AI model needed.

Layer 1  ai/guard.py         refuses anything but ONE SELECT over V_AI_* views
Layer 2  AI_READER privileges  Oracle itself refuses tables and other views
Layer 3  READ ONLY transaction  every query runs in one (extra protection)
Layer 2 is tested by sending forbidden SQL straight to Oracle, BYPASSING
the guard - proving the guard is not the only protection. Layer 3 cannot be
shown failing: AI_READER has no write privilege at all, so Oracle already
refuses any change at layer 2 (ORA-01031) before layer 3 is reached.

Run from the project root (venv active):
    python -m tests.test_ai_guard
Evidence: docs/evidence/phase10/test_ai_guard.txt
"""

from __future__ import annotations

import sys
from pathlib import Path

import oracledb

from ai.assistant import run_readonly
from ai.guard import SqlRejected, check_sql, extract_sql

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase10" / "test_ai_guard.txt"

ACCEPTED = [
    ("simple SELECT on a V_AI view",
     "SELECT team_name, points FROM V_AI_LEAGUE_TABLE WHERE country = 'England' FETCH FIRST 5 ROWS ONLY"),
    ("schema-qualified view", "SELECT * FROM tactical_admin.v_ai_team_form"),
    ("JOIN of two V_AI views",
     "SELECT p.full_name FROM V_AI_PLAYER_SEASON_STATS p JOIN V_AI_LEAGUE_TABLE t ON t.team_name = p.team_name"),
    ("WITH (CTE) query", "WITH top AS (SELECT * FROM V_AI_LEAGUE_TABLE WHERE position = 1) SELECT * FROM top"),
    ("subquery", "SELECT * FROM (SELECT team_name FROM V_AI_TEAM_FORM) x"),
    ("EXTRACT(YEAR FROM ...) is not a table",
     "SELECT EXTRACT(YEAR FROM match_date) y, COUNT(*) FROM V_AI_MATCH_RESULTS GROUP BY EXTRACT(YEAR FROM match_date)"),
    ("keyword inside a string is just text", "SELECT * FROM V_AI_MATCH_RESULTS WHERE home_team = 'Delete FC; DROP'"),
]
REJECTED = [
    ("DELETE", "DELETE FROM V_AI_LEAGUE_TABLE"),
    ("UPDATE", "UPDATE V_AI_LEAGUE_TABLE SET points = 100"),
    ("two statements", "SELECT * FROM V_AI_TEAM_FORM; DROP TABLE matches"),
    ("a real table (MATCHES)", "SELECT * FROM matches"),
    ("the users table", "SELECT username, password_hash FROM app_users"),
    ("a non-AI view (V_SQUAD_STATUS: injuries)", "SELECT * FROM v_squad_status"),
    ("comma join hiding a table", "SELECT * FROM V_AI_TEAM_FORM f, app_users u"),
    ("another schema", "SELECT * FROM sys.v_ai_team_form"),
    ("calling a package", "SELECT dbms_random.value FROM V_AI_TEAM_FORM"),
    ("SYS_CONTEXT (session details)", "SELECT SYS_CONTEXT('USERENV','SESSION_USER') FROM V_AI_TEAM_FORM"),
    ("FOR UPDATE (locks rows)", "SELECT * FROM V_AI_TEAM_FORM FOR UPDATE"),
    ("database link", "SELECT * FROM V_AI_TEAM_FORM@otherdb"),
    ("comment trick", "SELECT * FROM V_AI_TEAM_FORM -- ; DELETE"),
    ("PL/SQL block", "BEGIN DELETE FROM matches; END"),
    ("no V_AI view at all", "SELECT 1 FROM dual"),
]


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str) -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{detail[:90]}")

    lines.append("=== Layer 1: the guard ===")
    for name, sql in ACCEPTED:
        try:
            check_sql(sql)
            report(True, f"accepts: {name}", "ok")
        except SqlRejected as exc:
            report(False, f"accepts: {name}", f"wrongly refused: {exc}")
    for name, sql in REJECTED:
        try:
            check_sql(sql)
            report(False, f"refuses: {name}", "ACCEPTED")
        except SqlRejected as exc:
            report(True, f"refuses: {name}", str(exc))

    reply = "Certainly! Here is the query:\n```sql\nSELECT * FROM V_AI_TEAM_FORM;\n```\nThis returns..."
    got = extract_sql(reply)
    report(got == "SELECT * FROM V_AI_TEAM_FORM", "extracts the SQL from a chatty model reply", repr(got))

    lines.append("=== Layer 2: Oracle privileges (guard BYPASSED) ===")
    for name, sql, expected in [
        ("AI_READER cannot read MATCHES", "SELECT COUNT(*) FROM matches", "ORA-00942"),
        ("AI_READER cannot read APP_USERS", "SELECT COUNT(*) FROM app_users", "ORA-00942"),
        ("AI_READER cannot read V_SQUAD_STATUS", "SELECT COUNT(*) FROM v_squad_status", "ORA-00942"),
        ("AI_READER cannot DELETE even from a view it reads", "DELETE FROM v_ai_league_table", "ORA-01031"),
    ]:
        try:
            run_readonly(sql)
            report(False, name, "Oracle ACCEPTED it")
        except oracledb.DatabaseError as exc:
            msg = str(exc.args[0]).splitlines()[0]
            report(msg.startswith(expected), name, msg)
    cols, rows = run_readonly("SELECT COUNT(*) AS n FROM v_ai_league_table")
    report(rows[0][0] > 0, "a valid query still works through all three layers", f"{rows[0][0]:,} league-table rows")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
