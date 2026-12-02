"""The package-call helper (database/calls.py) on the real database - Phase 11.

No account is needed: the refusals tested here are the ones Oracle gives a
connection on which nobody is signed in. Nothing is written.

Run from the project root (venv active):
    python -m tests.test_db_calls
Evidence: docs/evidence/phase11/test_db_calls.txt
"""

from __future__ import annotations

import sys
from pathlib import Path

import oracledb

from database.calls import BusinessError, call_function, call_procedure
from database.connection import get_connection

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase11" / "test_db_calls.txt"
PKG = "tactical_admin"


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<56}{detail[:110]}")

    def refusal(fn, *args) -> BusinessError | Exception | None:
        try:
            fn(*args)
        except Exception as exc:                    # noqa: BLE001 - the test inspects what was raised
            return exc
        return None

    with get_connection("app") as conn:
        value = call_function(conn, f"{PKG}.tis_auth_pkg.norm_username", str, ["  Some.User "])
        report(value == "some.user", "an accepted function call returns its value", repr(value))

        report(refusal(call_procedure, conn, f"{PKG}.tis_auth_pkg.logout", []) is None,
               "an accepted procedure call runs")

        exc = refusal(call_function, conn, f"{PKG}.tis_squad_pkg.record_fitness", int, [1, None, 80])
        ok = isinstance(exc, BusinessError) and exc.code == 20002
        report(ok, "not signed in -> BusinessError ORA-20002", str(exc))
        report(ok and not exc.message.startswith("ORA-") and "ORA-06512" not in exc.message,
               "message is Oracle's explanation, without ORA codes")

        exc = refusal(call_function, conn, f"{PKG}.tis_auth_pkg.create_user", int,
                      ["new.coach", "Someone", "COACH", None, "x"])
        report(isinstance(exc, BusinessError) and exc.code == 20002,
               "create_user without an ADMIN signed in is refused", str(exc))

        exc = refusal(call_function, conn, f"{PKG}.no_such_pkg.no_such_fn", int, [])
        report(isinstance(exc, oracledb.DatabaseError) and not isinstance(exc, BusinessError),
               "a real fault (not a business rule) is raised unchanged", str(exc).splitlines()[0])

        with conn.cursor() as cur:
            cur.execute("SELECT SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER') FROM dual")
            who = cur.fetchone()[0]
        report(who is None, "the connection is still signed in as nobody", repr(who))

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
