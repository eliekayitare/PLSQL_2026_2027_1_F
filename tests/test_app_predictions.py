"""The Predictions page on the real data (Phase 11), with AppTest.

No sign-in needed: predictions are the same for every user and are read
through the app account. Every number on the page is checked against an
independent query or the Phase 9 evaluation. Nothing is written.

Run from the project root (venv active):
    python -m tests.test_app_predictions
Evidence: docs/evidence/phase11/test_app_predictions.txt
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

from streamlit.testing.v1 import AppTest

from database.connection import get_connection
from ml.evaluate_predictions import load, score
from webapp.navigation import ALL, pages_for_role

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase11" / "test_app_predictions.txt"
PAGE = str(ROOT / "app_pages" / "predictions.py")


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str = "") -> None:
        nonlocal passed, failed
        passed += bool(ok)
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{detail}")

    with get_connection("app") as conn, conn.cursor() as cur:
        cur.execute("""SELECT COUNT(*), COUNT(CASE WHEN country = 'England' AND competition_name = 'Premier League'
                                                  THEN 1 END)
                       FROM tactical_admin.v_match_predictions WHERE match_status = 'SCHEDULED'""")
        n_all, n_pl = cur.fetchone()
        record = load(conn)

    at = AppTest.from_file(PAGE, default_timeout=180).run()
    report(not at.exception and [t.label for t in at.tabs] == ["Upcoming fixtures", "Track record", "Models"],
           "page opens with its three tabs")

    table = at.dataframe[0].value
    report(at.selectbox(key="pr_comp").value == "Premier League · England" and len(table) == n_pl,
           "opens on the Premier League fixtures", f"{len(table)} of {n_pl}")
    sums = table[["prob_home_win", "prob_draw", "prob_away_win"]].sum(axis=1)
    msums = table[["market_home", "market_draw", "market_away"]].sum(axis=1)
    report(((sums - 1).abs() < 0.002).all() and ((msums - 1).abs() < 0.002).all(),
           "model and market probabilities each add up to 100%",
           f"model {sums.min():.4f}-{sums.max():.4f}, market {msums.min():.4f}-{msums.max():.4f}")

    spec = json.loads(at.get("plotly_chart")[0].proto.spec)
    names = [t["name"] for t in spec["data"]]
    report(names == ["Our model", "Bookmakers"], "fixture chart: model next to the bookmakers", ", ".join(names))

    at.selectbox(key="pr_comp").set_value("All competitions").run()
    report(len(at.dataframe[0].value) == n_all, "all competitions -> every scheduled prediction",
           f"{len(at.dataframe[0].value)} of {n_all}")

    acc, ll = score(record, "prob_home_win", "prob_draw", "prob_away_win", "predicted_result")
    m_acc, m_ll = score(record, "market_home", "market_draw", "market_away", "market_pick")
    shown = {m.label: m.value for m in at.metric}
    report(shown["Model: right result"] == f"{acc:.1%}" and shown["Bookmakers: right result"] == f"{m_acc:.1%}",
           "track record: accuracy = Phase 9 evaluation",
           f"model {shown['Model: right result']}, bookmakers {shown['Bookmakers: right result']}")
    report(shown["Model log-loss"] == f"{ll:.4f}" and shown["Bookmakers log-loss"] == f"{m_ll:.4f}",
           "track record: log-loss = Phase 9 evaluation",
           f"model {shown['Model log-loss']}, bookmakers {shown['Bookmakers log-loss']}")

    per = at.dataframe[1].value
    report(int(per.matches.sum()) == len(record) and len(at.dataframe[2].value) == len(record),
           "per competition and match lists cover every scored match", f"{len(record)} matches")

    models = at.dataframe[3].value
    report(sorted(models.target) == ["MATCH_RESULT", "TOTAL_CARDS", "TOTAL_GOALS"],
           "models tab: the three active models", ", ".join(f"{t} #{i}" for t, i in zip(models.target, models.model_id)))

    report(all("Predictions" in [p.title for ps in pages_for_role(r).values() for p in ps] for r in ALL),
           "every role has the Predictions page")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
