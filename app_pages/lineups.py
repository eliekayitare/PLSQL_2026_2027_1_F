"""Lineups: a coach builds the starting XI for an upcoming match of their club.

Every step is a TIS_LINEUP_PKG call that Oracle checks:
  * Rule 5 (ORA-20004): no INJURED or SUSPENDED player - in the package,
    and again by trigger TRG_LINEUP_PLAYERS_AVAILABLE on every insert
  * a lineup is confirmed only for a SCHEDULED match the club plays, with
    exactly 11 starters, a GOALKEEPER in goal and everyone still available
  * a CONFIRMED lineup can no longer change; one per club and match
An ADMIN may look at any club's lineups but not change them.
"""

import streamlit as st

from database.calls import BusinessError, call_function, call_procedure
from webapp import lineup_data, session, squad_data

PKG = lineup_data.LINEUP_PKG
PRACTICE = 0                                           # the "no match" choice (no real match has id 0)

user = session.current_user()
conn = session.user_connection()
is_coach = user.role == "COACH"


def saved(message: str, select: int | None = None) -> None:
    st.session_state["lu_flash"] = message
    if select is not None:
        st.session_state["lu_select"] = select          # applied before the picker is drawn
    st.rerun()


def refused(exc: BusinessError) -> None:
    st.error(f"**Oracle refused this (ORA-{exc.code}).** {exc.message}", icon=":material/block:")


def match_label(r) -> str:
    return f"{r.match_date:%a %d %b %Y}  ·  {r.home_team} v {r.away_team}  ({r.competition_name})"


# ---------------------------------------------------------------------------
# Club
# ---------------------------------------------------------------------------
clubs = squad_data.clubs(conn)
names = dict(zip(clubs.team_id, clubs.team_name))
if is_coach:
    team_id = user.team_id
    st.caption(f"Your club: **{names.get(team_id, 'unknown')}**. Every change below is checked by Oracle.")
else:
    ids = list(names)
    st.session_state.setdefault("lu_club", next((i for i, n in names.items() if n == "Arsenal"), ids[0]))
    team_id = st.selectbox("Club", ids, format_func=names.get, key="lu_club")
    st.caption("Administrators can look at every club's lineups; only the club's coach can change them.")

if msg := st.session_state.pop("lu_flash", None):
    st.success(msg, icon=":material/check_circle:")

forms = lineup_data.formations(conn)
squad = squad_data.squad(conn, team_id)

# ---------------------------------------------------------------------------
# New lineup (coach)
# ---------------------------------------------------------------------------
if is_coach:
    upcoming = lineup_data.upcoming_matches(conn, team_id)
    with st.expander("New lineup", icon=":material/add_circle:", expanded=False, key="lu_new_box"):
        if upcoming.empty:
            st.info("No upcoming match of your club is loaded yet (an administrator loads the fixtures each "
                    "week). You can still prepare a practice draft, but only a lineup for a scheduled match "
                    "can be confirmed.", icon=":material/event_busy:")
        with st.form("lu_new_form", border=False):
            match_labels = {r.match_id: match_label(r) for r in upcoming.itertuples()}
            # PRACTICE (0), not None: a None option is easily mistaken for "nothing chosen"
            match_id = st.selectbox("Match", list(match_labels) + [PRACTICE], key="lu_new_match",
                                    format_func=lambda m: match_labels.get(m, "Practice draft (no match)"))
            descriptions = forms.drop_duplicates("formation_code").set_index("formation_code").description
            formation = st.selectbox("Formation", list(descriptions.index), key="lu_new_formation",
                                     index=list(descriptions.index).index("4-3-3 Attacking")
                                     if "4-3-3 Attacking" in descriptions.index else 0,
                                     format_func=lambda f: f"{f}  -  {descriptions[f]}")
            notes = st.text_input("Notes (optional)", max_chars=500, key="lu_new_notes")
            if st.form_submit_button("Create draft", icon=":material/add:", key="lu_create", type="primary"):
                try:
                    new_id = call_function(conn, f"{PKG}.create_lineup", int, [formation, match_id or None, notes or None])
                    saved(f"Lineup {new_id} created as a DRAFT in {formation}.", select=new_id)
                except BusinessError as exc:
                    refused(exc)

# ---------------------------------------------------------------------------
# Which lineup
# ---------------------------------------------------------------------------
all_lineups = lineup_data.lineups(conn, team_id)
if all_lineups.empty:
    st.info("No lineup yet." + (" Create one with **New lineup** above." if is_coach else ""),
            icon=":material/sports:")
    st.stop()

labels = {}
for r in all_lineups.itertuples():
    what = f"{r.home_team} v {r.away_team}" if r.match_id == r.match_id and r.home_team else "practice draft"
    labels[r.lineup_id] = f"#{r.lineup_id}  ·  {r.status}  ·  {r.formation_code}  ·  {what}"
if (new := st.session_state.pop("lu_select", None)) in labels:
    st.session_state["lu_id"] = new
