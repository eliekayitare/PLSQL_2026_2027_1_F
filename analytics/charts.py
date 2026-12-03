"""Charts for the Tactical Intelligence System (Phase 8, reused by Streamlit).

Every chart reads ONLY the analytical views, through the TACTICAL_APP
connection - never a table. Each function returns a Plotly figure; data
loading is separate so the Streamlit app can cache it.

Style follows a validated, colour-blind-safe palette:
  * categorical colours assigned in a FIXED order (blue, orange, aqua, yellow);
    the 4-colour set passes the CVD and normal-vision separation checks
  * lines are 2 px, bars have rounded ends, gridlines are recessive
  * 2+ series always get a legend AND direct labels at the line ends
    (some colours are below 3:1 contrast on white, so colour never works alone)
  * one y-axis per chart; hover tooltips on every mark
"""

from __future__ import annotations

import oracledb
import pandas as pd
import plotly.graph_objects as go

S = "tactical_admin."

# Validated palette (light surface)
SERIES = ["#257de0", "#f47230", "#00b894", "#f2a600"]
INK, INK_2 = "#191919", "#666666"
GRID, AXIS, SURFACE = "#e7e7e7", "#c2c2c2", "#ffffff"
FONT = 'system-ui, -apple-system, "Segoe UI", sans-serif'


def _query(conn: oracledb.Connection, sql: str, params: dict | None = None) -> pd.DataFrame:
    """Run a query and return a DataFrame with lower-case column names
    (Oracle reports them in upper case)."""
    with conn.cursor() as cur:
        cur.execute(sql, params or {})
        columns = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=columns)


def _style(fig: go.Figure, title: str, subtitle: str, y_title: str, x_title: str = "") -> go.Figure:
    fig.update_layout(
        title={"text": f"{title}<br><span style='font-size:13px;color:{INK_2}'>{subtitle}</span>",
               "x": 0, "xanchor": "left", "font": {"size": 18, "color": INK}},
        font={"family": FONT, "color": INK_2, "size": 12},
        paper_bgcolor=SURFACE, plot_bgcolor=SURFACE,
        margin={"l": 60, "r": 140, "t": 90, "b": 50},
        hovermode="x unified" if any(t.type == "scatter" for t in fig.data) else "closest",
        legend={"orientation": "h", "y": -0.18, "x": 0, "font": {"color": INK_2}},
        hoverlabel={"bgcolor": SURFACE, "font": {"family": FONT, "color": INK}},
    )
    fig.update_xaxes(title=x_title, showgrid=False, linecolor=AXIS, tickfont={"color": INK_2})
    fig.update_yaxes(title=y_title, gridcolor=GRID, zeroline=False, linecolor=AXIS, tickfont={"color": INK_2})
    return fig


def _label_line_ends(fig: go.Figure, x_last, ys: list[tuple[str, float, str]]) -> None:
    """Direct labels at the end of each line (identity never by colour alone)."""
    for name, y, colour in ys:
        fig.add_annotation(x=x_last, y=y, text=f"<b>{name}</b>", showarrow=False, xanchor="left",
                           xshift=8, font={"color": INK, "size": 12},
                           bgcolor="rgba(255,255,255,0.85)", bordercolor=colour, borderwidth=0)


# ---------------------------------------------------------------------------
# Data (views only)
# ---------------------------------------------------------------------------
def load_home_advantage(conn: oracledb.Connection, country="England", competition="Premier League") -> pd.DataFrame:
    return _query(conn, 
        f"""SELECT season_label, start_year, home_win_pct, draw_pct, away_win_pct, matches
            FROM {S}v_home_advantage WHERE country = :c AND competition_name = :n
            ORDER BY start_year""", {"c": country, "n": competition})


def load_title_race(conn: oracledb.Connection, season: str, top: int = 4,
                    country="England", competition="Premier League") -> pd.DataFrame:
    """Cumulative points by matchday for the season's top `top` teams."""
    return _query(conn, 
        f"""WITH top_teams AS (
              SELECT team_id, team_name, position FROM {S}v_league_table
              WHERE  country = :c AND competition_name = :n AND season_label = :s AND position <= :t)
            SELECT tt.team_name, tt.position, tm.match_date,
                   ROW_NUMBER() OVER (PARTITION BY tm.team_id ORDER BY tm.match_date, tm.match_id) AS matchday,
                   SUM(tm.points) OVER (PARTITION BY tm.team_id ORDER BY tm.match_date, tm.match_id) AS points
            FROM   {S}v_team_matches tm
            JOIN   top_teams tt ON tt.team_id = tm.team_id
            JOIN   {S}v_league_table lt ON lt.team_id = tm.team_id AND lt.competition_id = tm.competition_id
                                        AND lt.season_id = tm.season_id AND lt.season_label = :s
            ORDER  BY tt.position, matchday""",
        {"c": country, "n": competition, "s": season, "t": top})


def load_referee_strictness(conn: oracledb.Connection, min_matches: int = 100, top: int = 12) -> pd.DataFrame:
    return _query(conn, 
        f"""SELECT referee_name, matches, yellows_per_match, reds_per_match, fouls_per_match
            FROM {S}v_referee_stats WHERE matches >= :m
            ORDER BY yellows_per_match DESC FETCH FIRST :t ROWS ONLY""",
        {"m": min_matches, "t": top})


def load_team_discipline(conn: oracledb.Connection, season: str,
                         country="England", competition="Premier League") -> pd.DataFrame:
    return _query(conn, 
        f"""SELECT team_name, matches, yellows, reds, yellows_per_match, fouls_per_match
            FROM {S}v_team_discipline
            WHERE country = :c AND competition_name = :n AND season_label = :s
            ORDER BY yellows_per_match DESC""",
        {"c": country, "n": competition, "s": season})


