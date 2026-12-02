"""The League & analytics page on the real data (Phase 11), with AppTest.

Run from the project root (venv active):
    python -m tests.test_app_league
Evidence: docs/evidence/phase11/test_app_league.txt
"""

from __future__ import annotations

import sys
from pathlib import Path

from streamlit.testing.v1 import AppTest

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase11" / "test_app_league.txt"
PAGE = str(ROOT / "app_pages" / "league.py")


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<56}{detail}")

    at = AppTest.from_file(PAGE, default_timeout=120).run()
    chosen = (at.selectbox(key="lg_country").value, at.selectbox(key="lg_comp").value)
    report(not at.exception and chosen == ("England", "Premier League"), "opens on the English Premier League",
           f"{chosen[0]} / {chosen[1]} / {at.selectbox(key='lg_season').value}")

    at.selectbox(key="lg_season").select("2015/16").run()
    t = at.dataframe[0].value
    report(len(t) == 20 and t.iloc[0].team_name == "Leicester" and int(t.iloc[0].points) == 81,
           "2015/16: Leicester champions on 81 points", f"{t.iloc[0].team_name} {t.iloc[0].points}, {len(t)} teams")
    report(int(t.won.sum()) == int(t.lost.sum()) and int(t.goals_for.sum()) == int(t.goals_against.sum()),
           "table is consistent: wins = losses, goals for = against")

    for view in ["Title race", "Home advantage", "Discipline", "Referees"]:
        at.segmented_control(key="lg_view").set_value(view).run()
        report(not at.exception and len(at.get("plotly_chart")) == 1, f"{view}: chart drawn, no error")

    at.segmented_control(key="lg_view").set_value("Table").run()
    at.selectbox(key="lg_country").select("Brazil").run()
    season = at.selectbox(key="lg_season").value
    report(at.selectbox(key="lg_comp").value == "Serie A" and "/" not in season,
           "new country resets competition and season", f"Serie A {season} (calendar year)")
    at.segmented_control(key="lg_view").set_value("Discipline").run()
    report(len(at.get("plotly_chart")) == 0 and any("no card statistics" in i.value for i in at.info),
           "no card data -> says so instead of an empty chart")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
