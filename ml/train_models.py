"""Train the three prediction models and register them in Oracle (Phase 9).

Honest evaluation: every model is trained on matches played BEFORE
1 July 2024 and tested on matches played from that date on (2024/25,
2025/26 and 2026/27 so far), which it has never seen. The test scores are
compared with simple baselines and, for match results, with the
bookmakers' own probabilities.

    MATCH_RESULT  logistic regression -> P(home win), P(draw), P(away win)
    TOTAL_GOALS   two Poisson regressions -> expected home and away goals
    TOTAL_CARDS   Poisson regression -> expected cards in the match

Registering needs an ADMIN signed in (TIS_ML_PKG.register_model checks
the RUN_MODELS permission), so the script asks for your app login.

Run from the project root (venv active):
    python -m ml.train_models --dry-run     train + report, write nothing
    python -m ml.train_models               train + report + register (asks for login)
Evidence: docs/evidence/phase9/train_models.txt
Models:   ml/models/<target>.joblib  (git-ignored; re-create by rerunning)
"""

from __future__ import annotations

import argparse
import getpass
import sys
from datetime import date, datetime
from pathlib import Path

import joblib
import numpy as np
import oracledb
import pandas as pd
from sklearn.linear_model import LogisticRegression, PoissonRegressor
from sklearn.metrics import accuracy_score, log_loss, mean_absolute_error
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

from database.auth import LoginError, login, logout
from database.connection import get_connection
from ml.features import (CARDS_FEATURES, GOALS_FEATURES, MIN_HISTORY, RESULT_FEATURES,
                         build_features, load_matches)

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "docs" / "evidence" / "phase9" / "train_models.txt"
MODEL_DIR = ROOT / "ml" / "models"
TEST_FROM = pd.Timestamp("2024-07-01")


def split(df: pd.DataFrame, features: list[str]) -> tuple[pd.DataFrame, pd.DataFrame]:
    usable = df.dropna(subset=features)
    return usable[usable.match_date < TEST_FROM], usable[usable.match_date >= TEST_FROM]


def period(part: pd.DataFrame) -> tuple[date, date]:
    return part.match_date.min().date(), part.match_date.max().date()


def train_result(df: pd.DataFrame, out: list[str]) -> dict:
    train, test = split(df, RESULT_FEATURES)
    model = make_pipeline(StandardScaler(), LogisticRegression(max_iter=1000))
    model.fit(train[RESULT_FEATURES], train.result)
    classes = list(model.classes_)                        # ['A', 'D', 'H']
    proba = model.predict_proba(test[RESULT_FEATURES])
    acc = accuracy_score(test.result, model.predict(test[RESULT_FEATURES]))
    ll = log_loss(test.result, proba, labels=classes)

    # baseline 1: always the training-period frequencies of H/D/A
    freq = train.result.value_counts(normalize=True).reindex(classes).to_numpy()
    ll_freq = log_loss(test.result, np.tile(freq, (len(test), 1)), labels=classes)
    acc_home = (test.result == "H").mean()
    # baseline 2: the bookmakers (only matches with odds; model scored on the same matches)
    odds = test.dropna(subset=["mkt_h"])
    mkt = odds[["mkt_a", "mkt_d", "mkt_h"]].to_numpy()
    mkt_acc = accuracy_score(odds.result, np.array(classes)[mkt.argmax(axis=1)])
    mkt_ll = log_loss(odds.result, mkt, labels=classes)
    p_odds = model.predict_proba(odds[RESULT_FEATURES])
    m_acc_odds = accuracy_score(odds.result, model.predict(odds[RESULT_FEATURES]))
    m_ll_odds = log_loss(odds.result, p_odds, labels=classes)

    out += [
        "MATCH_RESULT  (lower log-loss = better probabilities)",
        f"  train {len(train):,} matches {period(train)[0]} .. {period(train)[1]}"
        f" | test {len(test):,} matches {period(test)[0]} .. {period(test)[1]}",
        f"  {'':38}{'accuracy':>10}{'log-loss':>10}",
        f"  {'our model (all test matches)':38}{acc:10.4f}{ll:10.4f}",
        f"  {'always predict home win / H-D-A rates':38}{acc_home:10.4f}{ll_freq:10.4f}",
        f"  {f'our model ({len(odds):,} matches with odds)':38}{m_acc_odds:10.4f}{m_ll_odds:10.4f}",
        f"  {'bookmakers (same matches)':38}{mkt_acc:10.4f}{mkt_ll:10.4f}",
        "  coefficients for P(home win) (standardised features):",
        "    " + ", ".join(f"{f} {c:+.3f}" for f, c in
                           zip(RESULT_FEATURES, model[-1].coef_[classes.index("H")])),
        "",
    ]
    return {"target": "MATCH_RESULT", "model": model, "features": RESULT_FEATURES,
            "algorithm": "StandardScaler + multinomial LogisticRegression",
            "train": train, "test": test, "accuracy": acc, "log_loss": ll, "mae": None}


