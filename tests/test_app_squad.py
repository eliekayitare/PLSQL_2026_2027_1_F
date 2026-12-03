"""The Squad page as a real COACH and a real SCOUT (Phase 11), with AppTest.

You type the two accounts' passwords (hidden); they are never stored.
Everything the test saves is ROLLED BACK at the end: the page's commits are
switched off for the test (NoCommit below), so the injuries, fitness tests
and scout reports it makes are visible to the page while it runs - Oracle
shows a session its own uncommitted work - and then vanish. Only the two
sign-ins stay in LOGIN_HISTORY, as every real sign-in does.

Run from the project root (venv active):
    python -m tests.test_app_squad
Evidence: docs/evidence/phase11/test_app_squad.txt
"""

from __future__ import annotations

import getpass
import sys
from datetime import date, timedelta
from pathlib import Path

from streamlit.testing.v1 import AppTest

from database.auth import LoginError, login, logout
from database.calls import BusinessError, call_function
from database.connection import get_connection
from webapp import squad_data

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase11" / "test_app_squad.txt"
PAGE = str(ROOT / "app_pages" / "squad.py")
PKG = "tactical_admin.tis_squad_pkg"
TODAY = date.today()


class NoCommit:
    """The real signed-in connection, except that commit/rollback do nothing.

    A refused package call is still undone by Oracle itself (an unhandled
    error rolls back that whole call), so the test sees exactly what a user
    would. The test rolls the real connection back at the end.
    """

    def __init__(self, conn):
        self._conn = conn

    def commit(self) -> None:
        pass

    def rollback(self) -> None:
        pass

    def __getattr__(self, name):
        return getattr(self._conn, name)


def sign_in(role: str, default_user: str):
    username = input(f"{role} username [{default_user}]: ").strip() or default_user
    password = getpass.getpass(f"Password of {username} (hidden): ")
    conn = get_connection("app")
    try:
        user = login(conn, username, password)
    except LoginError:
        conn.close()
        raise
    if user.role != role:
        logout(conn)
        conn.close()
        raise SystemExit(f"{username} is a {user.role}, not a {role}.")
    return conn, user


def open_page(conn, user) -> AppTest:
    at = AppTest.from_file(PAGE, default_timeout=120)
    at.session_state["tis_conn"] = NoCommit(conn)
    at.session_state["tis_user"] = user
    return at.run()


