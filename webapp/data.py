"""Read-only data for the app pages (Phase 11).

These read the analytical views, which hold the same football facts for
every user, so the results are cached for all sessions (st.cache_data).
They use a short-lived TACTICAL_APP connection of their own: nothing here
depends on who is signed in. Anything user-specific or any write uses the
user's own connection (webapp/session.py).
"""

from __future__ import annotations

import pandas as pd
import streamlit as st

from analytics import charts
from database.connection import get_connection


def _query(sql: str, **binds) -> pd.DataFrame:
    with get_connection("app") as conn, conn.cursor() as cur:
        cur.execute(sql, binds)
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)


@st.cache_data(ttl="10m", show_spinner=False)
def database_summary() -> dict:
    df = _query("""
        SELECT COUNT(CASE WHEN match_status = 'PLAYED' THEN 1 END)              AS played,
               COUNT(CASE WHEN match_status = 'SCHEDULED' THEN 1 END)           AS scheduled,
               COUNT(DISTINCT competition_id)                                   AS competitions,
               MAX(CASE WHEN match_status = 'PLAYED' THEN match_date END)       AS latest_result
        FROM   tactical_admin.v_ml_matches""")
    return df.iloc[0].to_dict()


@st.cache_data(ttl="10m", show_spinner=False)
def active_models() -> pd.DataFrame:
    return _query("""
        SELECT model_id, model_name, target, accuracy, log_loss, mae, test_from, test_to, test_rows
        FROM   tactical_admin.v_model_versions WHERE is_active = 'Y' ORDER BY target""")


@st.cache_data(ttl="10m", show_spinner=False)
def upcoming_predictions(limit: int = 15) -> pd.DataFrame:
    return _query("""
        SELECT match_date, country, competition_name, home_team, away_team,
               prob_home_win, prob_draw, prob_away_win, market_home, market_draw, market_away,
               exp_total_goals
        FROM   tactical_admin.v_match_predictions
        WHERE  match_status = 'SCHEDULED'
        ORDER  BY match_date, country, home_team
        FETCH  FIRST :n ROWS ONLY""", n=limit)


# ---------------------------------------------------------------------------
# League and analytics page (the Phase 8 loaders, cached)
# ---------------------------------------------------------------------------
@st.cache_data(ttl="1h", show_spinner=False)
def league_seasons() -> pd.DataFrame:
    """Every (country, competition, season) that has a league table, newest first."""
    return _query("""
        SELECT DISTINCT country, competition_name, season_label, start_year
        FROM   tactical_admin.v_league_table
        ORDER  BY country, competition_name, start_year DESC""")


@st.cache_data(ttl="10m", show_spinner=False)
def league_table(country: str, competition: str, season: str) -> pd.DataFrame:
    return _query("""
        SELECT position, team_name, played, won, drawn, lost, goals_for, goals_against,
               goal_difference, points
        FROM   tactical_admin.v_league_table
        WHERE  country = :c AND competition_name = :n AND season_label = :s
        ORDER  BY position""", c=country, n=competition, s=season)


def _with_conn(loader, *args, **kwargs) -> pd.DataFrame:
    with get_connection("app") as conn:
        return loader(conn, *args, **kwargs)


@st.cache_data(ttl="10m", show_spinner=False)
def title_race(country: str, competition: str, season: str) -> pd.DataFrame:
    return _with_conn(charts.load_title_race, season, 4, country, competition)


@st.cache_data(ttl="1h", show_spinner=False)
def home_advantage(country: str, competition: str) -> pd.DataFrame:
    return _with_conn(charts.load_home_advantage, country, competition)


@st.cache_data(ttl="1h", show_spinner=False)
def team_discipline(country: str, competition: str, season: str) -> pd.DataFrame:
    return _with_conn(charts.load_team_discipline, season, country, competition)


@st.cache_data(ttl="1h", show_spinner=False)
def referee_strictness(min_matches: int, top: int = 12) -> pd.DataFrame:
    return _with_conn(charts.load_referee_strictness, min_matches, top)


# ---------------------------------------------------------------------------
# Predictions page (the same for every user: cached)
# ---------------------------------------------------------------------------
@st.cache_data(ttl="10m", show_spinner=False)
def scheduled_predictions() -> pd.DataFrame:
    """Every predicted match still waiting for its result, with the market's view."""
    df = _query("""
        SELECT match_id, match_date, country, competition_name, home_team, away_team,
               prob_home_win, prob_draw, prob_away_win, predicted_result,
               market_home, market_draw, market_away, market_pick,
               exp_home_goals, exp_away_goals, exp_total_goals, exp_total_cards
        FROM   tactical_admin.v_match_predictions
        WHERE  match_status = 'SCHEDULED'
        ORDER  BY match_date, country, competition_name, home_team""")
    num = ["prob_home_win", "prob_draw", "prob_away_win", "market_home", "market_draw", "market_away",
           "exp_home_goals", "exp_away_goals", "exp_total_goals", "exp_total_cards"]
    df[num] = df[num].astype(float)
    return df


@st.cache_data(ttl="10m", show_spinner=False)
def prediction_record() -> pd.DataFrame:
    """Predictions whose match has since been played (Phase 9 evaluation loader)."""
    from ml import evaluate_predictions
    return _with_conn(evaluate_predictions.load)
