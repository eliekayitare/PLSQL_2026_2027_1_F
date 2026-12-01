"""Pre-match features, computed ONLY from matches played earlier.

The matches are replayed in date order. For every match we first READ the
state (ratings, recent form, averages) as it stood before kick-off, and only
then UPDATE the state with that match's result. A feature can therefore
never contain information from its own match or from the future
(no data leakage); tests/test_ml_features.py proves it.

Features (all known before kick-off):
    elo_diff            Elo rating of home team + home bonus - away rating, /100
    h_ppg5 / a_ppg5     points per game over each team's last 5 matches
    h_gf10 ... a_ga10   goals scored / conceded per game, last 10 matches
    h_rest / a_rest     days since the team's previous match (capped at 14)
    h_cards10/a_cards10 cards per game in each team's last 10 matches with statistics
    ref_cards           referee's average cards per match so far
    league_goals/cards  competition's average goals / cards per match so far
    mkt_h/d/a           bookmakers' implied probabilities (margin removed)
"""

from __future__ import annotations

import math
from collections import defaultdict, deque

import oracledb
import pandas as pd

ELO_START = 1500.0
ELO_K = 20.0
ELO_HOME = 60.0          # home advantage, in Elo points
REST_CAP = 14            # days; "a long rest" is all the same after two weeks
MIN_HISTORY = 5          # a team needs 5 earlier matches before its features are trusted
MIN_REFEREE = 5          # a referee needs 5 earlier matches with statistics

RESULT_FEATURES = ["elo_diff", "h_ppg5", "a_ppg5", "h_gf10", "h_ga10", "a_gf10", "a_ga10", "h_rest", "a_rest"]
GOALS_FEATURES = ["elo_diff", "h_gf10", "h_ga10", "a_gf10", "a_ga10", "league_goals"]
CARDS_FEATURES = ["elo_diff", "h_cards10", "a_cards10", "ref_cards", "league_cards"]

_SQL = """
    SELECT match_id, match_date, competition_id, home_team_id, away_team_id, referee_id,
           home_goals, away_goals, result, odds_home, odds_draw, odds_away, total_yellows, total_reds
    FROM   tactical_admin.v_ml_matches
    ORDER  BY match_date, match_id
"""


def load_matches(conn: oracledb.Connection) -> pd.DataFrame:
    """Every match from V_ML_MATCHES (lower-case column names)."""
    with conn.cursor() as cur:
        cur.arraysize = 10_000
        cur.execute(_SQL)
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)


def _mean(values) -> float:
    return sum(values) / len(values) if values else math.nan


def _avg(pair: list[float]) -> float:
    return pair[0] / pair[1] if pair[1] else math.nan


def _missing(value) -> bool:
    return value is None or (isinstance(value, float) and math.isnan(value))


def build_features(matches: pd.DataFrame) -> tuple[pd.DataFrame, dict[int, float]]:
    """Return (one feature row per match, final Elo rating per team).

    Matches without a result (upcoming fixtures) get features but do not
    change the state.
    """
    m = matches.sort_values(["match_date", "match_id"]).reset_index(drop=True)
    elo: dict[int, float] = defaultdict(lambda: ELO_START)
    form: dict[int, deque] = defaultdict(lambda: deque(maxlen=10))       # (points, scored, conceded)
    cards: dict[int, deque] = defaultdict(lambda: deque(maxlen=10))      # total cards in the team's match
    played: dict[int, int] = defaultdict(int)
    last_date: dict[int, object] = {}
    ref_cards: dict[int, list[float]] = defaultdict(lambda: [0.0, 0])    # [sum, count]
    lg_goals: dict[int, list[float]] = defaultdict(lambda: [0.0, 0])
    lg_cards: dict[int, list[float]] = defaultdict(lambda: [0.0, 0])

    rows = []
    for r in m.itertuples(index=False):
        h, a, comp = r.home_team_id, r.away_team_id, r.competition_id
        ref = None if _missing(r.referee_id) else int(r.referee_id)
        fh, fa = list(form[h]), list(form[a])

        def rest(team):
            if team not in last_date:
                return float(REST_CAP)
            return float(min(REST_CAP, (r.match_date - last_date[team]).days))

        ref_pair = ref_cards[ref] if ref is not None else [0.0, 0]
        odds = (r.odds_home, r.odds_draw, r.odds_away)
        if all(not _missing(o) and o > 1 for o in odds):
            inv = [1 / o for o in odds]
            mkt = [x / sum(inv) for x in inv]             # remove the bookmaker's margin
        else:
            mkt = [math.nan] * 3

        has_cards = not _missing(r.total_yellows) and not _missing(r.total_reds)
        total_cards = float(r.total_yellows + r.total_reds) if has_cards else math.nan

        rows.append({
            "match_id": r.match_id, "match_date": r.match_date, "competition_id": comp,
            "result": r.result, "home_goals": r.home_goals, "away_goals": r.away_goals,
            "total_cards": total_cards,
            "h_n": played[h], "a_n": played[a],
            "elo_home": elo[h], "elo_away": elo[a],
            "elo_diff": (elo[h] + ELO_HOME - elo[a]) / 100,
            "h_ppg5": _mean([x[0] for x in fh[-5:]]), "a_ppg5": _mean([x[0] for x in fa[-5:]]),
            "h_gf10": _mean([x[1] for x in fh]), "h_ga10": _mean([x[2] for x in fh]),
            "a_gf10": _mean([x[1] for x in fa]), "a_ga10": _mean([x[2] for x in fa]),
            "h_rest": rest(h), "a_rest": rest(a),
            "h_cards10": _mean(list(cards[h])), "a_cards10": _mean(list(cards[a])),
            "ref_n": ref_pair[1],
            "ref_cards": _avg(ref_pair) if ref_pair[1] >= MIN_REFEREE else math.nan,
            "league_goals": _avg(lg_goals[comp]), "league_cards": _avg(lg_cards[comp]),
            "mkt_h": mkt[0], "mkt_d": mkt[1], "mkt_a": mkt[2],
        })

        # ---- only now does the match's own outcome enter the state ----
        if _missing(r.result):
            continue
        hg, ag = int(r.home_goals), int(r.away_goals)
        score_h = {"H": 1.0, "D": 0.5, "A": 0.0}[r.result]
        expected_h = 1 / (1 + 10 ** (-(elo[h] + ELO_HOME - elo[a]) / 400))
        change = ELO_K * (score_h - expected_h)
        elo[h] += change
        elo[a] -= change                                   # zero-sum: points move, never appear
        pts_h = {"H": 3, "D": 1, "A": 0}[r.result]
        pts_a = {"H": 0, "D": 1, "A": 3}[r.result]
        form[h].append((pts_h, hg, ag))
        form[a].append((pts_a, ag, hg))
        played[h] += 1
        played[a] += 1
        last_date[h] = last_date[a] = r.match_date
        lg_goals[comp][0] += hg + ag
        lg_goals[comp][1] += 1
        if has_cards:
            cards[h].append(total_cards)
            cards[a].append(total_cards)
            lg_cards[comp][0] += total_cards
            lg_cards[comp][1] += 1
            if ref is not None:
                ref_cards[ref][0] += total_cards
                ref_cards[ref][1] += 1

    return pd.DataFrame(rows), dict(elo)
