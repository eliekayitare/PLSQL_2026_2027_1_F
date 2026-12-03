"""Squad: availability, injuries, fitness and scout reports of one club.

What each role can do here is decided by Oracle, not by this page:
  COACH  their own club only; records and closes injuries, records fitness
  SCOUT  any club; grades players for matches they played; no medical data
  ADMIN  any club; reads everything, changes nothing
The forms below are only shown to the role that may use them; every save
still goes through TIS_SQUAD_PKG, which checks the role (ORA-20002) and the
business rules (ORA-20003) and explains any refusal.
"""

from datetime import date

import streamlit as st

from database.calls import BusinessError, call_function, call_procedure
from webapp import session, squad_data

PKG = "tactical_admin.tis_squad_pkg"

user = session.current_user()
conn = session.user_connection()
is_coach, is_scout = user.role == "COACH", user.role == "SCOUT"


def saved(message: str) -> None:
    """Show a confirmation after the rerun that displays the new data."""
    st.session_state["sq_flash"] = message
    st.rerun()


def refused(exc: BusinessError) -> None:
    st.error(f"**Oracle refused this (ORA-{exc.code}).** {exc.message}", icon=":material/block:")


# ---------------------------------------------------------------------------
# Which club
# ---------------------------------------------------------------------------
clubs = squad_data.clubs(conn)
names = dict(zip(clubs.team_id, clubs.team_name))
if is_coach:
    team_id = user.team_id
    st.caption(f"Your club: **{names.get(team_id, 'unknown')}**. A coach manages their own squad only.")
else:
    ids = list(names)
    default = next((i for i, n in names.items() if n == "Arsenal"), ids[0])
    st.session_state.setdefault("sq_club", default)
    team_id = st.selectbox("Club", ids, format_func=names.get, key="sq_club")

squad = squad_data.squad(conn, team_id)
if squad.empty:
    st.info("This club has no players in the database.", icon=":material/groups:")
    st.stop()

latest = squad.last_appearance.max()
season_start = None
if latest == latest:                                   # not NaT: someone has played
    y = latest.year if latest.month >= 7 else latest.year - 1
    season_start, season = date(y, 7, 1), f"{y}/{(y + 1) % 100:02d}"
    played = squad[squad.last_appearance.dt.date >= season_start]
    if st.toggle(f"Only players who played in {season} ({len(played)} of {len(squad)})", value=True,
                 key="sq_recent", help="Players on the club's books who never played recently are hidden."):
        squad = played

if msg := st.session_state.pop("sq_flash", None):
    st.success(msg, icon=":material/check_circle:")

players = dict(zip(squad.player_id, squad.full_name))
status_of = dict(zip(squad.player_id, squad.status))


def player_label(pid: int) -> str:
    return f"{players[pid]}  ·  {status_of[pid].lower()}"


tab_names = ["Squad"] + ([] if is_scout else ["Alerts", "Injuries", "Fitness"]) + ["Scout reports"]
tabs = dict(zip(tab_names, st.tabs(tab_names)))

# ---------------------------------------------------------------------------
# Squad: who is available, and why not
# ---------------------------------------------------------------------------
with tabs["Squad"]:
    with st.container(horizontal=True):
        st.metric("Players", len(squad), border=True)
        for status, label in [("AVAILABLE", "Available"), ("INJURED", "Injured"), ("SUSPENDED", "Suspended")]:
            st.metric(label, int((squad.status == status).sum()), border=True)
    st.dataframe(
        squad, hide_index=True,
        column_order=["full_name", "position", "sub_position", "status", "open_injury", "expected_return",
                      "ban_matches_left", "latest_fitness", "last_appearance"],
        column_config={
            "full_name": "Player", "position": "Position", "sub_position": "Role", "status": "Status",
            "open_injury": "Injury", "expected_return": st.column_config.DateColumn("Expected back"),
            "ban_matches_left": st.column_config.NumberColumn("Ban (matches left)"),
            "latest_fitness": st.column_config.ProgressColumn("Latest fitness", min_value=0, max_value=100,
                                                              format="%d"),
            "last_appearance": st.column_config.DateColumn("Last match"),
        },
        alt="Squad availability: status, injury, ban and fitness of each player",
    )
    st.caption("Status is kept by Oracle: an open injury makes a player INJURED, an active suspension "
               "SUSPENDED (set automatically by the card triggers), otherwise AVAILABLE.")

