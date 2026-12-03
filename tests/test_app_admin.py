"""The Admin page as the real ADMIN (Phase 11), with AppTest.

You type the administrator's password (hidden); it is never stored. The
test changes a business rule live, creates / deactivates / resets a test
account and reads the audit log and the pipeline - and ROLLS EVERYTHING
BACK at the end (the page's commits are switched off for the test, as in
test_app_squad). The test account's password is random, never written down.

Run from the project root (venv active):
    python -m tests.test_app_admin
Evidence: docs/evidence/phase11/test_app_admin.txt
"""

from __future__ import annotations

import secrets
import sys
from pathlib import Path

from streamlit.testing.v1 import AppTest

from database.auth import LoginError, logout
from tests.test_app_squad import NoCommit, sign_in, texts
from webapp import admin_data
from webapp.navigation import pages_for_role

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase11" / "test_app_admin.txt"
PAGE = str(ROOT / "app_pages" / "admin.py")
NEW_USER = "test.tmpcoach"


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += bool(ok)
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{str(detail)[:120 if ok else 1500]}")

    def ok_msg(at, text: str) -> bool:
        return any(text in s.value for s in at.success)

    def refused_with(at, text: str) -> bool:
        return any(text in e.value for e in at.error)

    for role in ("COACH", "SCOUT"):
        titles = [p.title for ps in pages_for_role(role).values() for p in ps]
        report("Admin" not in titles, f"a {role} has no Admin page in the menu")

    conn, admin = sign_in("ADMIN", "elysee.admin")
    try:
        lines.append(f"=== as ADMIN {admin.username} ===")
        at = AppTest.from_file(PAGE, default_timeout=180)
        at.session_state["tis_conn"] = NoCommit(conn)
        at.session_state["tis_user"] = admin
        at.run()
        report(not at.exception and not at.error and [t.label for t in at.tabs] ==
               ["Business rules", "Users", "Audit log", "Data pipeline"],
               "page opens with its four tabs, nothing refused", texts(at.exception) + texts(at.error))

        # -- live business-rule change (requirement 13) ---------------------------
        rules = admin_data.business_rules(conn).set_index("rule_code")
        old, lo, hi = (int(rules.loc["YELLOW_CARD_LIMIT", c]) for c in ("rule_value", "min_value", "max_value"))
        new = old - 1 if old - 1 >= lo else old + 1
        at.selectbox(key="ad_rule_code").set_value("YELLOW_CARD_LIMIT")
        at.number_input(key="ad_rule_value").set_value(new)
        at.button(key="ad_rule_save").click().run()
        after = admin_data.business_rules(conn).set_index("rule_code").loc["YELLOW_CARD_LIMIT"]
        report(ok_msg(at, f"changed from {old} to {new}") and int(after.rule_value) == new
               and after.updated_by == admin.username,
               "YELLOW_CARD_LIMIT changed live, by whom recorded", f"{old} -> {int(after.rule_value)} by {after.updated_by}")
        changes = admin_data.audit_trail(conn, "BUSINESS_RULES", 5)
        report(len(changes) and changes.app_username.iloc[0] == admin.username
               and "YELLOW_CARD_LIMIT" in changes.record_key.iloc[0],
               "...and the change is in the audit log", f"{changes.operation.iloc[0]} {changes.record_key.iloc[0]}"
               if len(changes) else "no entry")

        at.selectbox(key="ad_rule_code").set_value("YELLOW_CARD_LIMIT")
        at.number_input(key="ad_rule_value").set_value(hi + 1)
        at.button(key="ad_rule_save").click().run()
        report(refused_with(at, "ORA-20003") and refused_with(at, f"from {lo} to {hi}"),
               f"value {hi + 1} (outside {lo}-{hi}) -> Oracle refuses", texts(at.error))

        # -- the live effect: lower the losing-streak limit, evaluate, new alerts -------
        at.button(key="ad_eval").click().run()                       # catch up first
        before = int({m.label: m.value for m in at.metric}["Open alerts"])
        streak = int(rules.loc["LOSING_STREAK_ALERT", "rule_value"])
        at.selectbox(key="ad_rule_code").set_value("LOSING_STREAK_ALERT")
        at.number_input(key="ad_rule_value").set_value(streak - 1)
        at.button(key="ad_rule_save").click().run()
        at.button(key="ad_eval").click().run()
        after_open = int({m.label: m.value for m in at.metric}["Open alerts"])
        report(after_open > before and any(f"{after_open - before} new alert" in x.value for x in at.success),
               f"streak limit {streak} -> {streak - 1}, evaluate: new alerts", f"open alerts {before} -> {after_open}")

        # -- accounts ----------------------------------------------------------------
        password = secrets.token_urlsafe(18)
        def new_account(name: str) -> None:
            at.segmented_control(key="ad_new_role").set_value("COACH")
            at.text_input(key="ad_new_username").set_value(name)
            at.text_input(key="ad_new_name").set_value("Test Temporary Coach")
            at.selectbox(key="ad_new_team").set_value(306)
            at.text_input(key="ad_new_pw1").set_value(password)
            at.text_input(key="ad_new_pw2").set_value(password)
            at.button(key="ad_new_save").click().run()

        new_account(NEW_USER)
        users = admin_data.users(conn).set_index("username")
        report(ok_msg(at, f"'{NEW_USER}' created") and users.loc[NEW_USER, "team_name"] == "Arsenal",
               "create a COACH account for Arsenal", f"{NEW_USER}: {users.loc[NEW_USER, 'role_code']}, "
               f"{users.loc[NEW_USER, 'team_name']}" if NEW_USER in users.index else texts(at.error))
        new_account(NEW_USER)
        report(refused_with(at, "already taken"), "the same username again -> Oracle refuses", texts(at.error))

        at.selectbox(key="ad_status_user").set_value(NEW_USER)
        at.segmented_control(key="ad_status_value").set_value("INACTIVE")
        at.button(key="ad_status_save").click().run()
        report(ok_msg(at, "is now INACTIVE") and admin_data.users(conn).set_index("username").status[NEW_USER] == "INACTIVE",
               "deactivate the account", texts(at.success))

        at.selectbox(key="ad_status_user").set_value(admin.username)
        at.segmented_control(key="ad_status_value").set_value("INACTIVE")
        at.button(key="ad_status_save").click().run()
        report(refused_with(at, "cannot deactivate your own account"),
               "deactivate yourself -> Oracle refuses", texts(at.error))

        new_pw = secrets.token_urlsafe(18)
        at.selectbox(key="ad_reset_user").set_value(NEW_USER)
        at.text_input(key="ad_reset_pw1").set_value(new_pw)
        at.text_input(key="ad_reset_pw2").set_value(new_pw)
        at.button(key="ad_reset_save").click().run()
        report(ok_msg(at, "reset; the account is unlocked"), "reset its password", texts(at.success) + texts(at.error))

        # -- audit log and sign-ins -----------------------------------------------------
        at.selectbox(key="ad_audit_table").set_value("APP_USERS")
        at.run()
        trail = admin_data.audit_trail(conn, "APP_USERS", 20)
        mine = trail[trail.record_key.str.contains(NEW_USER, na=False) | trail.new_values.str.contains(NEW_USER, na=False)]
        report(len(mine) >= 2 and set(mine.app_username) == {admin.username}
               and not trail.new_values.str.contains("pbkdf2", na=False).any(),
               "audit: the account's changes, by the admin, no hash", f"{sorted(mine.operation)}")
        logins = admin_data.login_history(conn, 5)
        report(len(logins) and logins.username_attempted.iloc[0] == admin.username,
               "sign-in history shows this sign-in first", f"{logins.attempted_at.iloc[0]:%d %b %H:%M}" if len(logins) else "")

        # -- data pipeline ----------------------------------------------------------------
        runs = admin_data.etl_runs(conn)
        bad = int(((runs.status == "SUCCESS") & (runs.balanced == "N")).sum())
        shown = {m.label: m.value for m in at.metric}
        report(len(runs) > 0 and bad == 0 and shown.get("Unbalanced successful runs") == "0",
               "pipeline: every successful run is balanced", f"{len(runs)} runs")
        report(len(at.dataframe[-1].value) > 0, "rejected rows can be inspected with their reason",
               f"{len(admin_data.reject_summary(conn))} run/reason groups")
    finally:
        conn.rollback()
        logout(conn)
        conn.close()
    lines.append("    (rule change, test account and its changes rolled back)")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except LoginError as exc:
        sys.exit(f"Sign-in refused: {exc}")
