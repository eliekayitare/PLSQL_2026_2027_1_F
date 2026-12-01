"""Predict every SCHEDULED match with the active models (Phase 9).

For each fixture the features are built exactly as in training, from the
matches played BEFORE it (ml/features.py), then:
    MATCH_RESULT  model -> P(home win), P(draw), P(away win)
    TOTAL_GOALS   model -> expected home and away goals
    TOTAL_CARDS   model -> expected cards (leagues with card statistics only)
Each prediction is saved through TIS_ML_PKG.save_prediction, linked to the
model that made it, so it can later be scored against the real result.

A fixture is skipped (and counted) when a team has fewer than 5 earlier
matches: the model would be guessing.

The models used must be the ACTIVE ones in Oracle (V_MODEL_VERSIONS);
otherwise the script stops: retrain first (python -m ml.train_models).

Run from the project root (venv active):
    python -m ml.predict_fixtures --dry-run    predict + report, save nothing
    python -m ml.predict_fixtures              predict + report + save (asks for an ADMIN login)
Evidence: docs/evidence/phase9/predict_fixtures.txt (appended per run)
"""

from __future__ import annotations

import argparse
import getpass
import math
import sys
from datetime import datetime
from pathlib import Path

import joblib
import oracledb
import pandas as pd

from database.auth import LoginError, login, logout
from database.connection import get_connection
from ml.features import MIN_HISTORY, build_features, load_matches

ROOT = Path(__file__).resolve().parent.parent
MODEL_DIR = ROOT / "ml" / "models"
EVIDENCE = ROOT / "docs" / "evidence" / "phase9" / "predict_fixtures.txt"
TARGETS = ["MATCH_RESULT", "TOTAL_GOALS", "TOTAL_CARDS"]
SAVE = "tactical_admin.tis_ml_pkg.save_prediction"


def load_bundles(conn: oracledb.Connection) -> dict[str, dict]:
    """The saved models, after checking they are the ACTIVE ones in Oracle."""
    with conn.cursor() as cur:
        cur.execute("SELECT target, model_id FROM tactical_admin.v_model_versions WHERE is_active = 'Y'")
        active = dict(cur.fetchall())
    bundles = {}
    for target in TARGETS:
        path = MODEL_DIR / f"{target.lower()}.joblib"
        if not path.exists():
            raise SystemExit(f"{path} is missing - run python -m ml.train_models first")
        bundle = joblib.load(path)
        if active.get(target) != bundle["model_id"]:
            raise SystemExit(f"{path.name} holds model {bundle['model_id']}, but the active {target} model "
                             f"in Oracle is {active.get(target)} - retrain: python -m ml.train_models")
        bundles[target] = bundle
    return bundles


def fixture_info(conn: oracledb.Connection) -> pd.DataFrame:
    with conn.cursor() as cur:
        cur.execute("""SELECT match_id, competition_code, country, competition_name, home_team, away_team
                       FROM   tactical_admin.v_ml_matches WHERE match_status = 'SCHEDULED'""")
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)


def predict(fixtures: pd.DataFrame, bundles: dict[str, dict], out: list[str]) -> pd.DataFrame:
    """One row per fixture with every prediction that could be made (NaN otherwise)."""
    p = fixtures[["match_id", "match_date", "mkt_h", "mkt_d", "mkt_a"]].copy()
    known = (fixtures.h_n >= MIN_HISTORY) & (fixtures.a_n >= MIN_HISTORY)

    res = bundles["MATCH_RESULT"]
    ok_r = known & fixtures[res["features"]].notna().all(axis=1)
    if ok_r.any():
        proba = res["model"].predict_proba(fixtures.loc[ok_r, res["features"]])
        classes = list(res["model"].classes_)
        for col, cls in (("p_home", "H"), ("p_draw", "D"), ("p_away", "A")):
            p.loc[ok_r, col] = proba[:, classes.index(cls)]

    gls = bundles["TOTAL_GOALS"]
    ok_g = known & fixtures[gls["features"]].notna().all(axis=1)
    if ok_g.any():
        p.loc[ok_g, "exp_home_goals"] = gls["model"]["home"].predict(fixtures.loc[ok_g, gls["features"]])
        p.loc[ok_g, "exp_away_goals"] = gls["model"]["away"].predict(fixtures.loc[ok_g, gls["features"]])

    crd = bundles["TOTAL_CARDS"]
    cards_x = fixtures[crd["features"]].copy()
    cards_x["ref_cards"] = cards_x.ref_cards.fillna(fixtures.league_cards)   # exactly as in training
    ok_c = known & cards_x.notna().all(axis=1)
    if ok_c.any():
        p.loc[ok_c, "exp_cards"] = crd["model"].predict(cards_x.loc[ok_c])

    out += [f"{len(fixtures)} scheduled matches "
            f"({fixtures.match_date.min():%Y-%m-%d} .. {fixtures.match_date.max():%Y-%m-%d})",
            f"  result predicted for {ok_r.sum()}, goals for {ok_g.sum()}, cards for {ok_c.sum()}",
            f"  skipped: a team has fewer than {MIN_HISTORY} earlier matches: {(~known).sum()}",
            f"  no cards prediction (league without card statistics): {(known & ~ok_c).sum()}", ""]
    return p