# ---------------------------------------------------------------------------
# Injuries (medical: Oracle shows them to the club's coach and to admins only)
# ---------------------------------------------------------------------------
if "Alerts" in tabs:
    with tabs["Alerts"]:
        club_alerts = squad_data.alerts(conn, team_id)
        open_alerts = club_alerts[club_alerts.status == "OPEN"]
        st.caption("Raised automatically by Oracle (triggers after each result, and every night): a losing "
                   "streak, or a player's workload over the limit. The thresholds are business rules an "
                   "administrator can change while the system runs.")
        if open_alerts.empty:
            st.success("No open alert for this club.", icon=":material/verified:")
        for r in open_alerts.itertuples():
            box = st.error if r.severity == "CRITICAL" else st.warning
            box(f"**{r.severity} · {r.alert_type.replace('_', ' ').lower()}** - {r.message}",
                icon=":material/notifications_active:")
        if is_coach and not open_alerts.empty:            # drawn only when there is something to acknowledge
            labels = {r.alert_id: f"#{r.alert_id}  ·  {r.message[:90]}" for r in open_alerts.itertuples()}
            with st.form("sq_ack_form", border=True):
                aid = st.selectbox("Alert", list(labels), format_func=labels.get, key="sq_ack_id")
                if st.form_submit_button("Acknowledge", icon=":material/done_all:", key="sq_ack_save"):
                    try:
                        call_procedure(conn, "tactical_admin.tis_alert_app_pkg.acknowledge", [aid])
                        saved(f"Alert {aid} acknowledged.")
                    except BusinessError as exc:
                        refused(exc)
        done = club_alerts[club_alerts.status != "OPEN"]
        if not done.empty:
            st.subheader("Acknowledged")
            st.dataframe(done, hide_index=True,
                         column_order=["created_at", "alert_type", "message", "acknowledged_by", "acknowledged_at"],
                         column_config={
                             "created_at": st.column_config.DatetimeColumn("Raised", format="D MMM YYYY"),
                             "alert_type": "Type", "message": "Alert", "acknowledged_by": "By",
                             "acknowledged_at": st.column_config.DatetimeColumn("Acknowledged",
                                                                                format="D MMM YYYY, HH:mm")},
                         alt="Alerts of the club that were already acknowledged")

if "Injuries" in tabs:
    with tabs["Injuries"]:
        inj = squad_data.injuries(conn, team_id)
        open_inj = inj[inj.injury_status == "OPEN"]
        if is_coach:
            left, right = st.columns(2)
            with left.form("sq_injury_form", clear_on_submit=True, border=True):
                st.markdown("**Record an injury**")
                pid = st.selectbox("Player", list(players), format_func=player_label, key="sq_inj_player")
                kind = st.text_input("Injury", placeholder="e.g. hamstring strain", max_chars=60, key="sq_inj_type")
                start = st.date_input("Since", value=date.today(), key="sq_inj_start")
                back = st.date_input("Expected return (optional)", value=None, key="sq_inj_return")
                notes = st.text_area("Notes (optional)", max_chars=500, key="sq_inj_notes")
                if st.form_submit_button("Record injury", icon=":material/personal_injury:", key="sq_inj_save"):
                    try:
                        new_id = call_function(conn, f"{PKG}.record_injury", int,
                                               [pid, kind, start, back, notes or None])
                        saved(f"Injury {new_id} recorded: {players[pid]} is now INJURED.")
                    except BusinessError as exc:
                        refused(exc)
            # Drawn only when an injury is open: a selectbox first created with no
            # options keeps the value None even after options appear.
            if open_inj.empty:
                right.container(border=True).caption("**Close an injury** - no open injury.")
            else:
                with right.form("sq_close_form", border=True):
                    st.markdown("**Close an injury** (the player has recovered)")
                    labels = {r.injury_id: f"{r.full_name}  ·  {r.injury_type} since {r.start_date:%d %b %Y}"
                              for r in open_inj.itertuples()}
                    iid = st.selectbox("Open injury", list(labels), format_func=labels.get, key="sq_close_id")
                    end = st.date_input("Recovered on", value=date.today(), key="sq_close_end")
                    if st.form_submit_button("Close injury", icon=":material/healing:", key="sq_close_save"):
                        try:
                            call_procedure(conn, f"{PKG}.close_injury", [iid, end])
                            name = open_inj.set_index("injury_id").full_name[iid]
                            saved(f"Injury {iid} closed: {name}'s status was recomputed by Oracle.")
                        except BusinessError as exc:
                            refused(exc)
        st.subheader("Injury history")
        if inj.empty:
            st.caption("No injury recorded for this club.")
        else:
            st.dataframe(
                inj, hide_index=True,
                column_order=["full_name", "injury_type", "injury_status", "start_date", "expected_return",
                              "end_date", "days_out", "notes", "recorded_by"],
                column_config={
                    "full_name": "Player", "injury_type": "Injury", "injury_status": "Status",
                    "start_date": st.column_config.DateColumn("Since"),
                    "expected_return": st.column_config.DateColumn("Expected back"),
                    "end_date": st.column_config.DateColumn("Recovered"),
                    "days_out": st.column_config.NumberColumn("Days out"),
                    "notes": "Notes", "recorded_by": "Recorded by",
                },
                alt="Injury history of the club",
            )

