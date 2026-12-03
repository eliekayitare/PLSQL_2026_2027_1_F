"""Squad data, read through the SIGNED-IN user's own connection (Phase 11).

Never cached (unlike webapp/data.py): the V_APP_* views return different
rows to different users - Oracle filters them by the identity stamped on
the session at sign-in - and a coach must see a change straight after
saving it. Writes go through database/calls.py, also on that connection.
"""

from __future__ import annotations

import oracledb
import pandas as pd

S = "tactical_admin"
_POSITION_ORDER = "DECODE(position, 'GOALKEEPER', 1, 'DEFENDER', 2, 'MIDFIELD', 3, 'ATTACK', 4, 5)"


def _rows(conn: oracledb.Connection, sql: str, **binds) -> pd.DataFrame:
    with conn.cursor() as cur:
        cur.execute(sql, binds)
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)


def clubs(conn) -> pd.DataFrame:
    """Clubs that have a current squad."""
    return _rows(conn, f"SELECT DISTINCT team_id, team_name FROM {S}.v_squad_status ORDER BY team_name")


def squad(conn, team_id: int) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT player_id, full_name, position, sub_position, status, open_injury, expected_return,
               ban_matches_left, latest_fitness, last_appearance
        FROM   {S}.v_squad_status WHERE team_id = :t
        ORDER  BY {_POSITION_ORDER}, full_name""", t=team_id)


def injuries(conn, team_id: int) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT injury_id, player_id, full_name, injury_type, start_date, expected_return, end_date,
               injury_status, days_out, notes, recorded_by
        FROM   {S}.v_app_injuries WHERE team_id = :t
        ORDER  BY CASE injury_status WHEN 'OPEN' THEN 0 ELSE 1 END, start_date DESC, full_name""", t=team_id)


def fitness(conn, team_id: int) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT assessment_id, player_id, full_name, assessment_date, fitness_score, notes, recorded_by
        FROM   {S}.v_app_fitness WHERE team_id = :t
        ORDER  BY assessment_date DESC, full_name""", t=team_id)


def scout_reports(conn, team_id: int) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT report_id, player_id, full_name, match_date, home_team, away_team, home_goals, away_goals,
               grade, comments, scout, created_at
        FROM   {S}.v_app_scout_reports WHERE team_id = :t
        ORDER  BY created_at DESC""", t=team_id)


def player_matches(conn, player_id: int, limit: int = 40) -> pd.DataFrame:
    """The player's most recent matches (to pick the one a scout grades)."""
    return _rows(conn, f"""
        SELECT match_id, match_date, competition_name, venue, opponent, goals_for, goals_against,
               started, minutes_played, goals, assists
        FROM   {S}.v_app_player_matches WHERE player_id = :p
        ORDER  BY match_date DESC FETCH FIRST :n ROWS ONLY""", p=player_id, n=limit)


def alerts(conn, team_id: int | None = None) -> pd.DataFrame:
    """Alerts the signed-in user may see (Oracle filters by role and club), newest first."""
    where = "WHERE team_id = :t" if team_id is not None else ""
    binds = {"t": team_id} if team_id is not None else {}
    return _rows(conn, f"""
        SELECT alert_id, alert_type, severity, status, message, team_name, player_name, created_at,
               acknowledged_by, acknowledged_at
        FROM   {S}.v_app_alerts {where}
        ORDER  BY CASE status WHEN 'OPEN' THEN 0 ELSE 1 END, created_at DESC, alert_id DESC""", **binds)