def train_goals(df: pd.DataFrame, out: list[str]) -> dict:
    train, test = split(df, GOALS_FEATURES)
    home = make_pipeline(StandardScaler(), PoissonRegressor(alpha=1e-4, max_iter=1000))
    away = make_pipeline(StandardScaler(), PoissonRegressor(alpha=1e-4, max_iter=1000))
    home.fit(train[GOALS_FEATURES], train.home_goals)
    away.fit(train[GOALS_FEATURES], train.away_goals)
    actual = test.home_goals + test.away_goals
    predicted = home.predict(test[GOALS_FEATURES]) + away.predict(test[GOALS_FEATURES])
    mae = mean_absolute_error(actual, predicted)
    mae_league = mean_absolute_error(actual, test.league_goals)
    out += [
        "TOTAL_GOALS  (mean absolute error in goals per match; lower = better)",
        f"  train {len(train):,} | test {len(test):,}",
        f"  our model (home + away Poisson)          MAE {mae:.4f}",
        f"  baseline: league average so far          MAE {mae_league:.4f}",
        f"  test matches: actual {actual.mean():.3f} goals/match, predicted {predicted.mean():.3f}",
        "",
    ]
    return {"target": "TOTAL_GOALS", "model": {"home": home, "away": away}, "features": GOALS_FEATURES,
            "algorithm": "StandardScaler + PoissonRegressor (home and away goals)",
            "train": train, "test": test, "accuracy": None, "log_loss": None, "mae": mae}


def train_cards(df: pd.DataFrame, out: list[str]) -> dict:
    data = df.dropna(subset=["total_cards"]).copy()
    # a referee with too little history takes the competition's average
    data["ref_cards"] = data.ref_cards.fillna(data.league_cards)
    train, test = split(data, CARDS_FEATURES)
    model = make_pipeline(StandardScaler(), PoissonRegressor(alpha=1e-4, max_iter=1000))
    model.fit(train[CARDS_FEATURES], train.total_cards)
    predicted = model.predict(test[CARDS_FEATURES])
    mae = mean_absolute_error(test.total_cards, predicted)
    mae_league = mean_absolute_error(test.total_cards, test.league_cards)
    out += [
        "TOTAL_CARDS  (mean absolute error in cards per match; lower = better)",
        f"  train {len(train):,} | test {len(test):,} (matches with card statistics)",
        f"  our model (Poisson)                      MAE {mae:.4f}",
        f"  baseline: league average so far          MAE {mae_league:.4f}",
        f"  test matches: actual {test.total_cards.mean():.3f} cards/match, predicted {predicted.mean():.3f}",
        "",
    ]
    return {"target": "TOTAL_CARDS", "model": model, "features": CARDS_FEATURES,
            "algorithm": "StandardScaler + PoissonRegressor",
            "train": train, "test": test, "accuracy": None, "log_loss": None, "mae": mae}


def register(conn: oracledb.Connection, fit: dict, stamp: str) -> tuple[str, int]:
    name = f"{fit['target'].lower().replace('_', '-')}-{stamp}"
    train_from, train_to = period(fit["train"])
    test_from, test_to = period(fit["test"])
    with conn.cursor() as cur:
        model_id = cur.callfunc("tactical_admin.tis_ml_pkg.register_model", int, [
            name, fit["target"], fit["algorithm"], ", ".join(fit["features"]),
            train_from, train_to, test_from, test_to, len(fit["train"]), len(fit["test"]),
            fit["accuracy"], fit["log_loss"], fit["mae"], "Y"])
    return name, model_id


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dry-run", action="store_true", help="train and report only; write nothing")
    args = parser.parse_args()

    out = [f"=== Model training {datetime.now():%Y-%m-%d %H:%M:%S}"
           f"{' (DRY RUN: nothing registered)' if args.dry_run else ''} ==="]
    with get_connection("app") as conn:
        matches = load_matches(conn)
        feats, _ = build_features(matches)
        played = feats[feats.result.notna()]
        trusted = played[(played.h_n >= MIN_HISTORY) & (played.a_n >= MIN_HISTORY)]
        out += [f"{len(matches):,} matches read from V_ML_MATCHES; {len(played):,} played; "
                f"{len(trusted):,} with >= {MIN_HISTORY} earlier matches for both teams", ""]

        fits = [train_result(trusted, out), train_goals(trusted, out), train_cards(trusted, out)]

        if not args.dry_run:
            print("\n".join(out))
            print("Registering the models needs an ADMIN app account.")
            username = input("Username: ").strip()
            password = getpass.getpass("Password: ")
            try:
                user = login(conn, username, password)
            except LoginError as exc:
                print(f"Login refused: {exc}")
                return 1
            finally:
                del password
            stamp = datetime.now().strftime("%Y%m%d-%H%M")
            try:
                registered = [register(conn, fit, stamp) for fit in fits]
                conn.commit()
            except oracledb.DatabaseError as exc:
                conn.rollback()
                print(f"Oracle refused the registration (nothing saved): {str(exc).splitlines()[0]}")
                return 1
            finally:
                logout(conn)
            MODEL_DIR.mkdir(parents=True, exist_ok=True)
            out.append(f"Registered by {user.username} ({user.role}) and activated:")
            for fit, (name, model_id) in zip(fits, registered):
                joblib.dump({"model_id": model_id, "model_name": name, "target": fit["target"],
                             "features": fit["features"], "model": fit["model"]},
                            MODEL_DIR / f"{fit['target'].lower()}.joblib")
                out.append(f"  model_id {model_id:<4} {name}")

    out.append("=== done ===")
    text = "\n".join(out)
    print(text if args.dry_run else "\n".join(out[-len(fits) - 2:]))
    EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
    if not args.dry_run:
        EVIDENCE.write_text(text + "\n", encoding="utf-8")
    return 0


if __name__ == "__main__":
    sys.exit(main())