# ---------------------------------------------------------------------------
# Fitness (medical, same visibility as injuries)
# ---------------------------------------------------------------------------
if "Fitness" in tabs:
    with tabs["Fitness"]:
        fit = squad_data.fitness(conn, team_id)
        if is_coach:
            with st.form("sq_fitness_form", clear_on_submit=True, border=True):
                st.markdown("**Record a fitness assessment** (one per player per day)")
                c1, c2, c3 = st.columns([2, 1, 2])
                pid = c1.selectbox("Player", list(players), format_func=player_label, key="sq_fit_player")
                day = c2.date_input("Date", value=date.today(), key="sq_fit_date")
                score = c3.slider("Fitness score", 0, 100, 80, key="sq_fit_score")
                notes = st.text_input("Notes (optional)", max_chars=500, key="sq_fit_notes")
                if st.form_submit_button("Save assessment", icon=":material/monitor_heart:", key="sq_fit_save"):
                    try:
                        new_id = call_function(conn, f"{PKG}.record_fitness", int, [pid, day, score, notes or None])
                        saved(f"Fitness assessment {new_id} saved: {players[pid]} scored {score}/100.")
                    except BusinessError as exc:
                        refused(exc)
        st.subheader("Assessments")
        if fit.empty:
            st.caption("No fitness assessment recorded for this club.")
        else:
            st.dataframe(
                fit, hide_index=True,
                column_order=["assessment_date", "full_name", "fitness_score", "notes", "recorded_by"],
                column_config={
                    "assessment_date": st.column_config.DateColumn("Date"), "full_name": "Player",
                    "fitness_score": st.column_config.ProgressColumn("Score", min_value=0, max_value=100, format="%d"),
                    "notes": "Notes", "recorded_by": "Recorded by",
                },
                alt="Fitness assessments of the club",
            )

# ---------------------------------------------------------------------------
# Scout reports
# ---------------------------------------------------------------------------
with tabs["Scout reports"]:
    if is_scout:
        with st.container(border=True):
            st.markdown("**Grade a player for a match they played**")
            c1, c2 = st.columns(2)
            pid = c1.selectbox("Player", list(players), format_func=players.get, key="sq_rep_player")
            matches = squad_data.player_matches(conn, pid)
            options = [None] + list(matches.match_id)
            labels = {r.match_id: f"{r.match_date:%d %b %Y}  ·  {'home' if r.venue == 'H' else 'away'} v "
                                  f"{r.opponent} {r.goals_for}-{r.goals_against}  ·  {r.minutes_played} min"
                      for r in matches.itertuples()}
            mid = c2.selectbox("Match", options, index=1 if len(options) > 1 else 0, key="sq_rep_match",
                               format_func=lambda m: labels[m] if m is not None else "General report (no match)",
                               help="The player's 40 most recent matches in the database.")
            grade = st.slider("Grade", 1, 10, 6, key="sq_rep_grade")
            comments = st.text_area("Comments (optional)", max_chars=1000, key="sq_rep_comments")
            if st.button("Submit report", icon=":material/rate_review:", key="sq_rep_save", type="primary"):
                try:
                    new_id = call_function(conn, f"{PKG}.submit_scout_report", int,
                                           [pid, mid, grade, comments or None])
                    saved(f"Scout report {new_id} saved: {players[pid]} graded {grade}/10.")
                except BusinessError as exc:
                    refused(exc)
    reports = squad_data.scout_reports(conn, team_id)
    st.subheader("Your reports" if is_scout else "Reports on this club's players")
    if reports.empty:
        st.caption("No scout report yet.")
    else:
        reports["match"] = [
            f"{r.home_team} {r.home_goals}-{r.away_goals} {r.away_team}" if r.home_team else "General"
            for r in reports.itertuples()]
        st.dataframe(
            reports, hide_index=True,
            column_order=["created_at", "full_name", "match_date", "match", "grade", "comments", "scout"],
            column_config={
                "created_at": st.column_config.DatetimeColumn("Submitted", format="D MMM YYYY, HH:mm"),
                "full_name": "Player", "match_date": st.column_config.DateColumn("Match date"),
                "match": "Match", "grade": st.column_config.NumberColumn("Grade", format="%d / 10"),
                "comments": "Comments", "scout": "Scout",
            },
            alt="Scout reports with grades out of 10",
        )

if user.role == "ADMIN":
    st.caption("Administrators can see every club but change nothing here: only a club's coach records "
               "medical data and only scouts grade players (Oracle enforces it).")
