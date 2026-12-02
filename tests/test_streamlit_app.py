"""The Streamlit app's sign-in gate and navigation (Phase 11), with AppTest.

AppTest runs the real app in-process (no browser). These tests use the
real database; the failed sign-in uses a username that does NOT exist, so
no real account is locked (Oracle still records the attempt in
LOGIN_HISTORY, as it must for any failed login).

Run from the project root (venv active):
    python -m tests.test_streamlit_app
Evidence: docs/evidence/phase11/test_streamlit_app.txt
"""

from __future__ import annotations

import sys
from pathlib import Path

from streamlit.testing.v1 import AppTest

from webapp.navigation import ALL, PAGES, pages_for_role

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase11" / "test_streamlit_app.txt"
APP = str(ROOT / "streamlit_app.py")


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{detail}")

    # 1. signed out: only the sign-in form, no app content
    at = AppTest.from_file(APP, default_timeout=60).run()
    labels = [t.label for t in at.text_input]
    report(not at.exception and labels == ["Username", "Password"], "signed out: only the sign-in form", str(labels))
    report(len(at.metric) == 0 and len(at.dataframe) == 0, "signed out: no data shown", f"{len(at.metric)} metrics")
    pw = at.text_input(key="login_password").proto
    report(pw.Type.Name(pw.type) == "PASSWORD", "password field is masked", pw.Type.Name(pw.type))

    # 2. empty submit
    at.button[0].click().run()
    report(any("Enter your username" in w.value for w in at.warning), "empty form -> asks for both fields")

    # 3. wrong credentials, decided by Oracle
    at.text_input(key="login_username").input("no.such.user.test")
    at.text_input(key="login_password").input("Wrong-password-123")
    at.button[0].click().run()
    errors = [e.value for e in at.error]
    report(errors == ["Invalid username or password."], "unknown user -> generic Oracle message", str(errors))
    report("tis_user" not in at.session_state, "...and nobody is signed in")

    # 4. role navigation (pure logic)
    for role in sorted(ALL):
        titles = [p.title for ps in pages_for_role(role).values() for p in ps]
        report("Overview" in titles, f"{role} sees the Overview page", ", ".join(titles))
    report(pages_for_role("HACKER") == {}, "an unknown role sees no page")
    report(len({p.path for p in PAGES}) == len(PAGES), "every page path is unique")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
