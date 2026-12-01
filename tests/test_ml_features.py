"""Tests for ml/features.py on the real matches (Phase 9).

The key test is the LEAKAGE test: we scramble every result from
1 July 2024 on (home and away scores swapped) and rebuild the features.
If any feature of a match played up to that day changes, the feature
builder is looking into the future. The scrambled copy lives only in
memory; nothing is written to the database.

Run from the project root (venv active):
    python -m tests.test_ml_features
Evidence: docs/evidence/phase9/test_ml_features.txt
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
import pandas as pd

from database.connection import get_connection
from ml.features import ELO_HOME, ELO_START, REST_CAP, build_features, load_matches

EVIDENCE = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "phase9" / "test_ml_features.txt"
CUTOFF = pd.Timestamp("2024-07-01")
FEATURE_COLS = ["h_n", "a_n", "elo_home", "elo_away", "elo_diff", "h_ppg5", "a_ppg5", "h_gf10", "h_ga10",
                "a_gf10", "a_ga10", "h_rest", "a_rest", "h_cards10", "a_cards10", "ref_cards",
                "league_goals", "league_cards"]


def same(a: pd.DataFrame, b: pd.DataFrame) -> bool:
    return np.allclose(a[FEATURE_COLS].to_numpy(float), b[FEATURE_COLS].to_numpy(float), equal_nan=True)


def main() -> int:
    lines, passed, failed = [], 0, 0

    def report(ok: bool, name: str, detail: str) -> None:
        nonlocal passed, failed
        passed += ok
        failed += not ok
        lines.append(f"{'PASS' if ok else 'FAIL'}  {name:<58}{detail}")

    with get_connection("app") as conn:
        matches = load_matches(conn)
    feats, ratings = build_features(matches)
    lines.append(f"=== feature tests on {len(matches):,} real matches ===")

    # 1. no leakage: change the future, the past must not move
    future = matches.match_date >= CUTOFF
    scrambled = matches.copy()
    scrambled.loc[future, ["home_goals", "away_goals"]] = matches.loc[future, ["away_goals", "home_goals"]].to_numpy()
    scrambled.loc[future, "result"] = matches.loc[future, "result"].map({"H": "A", "A": "H", "D": "D"})
    feats2, _ = build_features(scrambled)
    upto = feats.match_date <= CUTOFF
    report(same(feats[upto], feats2[upto]), "future results changed -> earlier features identical",
           f"{upto.sum():,} matches up to {CUTOFF.date()}")
    after = feats.match_date > CUTOFF + pd.Timedelta(days=30)
    report(not same(feats[after], feats2[after]), "...and later features do change (test can detect)",
           f"{after.sum():,} matches after")

    # 2. a match's OWN result never enters its own features
    own = matches.copy()
    last = own.index[-1]
    own.loc[last, ["home_goals", "away_goals", "result"]] = [9, 0, "H"]
    feats3, _ = build_features(own)
    report(same(feats.tail(1), feats3.tail(1)), "a match's own score does not change its features",
           f"match_id {matches.loc[last, 'match_id']}")

    # 3. Elo is zero-sum: rating points move between teams, never appear
    total, expected = sum(ratings.values()), ELO_START * len(ratings)
    report(math.isclose(total, expected, abs_tol=1e-6), "Elo points are conserved (zero-sum)",
           f"{len(ratings):,} teams, mean {total / len(ratings):.6f}")

    # 4. a debut has no history and the start rating
    debut = feats[(feats.h_n == 0) & (feats.a_n == 0)]
    ok = len(debut) > 0 and (debut.elo_diff == ELO_HOME / 100).all() and debut.h_ppg5.isna().all()
    report(ok, "two debutants: start rating, home bonus only, no form", f"{len(debut):,} matches")

    # 5. recompute one real match by hand with pandas, independently of the loop
    row = feats[(feats.h_n >= 10)].iloc[-1]
    team = matches.loc[matches.match_id == row.match_id, "home_team_id"].iloc[0]
    before = matches[((matches.home_team_id == team) | (matches.away_team_id == team))
                     & (matches.match_date < row.match_date)].sort_values(["match_date", "match_id"]).tail(10)
    home = before.home_team_id == team
    scored = np.where(home, before.home_goals, before.away_goals)
    conceded = np.where(home, before.away_goals, before.home_goals)
    points = np.where(scored > conceded, 3, np.where(scored == conceded, 1, 0))
    hand = (points[-5:].mean(), scored.mean(), conceded.mean())
    ok = np.allclose(hand, (row.h_ppg5, row.h_gf10, row.h_ga10))
    report(ok, "form/goals of a real match recomputed by hand",
           f"match {row.match_id}: ppg5 {hand[0]:.2f}, gf10 {hand[1]:.2f}, ga10 {hand[2]:.2f}")

    # 6. ranges
    mkt = feats.dropna(subset=["mkt_h"])
    report(np.allclose(mkt.mkt_h + mkt.mkt_d + mkt.mkt_a, 1), "bookmaker probabilities sum to 1 (margin removed)",
           f"{len(mkt):,} matches with odds")
    report(feats.h_rest.between(0, REST_CAP).all() and feats.a_rest.between(0, REST_CAP).all(),
           f"rest days between 0 and {REST_CAP}", f"min {feats[['h_rest', 'a_rest']].min().min():.0f}")

    lines.append(f"=== Result: {passed} passed, {failed} failed ===")
    text = "\n".join(lines)
    print(text)
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