def pct(x: float) -> str:
    return "  -" if x is None or (isinstance(x, float) and math.isnan(x)) else f"{100 * x:3.0f}"


def premier_league_table(preds: pd.DataFrame, out: list[str]) -> None:
    pl = preds[preds.competition_code == "E0"].sort_values(["match_date", "home_team"])
    out += ["Premier League fixtures: our model vs the bookmakers (probabilities in %)",
            f"  {'date':<11}{'home':<17}{'away':<17}{'model H/D/A':>13}{'market H/D/A':>14}"
            f"{'goals':>12}{'cards':>7}"]
    for r in pl.itertuples():
        goals = f"{r.exp_home_goals:.1f}-{r.exp_away_goals:.1f}" if not math.isnan(r.exp_home_goals) else "-"
        cards = f"{r.exp_cards:.1f}" if not math.isnan(r.exp_cards) else "-"
        out.append(f"  {r.match_date:%Y-%m-%d} {r.home_team[:16]:<17}{r.away_team[:16]:<17}"
                   f"{pct(r.p_home)}/{pct(r.p_draw)}/{pct(r.p_away)}  {pct(r.mkt_h)}/{pct(r.mkt_d)}/{pct(r.mkt_a)}"
                   f"{goals:>12}{cards:>7}")
    out.append("")


def none_if_nan(x) -> float | None:
    return None if x is None or (isinstance(x, float) and math.isnan(x)) else float(x)


def save(conn: oracledb.Connection, preds: pd.DataFrame, bundles: dict[str, dict]) -> int:
    """One row per (fixture, model). Returns the number of rows saved."""
    ids = {t: b["model_id"] for t, b in bundles.items()}
    saved = 0
    with conn.cursor() as cur:
        for r in preds.itertuples():
            if not math.isnan(r.p_home):
                cur.callproc(SAVE, [int(r.match_id), ids["MATCH_RESULT"], float(r.p_home), float(r.p_draw),
                                    float(r.p_away)])
                saved += 1
            if not math.isnan(r.exp_home_goals):
                cur.callproc(SAVE, [int(r.match_id), ids["TOTAL_GOALS"], None, None, None,
                                    float(r.exp_home_goals), float(r.exp_away_goals)])
                saved += 1
            if not math.isnan(r.exp_cards):
                cur.callproc(SAVE, [int(r.match_id), ids["TOTAL_CARDS"], None, None, None, None, None,
                                    float(r.exp_cards)])
                saved += 1
    return saved


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--dry-run", action="store_true", help="predict and report only; save nothing")
    args = parser.parse_args()

    out = [f"=== Fixture predictions {datetime.now():%Y-%m-%d %H:%M:%S}"
           f"{' (DRY RUN: nothing saved)' if args.dry_run else ''} ==="]
    with get_connection("app") as conn:
        bundles = load_bundles(conn)
        out.append("models: " + ", ".join(f"{t} = model {b['model_id']} ({b['model_name']})"
                                          for t, b in bundles.items()))
        feats, _ = build_features(load_matches(conn))
        fixtures = feats[feats.result.isna()]
        if fixtures.empty:
            print("No SCHEDULED matches - load fixtures first (Task 9.3a).")
            return 1
        preds = predict(fixtures, bundles, out).merge(fixture_info(conn), on="match_id")
        premier_league_table(preds, out)

        if not args.dry_run:
            print("\n".join(out))
            print("Saving predictions needs an ADMIN app account.")
            username = input("Username: ").strip()
            password = getpass.getpass("Password: ")
            try:
                user = login(conn, username, password)
            except LoginError as exc:
                print(f"Login refused: {exc}")
                return 1
            finally:
                del password
            try:
                saved = save(conn, preds, bundles)
                conn.commit()
            except oracledb.DatabaseError as exc:
                conn.rollback()
                print(f"Oracle refused a prediction (nothing saved): {str(exc).splitlines()[0]}")
                return 1
            finally:
                logout(conn)
            # read back through the view: every predicted fixture must be there
            with conn.cursor() as cur:
                cur.execute("SELECT COUNT(*) FROM tactical_admin.v_match_predictions "
                            "WHERE match_status = 'SCHEDULED' AND result_model_id = :m",
                            m=bundles["MATCH_RESULT"]["model_id"])
                visible = cur.fetchone()[0]
            out += [f"Saved by {user.username} ({user.role}): {saved} prediction rows "
                    f"(one per fixture and model)",
                    f"Read back from V_MATCH_PREDICTIONS: {visible} scheduled matches with a result prediction "
                    f"(expected {int(preds.p_home.notna().sum())})"]

    out.append("=== done ===")
    text = "\n".join(out)
    print(text if args.dry_run else "\n".join(out[-3:]))
    if not args.dry_run:
        EVIDENCE.parent.mkdir(parents=True, exist_ok=True)
        with EVIDENCE.open("a", encoding="utf-8") as fh:
            fh.write(text + "\n\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
