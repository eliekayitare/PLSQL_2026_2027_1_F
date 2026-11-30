"""Privilege tests for the staging tables, run AS TACTICAL_APP.

Uses the same connection code as the ETL loader (database.connection,
profile "app", password from .env), so it tests exactly the path the
loader will use. No password is typed by hand.

Proves least privilege: TACTICAL_APP can SELECT and INSERT staging rows,
but cannot DELETE/UPDATE/DROP them, cannot create objects, and cannot see
any core table. No row is created: the only INSERT that passes the
privilege check is stopped by the foreign key (run -1 does not exist),
and the transaction is rolled back.

Run from the project root (venv active):
    python -m tests.test_staging_privileges
Evidence: docs/evidence/phase3/test_staging_privileges.txt
"""

from __future__ import annotations

import sys
from datetime import datetime
from pathlib import Path

import oracledb

from database.connection import get_connection

PROJECT_ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = PROJECT_ROOT / "docs" / "evidence" / "phase3" / "test_staging_privileges.txt"

ALLOWED = [
    ("SELECT from staging", "SELECT COUNT(*) FROM tactical_admin.stg_fd_matches"),
]

# (test name, expected Oracle error number, SQL)
MUST_FAIL = [
    ("INSERT into staging (reaches the FK check)", 2291,
     "INSERT INTO tactical_admin.stg_fd_matches (run_id, source_file, source_line, raw_record) "
     "VALUES (-1, 'TEST.csv', 1, 'TEST')"),
    ("DELETE staging rows", 1031, "DELETE FROM tactical_admin.stg_fd_matches"),
    ("UPDATE staging rows", 1031, "UPDATE tactical_admin.stg_fd_matches SET div = 'X'"),
    ("DROP a staging table", 1031, "DROP TABLE tactical_admin.stg_fd_matches"),
    ("CREATE its own table", 1031, "CREATE TABLE tactical_app_test (x NUMBER)"),
    ("INSERT directly into MATCHES (core)", 942,
     "INSERT INTO tactical_admin.matches (competition_id) VALUES (1)"),
    ("read APP_USERS (password hashes)", 942, "SELECT COUNT(*) FROM tactical_admin.app_users"),
    ("write ETL_RUNS directly", 942,
     "INSERT INTO tactical_admin.etl_runs (source) VALUES ('FOOTBALL_DATA')"),
    ("change BUSINESS_RULES", 942, "UPDATE tactical_admin.business_rules SET rule_value = 1"),
    ("read AUDIT_LOG", 942, "SELECT COUNT(*) FROM tactical_admin.audit_log"),
]


def run() -> int:
    lines: list[str] = []
    passed = failed = 0

    def report(ok: bool, name: str, detail: str) -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<46}{detail}")

    with get_connection("app") as conn, conn.cursor() as cur:
        cur.execute("SELECT USER, SYS_CONTEXT('USERENV', 'CON_NAME') FROM dual")
        user, container = cur.fetchone()
        lines.append(f"=== Staging privilege tests as {user} in {container} "
                     f"({datetime.now():%Y-%m-%d %H:%M:%S}, python-oracledb {oracledb.__version__}) ===")

        for name, sql in ALLOWED:
            try:
                cur.execute(sql)
                report(True, name, f"allowed (rows: {cur.fetchone()[0]})")
            except oracledb.Error as exc:
                report(False, name, f"unexpected error: {exc}")

        for name, code, sql in MUST_FAIL:
            try:
                cur.execute(sql)
                report(False, name, "statement SUCCEEDED (should have been refused)")
            except oracledb.Error as exc:
                err = exc.args[0]
                ok = getattr(err, "code", None) == code
                message = str(err).splitlines()[0]
                report(ok, name, message if ok else f"expected ORA-{code:05d}, got: {message}")

        conn.rollback()
        cur.execute("SELECT COUNT(*) FROM tactical_admin.stg_fd_matches")
        left = cur.fetchone()[0]
        report(left == 0, "no staging rows left behind", f"rows: {left}")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(run())
