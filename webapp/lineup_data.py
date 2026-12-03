"""Lineups: reads through the SIGNED-IN user's connection, plus the pitch drawing (Phase 11).

Never cached: V_APP_LINEUPS / V_APP_LINEUP_PLAYERS return different rows to
different users (Oracle filters by the session's identity) and a coach must
see each change at once. Writes go through TIS_LINEUP_PKG (database/calls.py).
"""

from __future__ import annotations

import pandas as pd
import plotly.graph_objects as go

from database.calls import call_procedure
from webapp.squad_data import _rows

S = "tactical_admin"
LINEUP_PKG = f"{S}.tis_lineup_pkg"


def formations(conn) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT formation_code, description, slot_no, slot_label, sub_position
        FROM   {S}.v_app_formations ORDER BY formation_code, slot_no""")


def upcoming_matches(conn, team_id: int) -> pd.DataFrame:
    """SCHEDULED matches of the club: the only ones a lineup can be confirmed for."""
    return _rows(conn, f"""
        SELECT match_id, match_date, competition_name, home_team, away_team
        FROM   {S}.v_ml_matches
        WHERE  match_status = 'SCHEDULED' AND :t IN (home_team_id, away_team_id)
        ORDER  BY match_date, match_id""", t=team_id)


def lineups(conn, team_id: int) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT lineup_id, team_name, match_id, match_date, match_status, competition_name, home_team, away_team,
               formation_code, status, notes, created_by, created_at, confirmed_at, starters, substitutes
        FROM   {S}.v_app_lineups WHERE team_id = :t
        ORDER  BY created_at DESC, lineup_id DESC""", t=team_id)


