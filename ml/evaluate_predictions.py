"""Score the stored predictions against what really happened (Phase 9).

Every prediction in V_MATCH_PREDICTIONS whose match has since been PLAYED
is compared with the real result, and with the bookmakers' probabilities
for the same matches:

    accuracy   share of matches where the most likely outcome happened
    log-loss   how much probability was put on what happened (lower = better;
               1.0986 = knowing nothing, 1/3 each)
    MAE        mean absolute error of expected goals / cards

These are LIVE results: the predictions were saved before the results
were loaded (Task 9.3b, then 9.3c), so the model could not have seen them.

Read-only (connects as TACTICAL_APP, no login needed). Run from the
project root (venv active):
    python -m ml.evaluate_predictions
Evidence: docs/evidence/phase9/evaluate_predictions.txt (appended per run)
"""

from __future__ import annotations

import math
import sys
from datetime import datetime
from pathlib import Path

import pandas as pd

from database.connection import get_connection

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase9" / "evaluate_predictions.txt"
EPS = 1e-15                  # a probability of exactly 0 would make log-loss infinite

_SQL = """
    SELECT match_id, match_date, country, competition_name, home_team, away_team, result,
           home_goals, away_goals, actual_cards,
           prob_home_win, prob_draw, prob_away_win, predicted_result,
           market_home, market_draw, market_away, market_pick,
           exp_total_goals, exp_total_cards
    FROM   tactical_admin.v_match_predictions
    WHERE  result IS NOT NULL
"""


def prob_of_outcome(row, h: str, d: str, a: str) -> float:
    return {"H": row[h], "D": row[d], "A": row[a]}[row["result"]]


def score(df: pd.DataFrame, h: str, d: str, a: str, pick: str) -> tuple[float, float]:
    """(accuracy, log-loss) of one set of probabilities on the matches in df."""
    p = df.apply(prob_of_outcome, axis=1, args=(h, d, a)).astype(float).clip(EPS, 1)
    return float((df[pick] == df["result"]).mean()), float(-(p.map(math.log)).mean())


def load(conn) -> pd.DataFrame:
    with conn.cursor() as cur:
        cur.execute(_SQL)
        cols = [c[0].lower() for c in cur.description]
        df = pd.DataFrame(cur.fetchall(), columns=cols)
    num = ["home_goals", "away_goals", "actual_cards", "prob_home_win", "prob_draw", "prob_away_win",
           "market_home", "market_draw", "market_away", "exp_total_goals", "exp_total_cards"]
    df[num] = df[num].astype(float)
    return df


def main() -> int:
    with get_connection("app") as conn:
        df = load(conn)
    out = [f"=== Live evaluation of stored predictions {datetime.now():%Y-%m-%d %H:%M:%S} ==="]
    res = df.dropna(subset=["prob_home_win"])
    if res.empty:
        print("No predicted match has a result yet - load results first (Task 9.3c).")
        return 1
    out.append(f"{len(res)} predicted matches now played ({res.match_date.min():%Y-%m-%d} .. "
               f"{res.match_date.max():%Y-%m-%d}), {res.competition_name.nunique()} competitions")
    dist = res.result.value_counts(normalize=True)
    out += [f"what happened: home wins {dist.get('H', 0):.1%}, draws {dist.get('D', 0):.1%}, "
            f"away wins {dist.get('A', 0):.1%}", ""]

    both = res.dropna(subset=["market_home"])
    m_acc, m_ll = score(both, "prob_home_win", "prob_draw", "prob_away_win", "predicted_result")
    k_acc, k_ll = score(both, "market_home", "market_draw", "market_away", "market_pick")
    third = math.log(3)
    out += ["MATCH RESULT (same matches for both)",
            f"  {'':30}{'accuracy':>10}{'log-loss':>10}",
            f"  {'our model':30}{m_acc:10.1%}{m_ll:10.4f}",
            f"  {'bookmakers':30}{k_acc:10.1%}{k_ll:10.4f}",
            f"  {'knowing nothing (1/3 each)':30}{'':>10}{third:10.4f}",
            f"  matches: {len(both)}; model and market picked the same outcome in "
            f"{(both.predicted_result == both.market_pick).mean():.0%} of them; "
            f"draws predicted by the model: {(both.predicted_result == 'D').sum()}", ""]

    goals = df.dropna(subset=["exp_total_goals"])
    actual_goals = goals.home_goals + goals.away_goals
    cards = df.dropna(subset=["exp_total_cards", "actual_cards"])
    out += ["GOALS AND CARDS (mean absolute error per match)",
            f"  total goals: MAE {(goals.exp_total_goals - actual_goals).abs().mean():.2f} on {len(goals)} matches "
            f"(predicted {goals.exp_total_goals.mean():.2f}/match, actual {actual_goals.mean():.2f})",
            f"  total cards: MAE {(cards.exp_total_cards - cards.actual_cards).abs().mean():.2f} on {len(cards)} matches "
            f"(predicted {cards.exp_total_cards.mean():.2f}/match, actual {cards.actual_cards.mean():.2f})", ""]

    out += ["BY COMPETITION (result accuracy)",
            f"  {'country':<12}{'competition':<20}{'matches':>8}{'model':>8}{'market':>8}"]
    for (country, comp), g in both.groupby(["country", "competition_name"]):
        out.append(f"  {country:<12}{comp:<20}{len(g):>8}{(g.predicted_result == g.result).mean():>8.0%}"
                   f"{(g.market_pick == g.result).mean():>8.0%}")
    out += ["", "Note: one round of matches is a small sample - expect large swings from week to week.",
            "The held-out test of Task 9.2 (29,068 matches) remains the reliable measure.", "=== done ==="]

    text = "\n".join(out)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    with EVIDENCE.open("a", encoding="utf-8") as fh:
        fh.write(text + "\n\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