lineup_id = st.selectbox("Lineup", list(labels), format_func=labels.get, key="lu_id")
lu = all_lineups.set_index("lineup_id").loc[lineup_id]
slots = forms[forms.formation_code == lu.formation_code]
picked = lineup_data.lineup_players(conn, lineup_id)
starters = picked[picked.is_starter == "Y"]
bench = picked[picked.is_starter == "N"]
is_draft = lu.status == "DRAFT"

with st.container(horizontal=True):
    st.metric("Status", lu.status, border=True)
    st.metric("Starters", f"{len(starters)} / 11", border=True)
    st.metric("Substitutes", len(bench), border=True)
    st.metric("Match", f"{lu.match_date:%d %b %Y}" if lu.match_date == lu.match_date and lu.match_date else "none",
              border=True, help="A lineup is confirmed only for a SCHEDULED match of the club.")

pitch_col, side = st.columns([3, 2])
with pitch_col:
    title = (f"{lu.home_team} v {lu.away_team}  ·  {lu.formation_code}" if lu.home_team else
             f"Practice draft  ·  {lu.formation_code}")
    st.plotly_chart(lineup_data.pitch_figure(slots, starters, title), theme=None, key="lu_pitch",
                    alt=f"Pitch with the {len(starters)} starters of lineup {lineup_id} in {lu.formation_code}")

with side:
    if not is_draft:
        st.info(f"Confirmed on {lu.confirmed_at:%d %b %Y %H:%M}. Oracle no longer allows any change.",
                icon=":material/lock:")
    elif is_coach:
        in_lineup = set(picked.player_id)
        free = slots[~slots.slot_no.isin(starters.slot_no)]
        players = {r.player_id: f"{r.full_name}  ·  {r.sub_position or r.position or '?'}"
                              + ("" if r.status == "AVAILABLE" else f"  ·  {r.status}")
                   for r in squad.itertuples() if r.player_id not in in_lineup}
        with st.form("lu_add_form", border=True):
            st.markdown("**Add a player**")
            pid = st.selectbox("Player", list(players), format_func=players.get, key="lu_add_player")
            slot_options = [int(s) for s in free.slot_no] + [None]
            slot_names = {int(r.slot_no): f"{r.slot_label}  ·  {r.sub_position}" for r in free.itertuples()}
            slot = st.selectbox("Position", slot_options, key="lu_add_slot",
                                format_func=lambda s: slot_names[s] if s is not None else "Bench (substitute)")
            if st.form_submit_button("Add", icon=":material/person_add:", key="lu_add"):
                try:
                    call_procedure(conn, f"{PKG}.add_player", [lineup_id, pid, slot])
                    saved(f"{players[pid].split('  ·  ')[0]} added "
                          + (f"in {slot_names[slot].split('  ·  ')[0]}." if slot else "to the bench."))
                except BusinessError as exc:
                    refused(exc)

        if not picked.empty:                            # drawn only when someone can be removed
            names_in = dict(zip(picked.player_id, picked.full_name))
            with st.form("lu_remove_form", border=True):
                st.markdown("**Remove a player**")
                out_id = st.selectbox("Player", list(names_in), format_func=names_in.get, key="lu_remove_player")
                if st.form_submit_button("Remove", icon=":material/person_remove:", key="lu_remove"):
                    try:
                        call_procedure(conn, f"{PKG}.remove_player", [lineup_id, out_id])
                        saved(f"{names_in[out_id]} removed.")
                    except BusinessError as exc:
                        refused(exc)

        with st.container(horizontal=True):
            if len(free) and st.button("Fill empty slots", icon=":material/auto_fix_high:", key="lu_fill",
                                       help="Puts an AVAILABLE player in each empty slot (same role first). "
                                            "Each one still goes through Oracle's checks."):
                try:
                    n = lineup_data.fill_empty_slots(conn, lineup_id, slots, picked, squad)
                    saved(f"{n} slot(s) filled with available players.")
                except BusinessError as exc:
                    refused(exc)
            if st.button("Confirm lineup", icon=":material/verified:", key="lu_confirm", type="primary",
                         help="Oracle checks: a scheduled match of your club, exactly 11 starters, a goalkeeper "
                              "in goal, and every player still available."):
                try:
                    call_procedure(conn, f"{PKG}.confirm_lineup", [lineup_id])
                    saved(f"Lineup {lineup_id} CONFIRMED. It can no longer change.")
                except BusinessError as exc:
                    refused(exc)

    st.dataframe(
        picked, hide_index=True,
        column_order=["slot_label", "full_name", "sub_position", "player_status"],
        column_config={"slot_label": st.column_config.TextColumn("Slot", help="Empty = substitute"),
                       "full_name": "Player", "sub_position": "Usual role", "player_status": "Status now"},
        alt=f"Players of lineup {lineup_id} with their slot and current status",
    )
    if lu.notes:
        st.caption(f"Notes: {lu.notes}")