# ---------------------------------------------------------------------------
# Figures
# ---------------------------------------------------------------------------
def home_advantage_chart(df: pd.DataFrame, competition="Premier League") -> go.Figure:
    fig = go.Figure()
    series = [("Home wins", "home_win_pct", SERIES[0]), ("Away wins", "away_win_pct", SERIES[1])]
    for name, col, colour in series:
        fig.add_trace(go.Scatter(x=df["season_label"], y=df[col], name=name, mode="lines+markers",
                                 line={"color": colour, "width": 2}, marker={"size": 8, "color": colour,
                                 "line": {"color": SURFACE, "width": 2}},
                                 hovertemplate=f"{name}: %{{y:.1f}}%<extra></extra>"))
    _label_line_ends(fig, df["season_label"].iloc[-1],
                     [(n, df[c].iloc[-1], col) for n, c, col in series])
    if "2020/21" in set(df["season_label"]):
        row = df[df["season_label"] == "2020/21"].iloc[0]
        fig.add_annotation(x="2020/21", y=row["away_win_pct"], text="2020/21: no crowds,<br>away wins > home wins",
                           showarrow=True, arrowhead=0, arrowcolor=AXIS, ay=-60,
                           font={"color": INK, "size": 12}, bgcolor="rgba(255,255,255,0.9)")
    return _style(fig, f"Home advantage in the {competition}",
                  "Share of matches won by the home and the away team, per season (draws are the rest)",
                  "% of matches")


def title_race_chart(df: pd.DataFrame, season: str, competition: str = "Premier League") -> go.Figure:
    fig = go.Figure()
    ends = []
    for i, (team, g) in enumerate(df.groupby("position", sort=True)):
        name = g["team_name"].iloc[0]
        colour = SERIES[i]
        fig.add_trace(go.Scatter(x=g["matchday"], y=g["points"], name=name, mode="lines",
                                 line={"color": colour, "width": 2},
                                 customdata=g["match_date"].dt.strftime("%d %b %Y"),
                                 hovertemplate=f"{name}: %{{y}} pts (%{{customdata}})<extra></extra>"))
        ends.append((f"{name} {int(g['points'].iloc[-1])}", g["points"].iloc[-1], colour))
    _label_line_ends(fig, df["matchday"].max(), ends)
    return _style(fig, f"{competition} {season}: the title race",
                  "Cumulative points after each match, top 4 (computed from the results in Oracle)",
                  "Points", "Matchday")


def referee_chart(df: pd.DataFrame) -> go.Figure:
    df = df.sort_values("yellows_per_match")
    fig = go.Figure(go.Bar(
        x=df["yellows_per_match"], y=df["referee_name"], orientation="h",
        marker={"color": SERIES[0], "cornerradius": 4}, width=0.6,
        text=df["yellows_per_match"].map("{:.2f}".format), textposition="outside",
        textfont={"color": INK},
        customdata=df[["matches", "reds_per_match", "fouls_per_match"]],
        hovertemplate="%{y}<br>%{x:.2f} yellow cards per match<br>%{customdata[0]} matches · "
                      "%{customdata[1]:.2f} reds · %{customdata[2]:.1f} fouls per match<extra></extra>"))
    fig.update_layout(bargap=0.35)
    fig = _style(fig, "The strictest referees", "Yellow cards per match, referees with 100+ matches with statistics",
                 "", "Yellow cards per match")
    fig.update_xaxes(showgrid=True, gridcolor=GRID)
    fig.update_yaxes(showgrid=False)
    return fig


def discipline_chart(df: pd.DataFrame, season: str, competition: str = "Premier League") -> go.Figure:
    df = df.sort_values("yellows_per_match")
    fig = go.Figure(go.Bar(
        x=df["yellows_per_match"], y=df["team_name"], orientation="h",
        marker={"color": SERIES[0], "cornerradius": 4}, width=0.6,
        customdata=df[["yellows", "reds", "fouls_per_match"]],
        hovertemplate="%{y}<br>%{x:.2f} yellows per match<br>%{customdata[0]} yellows · %{customdata[1]} reds · "
                      "%{customdata[2]:.1f} fouls per match<extra></extra>"))
    fig = _style(fig, f"{competition} {season}: discipline by club",
                 "Yellow cards per match (hover for reds and fouls)", "", "Yellow cards per match")
    fig.update_xaxes(showgrid=True, gridcolor=GRID)
    fig.update_yaxes(showgrid=False)
    fig.update_layout(height=620)
    return fig


def prediction_chart(home: str, away: str, model: tuple[float, float, float],
                     market: tuple[float, float, float] | None, when: str) -> go.Figure:
    """One fixture: our model's home/draw/away probabilities next to the bookmakers' (Phase 11)."""
    outcomes = [f"{home} win", "Draw", f"{away} win"]
    fig = go.Figure()
    series = [("Our model", model, SERIES[0])] + ([("Bookmakers", market, SERIES[1])] if market else [])
    for name, probs, colour in series:
        fig.add_trace(go.Bar(
            x=outcomes, y=[p * 100 for p in probs], name=name, marker={"color": colour, "cornerradius": 4},
            text=[f"{p:.0%}" for p in probs], textposition="outside", textfont={"color": INK},
            hovertemplate=f"{name}<br>%{{x}}: %{{y:.1f}}%<extra></extra>"))
    _style(fig, f"{home} v {away}", f"{when} · probability of each result (bookmakers' margin removed)",
           "Probability (%)")
    fig.update_layout(barmode="group", bargap=0.3, bargroupgap=0.08, margin={"r": 30}, height=420)
    fig.update_yaxes(range=[0, max(max(model), max(market or model)) * 100 + 12], ticksuffix="%")
    return fig
