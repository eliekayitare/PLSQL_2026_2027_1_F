"""Tests for ETL_CONTROL_PKG, run AS TACTICAL_APP (the loader account).

Exercises the run life cycle exactly as the loader will: start a run,
stage a row, register the file, fail the run - and checks every business
error (ORA-201xx). Also proves that TACTICAL_APP still has no direct
access to ETL_RUNS.

Nothing is kept: the package never commits, and the test rolls back.
(Identity numbers used by the rolled-back test runs are not reused by
Oracle, so real run ids may start above 1 - that is normal.)

Run from the project root (venv active):
    python -m tests.test_etl_control
Evidence: docs/evidence/phase3/test_etl_control.txt
"""

from __future__ import annotations

import sys
from datetime import datetime
from pathlib import Path

import oracledb

from database.connection import get_connection

PROJECT_ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = PROJECT_ROOT / "docs" / "evidence" / "phase3" / "test_etl_control.txt"
PKG = "tactical_admin.etl_control_pkg"
TEST_SHA = "0" * 63 + "1"   # well-formed 64-hex test value, not a real file


def run() -> int:
    lines: list[str] = []
    passed = failed = 0

    def report(ok: bool, name: str, detail: str) -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<48}{detail}")

    def expect_error(cur, name: str, code: int, call) -> None:
        try:
            call(cur)
            report(False, name, "call SUCCEEDED (should have been refused)")
        except oracledb.DatabaseError as exc:
            err = exc.args[0]
            message = str(err).splitlines()[0]
            ok = err.code == code
            report(ok, name, message if ok else f"expected ORA-{code}, got: {message}")

    def status(cur, run_id: int):
        return cur.callfunc(f"{PKG}.run_status", str, [run_id])

    with get_connection("app") as conn, conn.cursor() as cur:
        cur.execute("SELECT USER FROM dual")
        lines.append(f"=== ETL_CONTROL_PKG tests as {cur.fetchone()[0]} "
                     f"({datetime.now():%Y-%m-%d %H:%M:%S}) ===")

        # ---- normal life cycle --------------------------------------------
        run_id = cur.callfunc(f"{PKG}.start_run", int, ["football_data", "test_etl_control"])
        report(run_id > 0, "start_run returns a run id", f"run_id = {run_id}")
        report(status(cur, run_id) == "RUNNING", "new run is RUNNING", f"status = {status(cur, run_id)}")

        cur.execute(
            "INSERT INTO tactical_admin.stg_fd_matches (run_id, source_file, source_line, raw_record, div)"
            " VALUES (:r, 'TEST.csv', 2, 'E0,TEST', 'E0')", r=run_id)
        report(cur.rowcount == 1, "loader can stage a row for its run", "1 row staged")

        cur.callproc(f"{PKG}.register_file", [run_id, "TEST.csv", TEST_SHA.upper(), 100, 1])
        report(True, "register_file accepts a valid file", "SHA-256 stored in lower case")

        # ---- business errors ----------------------------------------------
        expect_error(cur, "second run for the same source", 20101,
                     lambda c: c.callfunc(f"{PKG}.start_run", int, ["FOOTBALL_DATA", "test"]))
        expect_error(cur, "unknown source", 20103,
                     lambda c: c.callfunc(f"{PKG}.start_run", int, ["MY_SPREADSHEET", "test"]))
        expect_error(cur, "start_run without who triggered it", 20104,
                     lambda c: c.callfunc(f"{PKG}.start_run", int, ["TRANSFERMARKT", None]))
        expect_error(cur, "register_file for a run that does not exist", 20102,
                     lambda c: c.callproc(f"{PKG}.register_file", [-1, "X.csv", TEST_SHA, 1, 1]))
        expect_error(cur, "register_file with a malformed SHA-256", 2290,
                     lambda c: c.callproc(f"{PKG}.register_file", [run_id, "BAD.csv", "abc", 1, 1]))
        expect_error(cur, "register_file without a file name", 20104,
                     lambda c: c.callproc(f"{PKG}.register_file", [run_id, None, TEST_SHA, 1, 1]))

        # ---- failing a run ------------------------------------------------
        cur.callproc(f"{PKG}.fail_run", [run_id, "TEST: loader stopped on purpose"])
        report(status(cur, run_id) == "FAILED", "fail_run closes the run as FAILED",
               f"status = {status(cur, run_id)}")
        expect_error(cur, "register_file on a FAILED run", 20102,
                     lambda c: c.callproc(f"{PKG}.register_file", [run_id, "LATE.csv", TEST_SHA, 1, 1]))
        expect_error(cur, "fail_run twice", 20102,
                     lambda c: c.callproc(f"{PKG}.fail_run", [run_id, "again"]))
        report(status(cur, -1) is None, "run_status of an unknown run", "NULL")

        # ---- the package is the ONLY way in -------------------------------
        expect_error(cur, "direct UPDATE of ETL_RUNS still refused", 942,
                     lambda c: c.execute("UPDATE tactical_admin.etl_runs SET status = 'SUCCESS'"))

        # ---- nothing is kept ----------------------------------------------
        conn.rollback()
        report(status(cur, run_id) is None, "after rollback the test run is gone",
               f"run_status({run_id}) = {status(cur, run_id)}")
        # only the TEST run's rows: staging legitimately holds real loads
        cur.execute("SELECT COUNT(*) FROM tactical_admin.stg_fd_matches WHERE run_id = :r", r=run_id)
        left = cur.fetchone()[0]
        report(left == 0, "no staging rows left behind (test run)", f"rows of run {run_id}: {left}")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(run())