def texts(elements) -> str:
    return " | ".join(str(e.value) for e in elements)


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += bool(ok)
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{str(detail)[:120 if ok else 1500]}")

    def status(conn, team_id, pid) -> str:
        df = squad_data.squad(conn, team_id)
        return df.set_index("player_id").status[pid]

    # ================================================================ COACH
    conn, coach = sign_in("COACH", "arsenal.coach")
    try:
        lines.append(f"=== as COACH {coach.username} (club {coach.team_id}) ===")
        at = open_page(conn, coach)
        report(not at.exception, "page opens for the coach", texts(at.exception))
        report(any("Your club: **Arsenal**" in c.value for c in at.caption)
               and "sq_club" not in [s.key for s in at.selectbox],
               "coach is fixed to their own club (Arsenal)")
        report([t.label for t in at.tabs] == ["Squad", "Alerts", "Injuries", "Fitness", "Scout reports"],
               "coach tabs: squad, alerts, injuries, fitness, reports", [t.label for t in at.tabs])
        club_alerts = squad_data.alerts(conn, coach.team_id)
        n_open = int((club_alerts.status == "OPEN").sum())
        shown = sum(1 for w in list(at.warning) + list(at.error) if "losing streak" in w.value or "workload" in w.value)
        report(shown == n_open and (n_open > 0 or any("No open alert" in x.value for x in at.success)),
               "alerts tab: the club's open alerts, as Oracle lists them", f"{n_open} open")
        squad = at.dataframe[0].value
        report(len(squad) > 0, "squad table shows the current players", f"{len(squad)} players")

        # -- injuries ---------------------------------------------------------
        pid = at.selectbox(key="sq_inj_player").value
        before = status(conn, coach.team_id, pid)
        at.text_input(key="sq_inj_type").set_value("TEST hamstring strain")
        at.button(key="sq_inj_save").click().run()
        report(any("is now INJURED" in s.value for s in at.success) and status(conn, coach.team_id, pid) == "INJURED",
               "record an injury -> player becomes INJURED", f"{before} -> {status(conn, coach.team_id, pid)}")

        at.selectbox(key="sq_inj_player").set_value(pid)
        at.text_input(key="sq_inj_type").set_value("TEST knee")
        at.button(key="sq_inj_save").click().run()
        report(any("ORA-20003" in e.value and "already has an open injury" in e.value for e in at.error),
               "second open injury -> Oracle refuses (ORA-20003)", texts(at.error))

        at.text_input(key="sq_inj_type").set_value("TEST ankle")
        at.date_input(key="sq_inj_start").set_value(TODAY + timedelta(days=1))
        at.button(key="sq_inj_save").click().run()
        report(any("cannot be in the future" in e.value for e in at.error),
               "injury starting tomorrow -> Oracle refuses", texts(at.error))

        # pick the TEST injury: real open injuries of the club are listed too
        inj = squad_data.injuries(conn, coach.team_id)
        mine = inj[(inj.player_id == pid) & (inj.injury_status == "OPEN")]
        iid = int(mine.injury_id.iloc[0])
        offered = at.selectbox(key="sq_close_id").options
        report(any(mine.full_name.iloc[0] in o and "TEST hamstring" in o for o in offered),
               "the close form offers the injury just recorded", f"injury {iid}; {len(offered)} open in the club")
        at.selectbox(key="sq_close_id").set_value(iid)
        at.button(key="sq_close_save").click().run()
        report(any(f"Injury {iid} closed" in s.value for s in at.success) and status(conn, coach.team_id, pid) == "AVAILABLE",
               "close the injury -> AVAILABLE again",
               f"{status(conn, coach.team_id, pid)} | success: {texts(at.success)} | error: {texts(at.error)} "
               f"| exception: {texts(at.exception)}")

        # -- fitness -------------------------------------------------------------
        at.selectbox(key="sq_fit_player").set_value(pid)
        at.slider(key="sq_fit_score").set_value(85)
        at.button(key="sq_fit_save").click().run()
        fit = squad_data.fitness(conn, coach.team_id)
        report(any("scored 85/100" in s.value for s in at.success)
               and ((fit.player_id == pid) & (fit.fitness_score == 85)).any(),
               "record fitness 85 -> shown in the assessments", f"{len(fit)} assessment(s)")

        at.selectbox(key="sq_fit_player").set_value(pid)
        at.button(key="sq_fit_save").click().run()
        report(any("already has a fitness assessment" in e.value for e in at.error),
               "second assessment the same day -> Oracle refuses", texts(at.error))

        report("sq_rep_save" not in [b.key for b in at.button], "coach gets no scout-report form")

        # -- the database, not the page, keeps the coach to their club -------------
        rival = squad_data.squad(conn, next(t for t in squad_data.clubs(conn).team_id if t != coach.team_id))
        try:
            call_function(NoCommit(conn), f"{PKG}.record_fitness", int, [int(rival.player_id[0]), TODAY, 70, None])
            report(False, "fitness for ANOTHER club's player -> refused", "accepted!")
        except BusinessError as exc:
            report(exc.code == 20002, "fitness for ANOTHER club's player -> refused", f"ORA-{exc.code}: {exc.message}")
    finally:
        conn.rollback()
        logout(conn)
        conn.close()
    lines.append("    (coach test data rolled back)")

    # ================================================================ SCOUT
    conn, scout = sign_in("SCOUT", "first.scout")
    try:
        lines.append(f"=== as SCOUT {scout.username} ===")
        at = open_page(conn, scout)
        report(not at.exception, "page opens for the scout", texts(at.exception))
        report([t.label for t in at.tabs] == ["Squad", "Scout reports"],
               "scout tabs: no injuries or fitness (medical)", [t.label for t in at.tabs])
        clubs = at.selectbox(key="sq_club").options
        report(len(clubs) > 1, "scout may choose any club", f"{len(clubs)} clubs to choose from")

        pid = at.selectbox(key="sq_rep_player").value
        mid = at.selectbox(key="sq_rep_match").value
        before = len(squad_data.scout_reports(conn, at.selectbox(key="sq_club").value))
        at.slider(key="sq_rep_grade").set_value(8)
        at.button(key="sq_rep_save").click().run()
        after = len(squad_data.scout_reports(conn, at.selectbox(key="sq_club").value))
        report(any("graded 8/10" in s.value for s in at.success) and after == before + 1,
               "grade a player 8/10 for their latest match", f"match {mid}, reports {before} -> {after}")

        at.selectbox(key="sq_rep_player").set_value(pid)
        at.selectbox(key="sq_rep_match").set_value(mid)
        at.button(key="sq_rep_save").click().run()
        report(any("already graded" in e.value for e in at.error),
               "same player and match again -> Oracle refuses", texts(at.error))

        try:
            call_function(NoCommit(conn), f"{PKG}.record_injury", int, [int(pid), "TEST", TODAY, None, None])
            report(False, "scout records an injury -> refused", "accepted!")
        except BusinessError as exc:
            report(exc.code == 20002, "scout records an injury -> refused", f"ORA-{exc.code}: {exc.message}")
    finally:
        conn.rollback()
        logout(conn)
        conn.close()
    lines.append("    (scout test data rolled back)")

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