def lineup_players(conn, lineup_id: int) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT player_id, full_name, position, sub_position, player_status, is_starter, slot_no, slot_label,
               slot_position
        FROM   {S}.v_app_lineup_players WHERE lineup_id = :l
        ORDER  BY CASE WHEN slot_no IS NULL THEN 99 ELSE slot_no END, full_name""", l=lineup_id)


# ---------------------------------------------------------------------------
# "Fill empty slots": a convenience for the coach. Every player still goes in
# through TIS_LINEUP_PKG.add_player, so Oracle checks each one (Rule 5 etc.).
# ---------------------------------------------------------------------------
_GROUP = {"Goalkeeper": "GOALKEEPER",
          "Centre-Back": "DEFENDER", "Left-Back": "DEFENDER", "Right-Back": "DEFENDER",
          "Defensive Midfield": "MIDFIELD", "Central Midfield": "MIDFIELD", "Attacking Midfield": "MIDFIELD",
          "Left Midfield": "MIDFIELD", "Right Midfield": "MIDFIELD",
          "Left Winger": "ATTACK", "Right Winger": "ATTACK", "Centre-Forward": "ATTACK", "Second Striker": "ATTACK"}


def fill_empty_slots(conn, lineup_id: int, slots: pd.DataFrame, picked: pd.DataFrame, squad: pd.DataFrame) -> int:
    """Put an AVAILABLE player in every empty slot: same role first, then same line.

    Most recently used players first. Returns how many were added; a refusal
    by Oracle (BusinessError) stops the fill and is raised to the page.
    """
    taken = set(picked.slot_no.dropna().astype(int))
    pool = squad[(squad.status == "AVAILABLE") & ~squad.player_id.isin(picked.player_id)]
    pool = pool.sort_values("last_appearance", ascending=False, na_position="last")
    added = 0
    for slot in slots.itertuples():
        if slot.slot_no in taken:
            continue
        for match in (pool.sub_position == slot.sub_position, pool.position == _GROUP[slot.sub_position]):
            candidates = pool[match]
            if not candidates.empty:
                break
        else:
            continue                                   # nobody suitable: leave the slot empty
        pid = int(candidates.player_id.iloc[0])
        call_procedure(conn, f"{LINEUP_PKG}.add_player", [lineup_id, pid, int(slot.slot_no)])
        pool = pool[pool.player_id != pid]
        added += 1
    return added


# ---------------------------------------------------------------------------
# The pitch
# ---------------------------------------------------------------------------
_ROW_Y = {"GK": 0.06, "RB": 0.24, "CB": 0.22, "LB": 0.24, "DM": 0.40, "CM": 0.55, "RM": 0.57, "LM": 0.57,
          "AM": 0.70, "RW": 0.80, "LW": 0.80, "CF": 0.90, "SS": 0.84}
_LINE = {"GK": 0, "RB": 1, "CB": 1, "LB": 1, "DM": 2, "CM": 3, "RM": 3, "LM": 3, "AM": 4,
         "RW": 5, "LW": 5, "SS": 6, "CF": 7}
_WIDE = {"RB": 0.86, "LB": 0.14, "RM": 0.86, "LM": 0.14, "RW": 0.84, "LW": 0.16}


def slot_positions(slots: pd.DataFrame) -> pd.DataFrame:
    """x, y on a pitch (0-1, own goal at the bottom) for each slot of a formation.

    Wide roles sit near the touchlines (R* on the right, L* on the left);
    the central slots of a line are spread evenly between them, in the
    formation's own right-to-left order.
    """
    out = slots.copy()
    out["line"] = out.slot_label.map(_LINE)
    out["y"] = out.slot_label.map(_ROW_Y)
    out["x"] = 0.5
    for _, line in out.groupby("line"):
        central = []
        for idx in line.sort_values("slot_no").index:
            label = out.loc[idx, "slot_label"]
            if label in _WIDE:
                out.loc[idx, "x"] = _WIDE[label]
            else:
                central.append(idx)
        for k, idx in enumerate(central):                 # listed right to left
            out.loc[idx, "x"] = 0.5 if len(central) == 1 else 0.68 - 0.36 * k / (len(central) - 1)
    return out


def pitch_figure(slots: pd.DataFrame, picked: pd.DataFrame, title: str) -> go.Figure:
    starters = picked.dropna(subset=["slot_no"]).astype({"slot_no": int})
    pos = slot_positions(slots).merge(starters[["slot_no", "full_name", "player_status"]], on="slot_no", how="left")
    fig = go.Figure()
    line = dict(color="rgba(255,255,255,0.85)", width=2)
    for shape in [dict(type="rect", x0=0, y0=0, x1=1, y1=1), dict(type="line", x0=0, y0=0.5, x1=1, y1=0.5),
                  dict(type="circle", x0=0.4, y0=0.43, x1=0.6, y1=0.57),
                  dict(type="rect", x0=0.2, y0=0, x1=0.8, y1=0.16), dict(type="rect", x0=0.2, y0=0.84, x1=0.8, y1=1)]:
        fig.add_shape(**shape, line=line, layer="below")

    filled, empty = pos[pos.full_name.notna()], pos[pos.full_name.isna()]
    unavailable = filled.player_status.isin(["INJURED", "SUSPENDED"])
    fig.add_trace(go.Scatter(
        x=empty.x, y=empty.y, mode="markers+text", text=empty.slot_label, textposition="middle center",
        marker=dict(size=34, color="rgba(255,255,255,0.15)", line=dict(color="white", width=2)),
        textfont=dict(color="white", size=11), name="Empty slot",
        hovertemplate="%{text}: empty<extra></extra>"))
    fig.add_trace(go.Scatter(
        x=filled.x, y=filled.y, mode="markers+text", text=filled.slot_label, textposition="middle center",
        marker=dict(size=34, color=["#b91c1c" if u else "#0f172a" for u in unavailable],
                    line=dict(color="white", width=2)),
        textfont=dict(color="white", size=11), name="Player", customdata=filled.full_name,
        hovertemplate="%{text}: %{customdata}<extra></extra>"))
    for r in filled.itertuples():
        label = r.full_name + (f"<br><b>{r.player_status}</b>" if r.player_status in ("INJURED", "SUSPENDED") else "")
        fig.add_annotation(x=r.x, y=r.y - 0.055, text=label, showarrow=False,
                           font=dict(color="white", size=12), bgcolor="rgba(15,23,42,0.55)")
    fig.update_layout(
        title=dict(text=title, font=dict(size=15)), showlegend=False, height=560,
        margin=dict(l=10, r=10, t=50, b=10), plot_bgcolor="#2f7d4a", paper_bgcolor="rgba(0,0,0,0)",
        xaxis=dict(range=[-0.03, 1.03], visible=False, fixedrange=True),
        yaxis=dict(range=[-0.03, 1.03], visible=False, fixedrange=True))
    return fig
