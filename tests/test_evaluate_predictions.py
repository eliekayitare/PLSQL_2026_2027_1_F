"""The scoring formula of ml/evaluate_predictions.py, checked by hand (Phase 9).

Three made-up matches (input to the formula only - nothing is stored):
    result  H/D/A probabilities   pick
    H       0.5 / 0.3 / 0.2       H   (correct)   p(outcome) = 0.5
    D       0.6 / 0.3 / 0.1       H   (wrong)     p(outcome) = 0.3
    A       0.2 / 0.2 / 0.6       A   (correct)   p(outcome) = 0.6
accuracy = 2/3
log-loss = -(ln 0.5 + ln 0.3 + ln 0.6) / 3
         = -(-0.69315 - 1.20397 - 0.51083) / 3 = 2.40795 / 3 = 0.80265

Run from the project root (venv active):
    python -m tests.test_evaluate_predictions
"""

from __future__ import annotations

import math
import sys

import pandas as pd

from ml.evaluate_predictions import score


def main() -> int:
    df = pd.DataFrame({
        "result": ["H", "D", "A"],
        "ph": [0.5, 0.6, 0.2], "pd": [0.3, 0.3, 0.2], "pa": [0.2, 0.1, 0.6],
        "pick": ["H", "H", "A"],
    })
    acc, ll = score(df, "ph", "pd", "pa", "pick")
    by_hand = -(math.log(0.5) + math.log(0.3) + math.log(0.6)) / 3
    checks = [
        (math.isclose(acc, 2 / 3), "accuracy = 2 of 3 picks right", f"{acc:.4f}"),
        (math.isclose(ll, by_hand), "log-loss = mean of -ln(p of what happened)", f"{ll:.5f} (by hand {by_hand:.5f})"),
        (math.isclose(score(df.assign(ph=1/3, pd=1/3, pa=1/3), "ph", "pd", "pa", "pick")[1], math.log(3)),
         "1/3 each = log-loss ln 3 = 1.0986 (knowing nothing)", f"{math.log(3):.4f}"),
        (score(df.assign(ph=[1.0, 0.0, 0.0], pd=[0.0, 1.0, 0.0], pa=[0.0, 0.0, 1.0]), "ph", "pd", "pa", "pick")[1] < 1e-9,
         "certain and right = log-loss 0", "0"),
    ]
    for ok, name, detail in checks:
        print(f"{'PASS' if ok else 'FAIL'}  {name:<52}{detail}")
    failed = sum(not ok for ok, _, _ in checks)
    print(f"=== Result: {len(checks) - failed} passed, {failed} failed ===")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
