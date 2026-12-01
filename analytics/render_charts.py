"""Render the Phase 8 charts into one HTML page (evidence for requirement 9).

Reads the analytical views as TACTICAL_APP and writes
docs/evidence/phase8/charts.html - open it in a browser (hover works).

Run from the project root (venv active):
    python -m analytics.render_charts
"""

from __future__ import annotations

import sys
from datetime import datetime
from pathlib import Path

from analytics import charts
from database.connection import get_connection

OUT = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase8" / "charts.html"
SEASON = "2025/26"


def main() -> int:
    with get_connection("app") as conn:
        home = charts.load_home_advantage(conn)
        race = charts.load_title_race(conn, SEASON)
        refs = charts.load_referee_strictness(conn)
        disc = charts.load_team_discipline(conn, SEASON)

    figures = [
        charts.title_race_chart(race, SEASON),
        charts.home_advantage_chart(home),
        charts.referee_chart(refs),
        charts.discipline_chart(disc, SEASON),
    ]
    parts = [fig.to_html(full_html=False, include_plotlyjs="cdn" if i == 0 else False,
                         config={"displaylogo": False})
             for i, fig in enumerate(figures)]
    html = f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Tactical Intelligence System - charts</title>
<style>
  body {{ font-family: system-ui, -apple-system, "Segoe UI", sans-serif; background: #f9f9f9;
          color: #191919; margin: 0; padding: 24px; }}
  .card {{ background: #ffffff; border: 1px solid rgba(11,11,11,0.10); border-radius: 8px;
          padding: 12px; margin: 0 auto 24px; max-width: 1000px; }}
  h1 {{ max-width: 1000px; margin: 0 auto 4px; font-size: 22px; }}
  p.note {{ max-width: 1000px; margin: 0 auto 20px; color: #666666; }}
</style></head><body>
<h1>Tactical Intelligence System - analytical charts</h1>
<p class="note">Generated {datetime.now():%Y-%m-%d %H:%M} from the Oracle analytical views
(read as TACTICAL_APP). Source data: football-data.co.uk and Transfermarkt (CC0).</p>
{''.join(f'<div class="card">{p}</div>' for p in parts)}
</body></html>"""
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(html, encoding="utf-8")

    print(f"title race  : {race['team_name'].nunique()} teams, {int(race['matchday'].max())} matchdays; "
          + ", ".join(f"{t} {int(g['points'].iloc[-1])}" for t, g in race.groupby('team_name', sort=False)))
    r2021 = home[home["season_label"] == "2020/21"].iloc[0]
    print(f"home adv.   : {len(home)} seasons; 2020/21 home {r2021['home_win_pct']}% vs away {r2021['away_win_pct']}%")
    print(f"referees    : {len(refs)} (top: {refs.iloc[0]['referee_name']} {refs.iloc[0]['yellows_per_match']})")
    print(f"discipline  : {len(disc)} clubs (most booked: {disc.iloc[0]['team_name']} {disc.iloc[0]['yellows_per_match']})")
    print(f"written     : {OUT.relative_to(OUT.parent.parent.parent.parent)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
