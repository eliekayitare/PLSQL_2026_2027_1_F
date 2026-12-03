"""The Lineups page as a real COACH (Phase 11), with AppTest.

Walks through every lineup rule Oracle enforces, on the club's real squad
and its real upcoming fixture. You type the coach's password (hidden); it is
never stored. Everything saved is ROLLED BACK at the end (the page's commits
are switched off for the test, as in test_app_squad), so no test lineup or
test injury stays. Needs a SCHEDULED match of the coach's club: load the
week's fixtures first (Phase 9 weekly routine).

Run from the project root (venv active):
    python -m tests.test_app_lineups
Evidence: docs/evidence/phase11/test_app_lineups.txt
"""

from __future__ import annotations

import sys
from datetime import date
from pathlib import Path

from streamlit.testing.v1 import AppTest

from database.auth import LoginError, logout
from database.calls import BusinessError, call_function, call_procedure
from tests.test_app_squad import NoCommit, sign_in, texts
from webapp import lineup_data, squad_data
from webapp.navigation import pages_for_role

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase11" / "test_app_lineups.txt"
PAGE = str(ROOT / "app_pages" / "lineups.py")
SQUAD_PKG = "tactical_admin.tis_squad_pkg"
LINEUP_PKG = lineup_data.LINEUP_PKG


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += bool(ok)
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{str(detail)[:120 if ok else 1500]}")

    def metrics(at) -> dict:
        return {m.label: m.value for m in at.metric}

    def refused_with(at, text: str) -> bool:
        return any(text in e.value for e in at.error)

    titles = [p.title for ps in pages_for_role("SCOUT").values() for p in ps]
    report("Lineups" not in titles, "a scout has no Lineups page in the menu", ", ".join(titles))

    conn, coach = sign_in("COACH", "arsenal.coach")
    nc = NoCommit(conn)
    try:
        lines.append(f"=== as COACH {coach.username} (club {coach.team_id}) ===")
        upcoming = lineup_data.upcoming_matches(conn, coach.team_id)
        if upcoming.empty:
            report(False, "the club has a SCHEDULED match", "none: load this week's fixtures first")
            return finish(lines, passed, failed)
        fixture = upcoming.iloc[0]
        report(True, "the club has a SCHEDULED match", f"{fixture.home_team} v {fixture.away_team}, "
                                                       f"{fixture.match_date:%d %b %Y}")

        at = AppTest.from_file(PAGE, default_timeout=180)
        at.session_state["tis_conn"] = nc
        at.session_state["tis_user"] = coach
        at.run()
        report(not at.exception, "page opens for the coach", texts(at.exception))

        # -- 1. a draft for the real fixture ------------------------------------
        at.selectbox(key="lu_new_match").set_value(int(fixture.match_id))
        at.button(key="lu_create").click().run()
        lu1 = at.selectbox(key="lu_id").value
        report(any("created as a DRAFT" in s.value for s in at.success) and metrics(at)["Starters"] == "0 / 11",
               "create a DRAFT for the fixture (4-3-3 Attacking)", f"lineup {lu1}: {metrics(at)}")

        # -- 2. Rule 5: an injured player cannot be picked (ORA-20004) ------------
        squad = squad_data.squad(conn, coach.team_id)
        available = squad[squad.status == "AVAILABLE"]
        hurt = int(available[available.position == "ATTACK"].player_id.iloc[-1])
        hurt_name = squad.set_index("player_id").full_name[hurt]
        injury = call_function(nc, f"{SQUAD_PKG}.record_injury", int, [hurt, "TEST knock", date.today(), None, None])
        at.run()
        at.selectbox(key="lu_add_player").set_value(hurt)
        at.button(key="lu_add").click().run()
        report(refused_with(at, "ORA-20004") and refused_with(at, "INJURED"),
               "Rule 5: injured player refused (ORA-20004)", texts(at.error))

        # -- 3. fill, then the confirm checks one by one ------------------------
        at.button(key="lu_fill").click().run()
        picked = lineup_data.lineup_players(conn, lu1)
        report(metrics(at)["Starters"] == "11 / 11" and hurt not in set(picked.player_id),
               "fill empty slots -> 11 available starters", f"{len(picked)} players, {hurt_name} left out")

        keeper = int(picked[picked.slot_no == 1].player_id.iloc[0])
        at.selectbox(key="lu_remove_player").set_value(keeper)
        at.button(key="lu_remove").click().run()
        at.button(key="lu_confirm").click().run()
        report(refused_with(at, "exactly 11 starters (has 10)"),
               "confirm with 10 starters -> refused", texts(at.error))

        outfield = squad[(squad.status == "AVAILABLE") & (squad.position != "GOALKEEPER")
                         & ~squad.player_id.isin(lineup_data.lineup_players(conn, lu1).player_id)]
        at.selectbox(key="lu_add_player").set_value(int(outfield.player_id.iloc[0]))
        at.selectbox(key="lu_add_slot").set_value(1)
        at.button(key="lu_add").click().run()
        at.button(key="lu_confirm").click().run()
        report(refused_with(at, "goalkeeper slot must hold a GOALKEEPER"),
               "outfield player in goal -> confirm refused", texts(at.error))

        at.selectbox(key="lu_remove_player").set_value(int(outfield.player_id.iloc[0]))
        at.button(key="lu_remove").click().run()
        at.button(key="lu_fill").click().run()
        at.button(key="lu_confirm").click().run()
        report(any("CONFIRMED" in s.value for s in at.success) and metrics(at)["Status"] == "CONFIRMED",
               "keeper back in goal -> lineup CONFIRMED", f"{metrics(at)} {texts(at.error)}")
        report("lu_add" not in [b.key for b in at.button], "a confirmed lineup shows no editing forms")
        try:
            call_procedure(nc, f"{LINEUP_PKG}.remove_player", [lu1, keeper])
            report(False, "changing a CONFIRMED lineup -> refused", "accepted!")
        except BusinessError as exc:
            report("already CONFIRMED" in exc.message, "changing a CONFIRMED lineup -> refused", exc.message)

        # -- 4. a second lineup: availability re-checked at confirm, one per match --
        at.selectbox(key="lu_new_match").set_value(int(fixture.match_id))
        at.button(key="lu_create").click().run()
        lu2 = at.selectbox(key="lu_id").value
        at.button(key="lu_fill").click().run()
        starter = int(lineup_data.lineup_players(conn, lu2).query("slot_no == 11").player_id.iloc[0])
        injury2 = call_function(nc, f"{SQUAD_PKG}.record_injury", int, [starter, "TEST late knock", date.today(), None, None])
        at.run()
        at.button(key="lu_confirm").click().run()
        report(refused_with(at, "ORA-20004"), "player injured AFTER being picked -> confirm refused",
               texts(at.error))
        call_procedure(nc, f"{SQUAD_PKG}.close_injury", [injury2, date.today()])
        at.run()
        at.button(key="lu_confirm").click().run()
        report(refused_with(at, "already has a CONFIRMED lineup"),
               "second confirmed lineup for the same match -> refused", texts(at.error))

        # -- 5. a practice draft cannot be confirmed ------------------------------
        at.selectbox(key="lu_new_match").set_value(0)                 # "Practice draft (no match)"
        at.button(key="lu_create").click().run()
        at.button(key="lu_confirm").click().run()
        report(refused_with(at, "practice draft"), "practice draft (no match) -> confirm refused", texts(at.error))

        mine = lineup_data.lineups(conn, coach.team_id)
        report(set(mine.team_name) == {squad_data.clubs(conn).set_index("team_id").team_name[coach.team_id]},
               "the coach sees only their own club's lineups", f"{len(mine)} lineup(s)")
        call_procedure(nc, f"{SQUAD_PKG}.close_injury", [injury, date.today()])
    finally:
        conn.rollback()
        logout(conn)
        conn.close()
    lines.append("    (test lineups and injuries rolled back)")
    return finish(lines, passed, failed)


def finish(lines: list[str], passed: int, failed: int) -> int:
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
