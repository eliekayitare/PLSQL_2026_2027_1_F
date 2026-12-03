"""Admin: live business rules, users, audit log and the data pipeline.

Every change is a package call that Oracle authorizes again (ORA-20002 if
the role may not) and validates (ORA-20003). Every read comes from views
that return rows only when the signed-in user's role holds the action
(ROLE_PERMISSIONS), or from TIS_AUDIT_PKG.audit_trail (VIEW_AUDIT_LOG).
"""

import streamlit as st

from database.calls import BusinessError, call_function, call_procedure
from database.passwords import hash_password, password_problems
from webapp import admin_data, session, squad_data

AUTH = "tactical_admin.tis_auth_pkg"
ADMIN_PKG = "tactical_admin.tis_admin_pkg"

user = session.current_user()
conn = session.user_connection()


def saved(message: str) -> None:
    st.session_state["ad_flash"] = message
    st.rerun()


def refused(exc: BusinessError) -> None:
    st.error(f"**Oracle refused this (ORA-{exc.code}).** {exc.message}", icon=":material/block:")


if msg := st.session_state.pop("ad_flash", None):
    st.success(msg, icon=":material/check_circle:")

tab_rules, tab_users, tab_audit, tab_etl = st.tabs(["Business rules", "Users", "Audit log", "Data pipeline"])

# ---------------------------------------------------------------------------
# Business rules - changed while the system runs (requirement 13)
# ---------------------------------------------------------------------------
with tab_rules:
    rules = admin_data.business_rules(conn)
    st.caption("Thresholds read by the PL/SQL rules and triggers **at their next call**: a change applies "
               "at once, without restarting anything. Oracle only accepts a whole number inside each rule's "
               "allowed range, and records who changed it in the audit log.")
    st.dataframe(
        rules, hide_index=True,
        column_order=["rule_code", "rule_value", "unit", "min_value", "max_value", "description", "updated_by",
                      "updated_at"],
        column_config={"rule_code": "Rule", "rule_value": st.column_config.NumberColumn("Value"),
                       "unit": "Unit", "min_value": "Min", "max_value": "Max", "description": "What it controls",
                       "updated_by": "Changed by",
                       "updated_at": st.column_config.DatetimeColumn("Changed at", format="D MMM YYYY, HH:mm")},
        alt="Business rules with their current value, allowed range and last change",
    )
    if not rules.empty:
        by_code = rules.set_index("rule_code")
        with st.form("ad_rule_form", border=True):
            st.markdown("**Change a rule**")
            c1, c2 = st.columns([2, 1])
            code = c1.selectbox("Rule", list(by_code.index), key="ad_rule_code",
                                format_func=lambda c: f"{c}  ·  now {by_code.rule_value[c]:g} {by_code.unit[c]}")
            value = c2.number_input("New value", step=1, value=None, key="ad_rule_value",
                                    placeholder="whole number")
            if st.form_submit_button("Apply now", icon=":material/tune:", key="ad_rule_save", type="primary"):
                try:
                    old = call_function(conn, f"{ADMIN_PKG}.set_business_rule", float, [code, value])
                    saved(f"{code} changed from {old:g} to {value:g} {by_code.unit[code]}. "
                          "The rules use the new value from their next call.")
                except BusinessError as exc:
                    refused(exc)
        try:
            changes = admin_data.audit_trail(conn, "BUSINESS_RULES", 10)
        except BusinessError:
            changes = None
        if changes is not None and not changes.empty:
            st.caption("Last rule changes (from the audit log)")
            st.dataframe(changes, hide_index=True,
                         column_order=["changed_at", "app_username", "record_key", "old_values", "new_values"],
                         column_config={"changed_at": st.column_config.DatetimeColumn("When",
                                                                                      format="D MMM YYYY, HH:mm:ss"),
                                        "app_username": "By", "record_key": "Rule",
                                        "old_values": "Before", "new_values": "After"},
                         alt="The latest business-rule changes from the audit log")

    st.subheader("Alerts raised by the rules")
    st.caption("Alerts are raised by triggers after each result and by the nightly job. To see the effect of "
               "a new threshold at once, evaluate now: Oracle re-checks every current team and player with "
               "the rules as they are at this moment.")
    if st.button("Evaluate alerts now", icon=":material/notifications_active:", key="ad_eval"):
        try:
            n = call_function(conn, "tactical_admin.tis_alert_app_pkg.evaluate_now", int, [])
            saved(f"Alerts evaluated with the current thresholds: {n} new alert(s).")
        except BusinessError as exc:
            refused(exc)
    alerts = squad_data.alerts(conn)
    open_alerts = alerts[alerts.status == "OPEN"]
    with st.container(horizontal=True):
        st.metric("Open alerts", len(open_alerts), border=True)
        st.metric("Losing streak", int((open_alerts.alert_type == "LOSING_STREAK").sum()), border=True)
        st.metric("Workload", int((open_alerts.alert_type == "WORKLOAD").sum()), border=True)
        st.metric("Acknowledged", len(alerts) - len(open_alerts), border=True)
    st.dataframe(
        open_alerts, hide_index=True, key="ad_alerts",
        column_order=["created_at", "severity", "alert_type", "team_name", "player_name", "message"],
        column_config={"created_at": st.column_config.DatetimeColumn("Raised", format="D MMM YYYY, HH:mm"),
                       "severity": "Severity", "alert_type": "Type", "team_name": "Club",
                       "player_name": "Player", "message": "Alert"},
        alt="Open alerts of every club, newest first",
    )

# ---------------------------------------------------------------------------
# Users
# ---------------------------------------------------------------------------
with tab_users:
    accounts = admin_data.users(conn)
    st.dataframe(
        accounts, hide_index=True,
        column_order=["username", "full_name", "role_code", "team_name", "status", "failed_attempts",
                      "locked_until", "last_login_at", "created_at"],
        column_config={"username": "Username", "full_name": "Name", "role_code": "Role", "team_name": "Club",
                       "status": "Status", "failed_attempts": "Failed logins",
                       "locked_until": st.column_config.DatetimeColumn("Locked until", format="D MMM, HH:mm"),
                       "last_login_at": st.column_config.DatetimeColumn("Last sign-in", format="D MMM YYYY, HH:mm"),
                       "created_at": st.column_config.DatetimeColumn("Created", format="D MMM YYYY")},
        alt="Application accounts (password hashes are never shown)",
    )
    st.caption("Password hashes are not in this view at all. Passwords typed below are hashed on this "
               "computer (PBKDF2); only the hash is sent to Oracle.")
    left, right = st.columns(2)
    with left.form("ad_new_user", clear_on_submit=True, border=True):
        st.markdown("**New account**")
        role = st.segmented_control("Role", ["COACH", "SCOUT", "ADMIN"], default="COACH", key="ad_new_role")
        username = st.text_input("Username", key="ad_new_username", placeholder="e.g. chelsea.coach")
        full_name = st.text_input("Full name", key="ad_new_name")
        clubs = squad_data.clubs(conn)
        club_names = dict(zip(clubs.team_id, clubs.team_name))
        team = st.selectbox("Club (coaches only)", [None] + list(club_names), key="ad_new_team",
                            format_func=lambda t: "-" if t is None else club_names[t])
        pw1 = st.text_input("Password", type="password", key="ad_new_pw1")
        pw2 = st.text_input("Repeat the password", type="password", key="ad_new_pw2")
        if st.form_submit_button("Create account", icon=":material/person_add:", key="ad_new_save"):
            problems = password_problems(pw1, username.strip().lower())
            if pw1 != pw2:
                st.error("The two passwords differ.", icon=":material/error:")
            elif problems:
                st.error("Password too weak: " + "; ".join(problems) + ".", icon=":material/error:")
            else:
                try:
                    new_id = call_function(conn, f"{AUTH}.create_user", int,
                                           [username, full_name, role, team if role == "COACH" else None,
                                            hash_password(pw1)])
                    saved(f"{role} account '{username.strip().lower()}' created (user {new_id}).")
                except BusinessError as exc:
                    refused(exc)

    with right:
        names = list(accounts.username)
        if names:
            with st.form("ad_status_form", border=True):
                st.markdown("**Activate or deactivate**")
                who = st.selectbox("Account", names, key="ad_status_user")
                new_status = st.segmented_control("New status", ["ACTIVE", "INACTIVE"], default="INACTIVE",
                                                  key="ad_status_value")
                if st.form_submit_button("Apply", icon=":material/how_to_reg:", key="ad_status_save"):
                    try:
                        call_procedure(conn, f"{AUTH}.set_user_status", [who, new_status])
                        saved(f"'{who}' is now {new_status}. An INACTIVE account can do nothing (Rule 1).")
                    except BusinessError as exc:
                        refused(exc)
            with st.form("ad_reset_form", clear_on_submit=True, border=True):
                st.markdown("**Reset a password** (also unlocks the account)")
                who_pw = st.selectbox("Account", names, key="ad_reset_user")
                rp1 = st.text_input("New password", type="password", key="ad_reset_pw1")
                rp2 = st.text_input("Repeat", type="password", key="ad_reset_pw2")
                if st.form_submit_button("Reset password", icon=":material/lock_reset:", key="ad_reset_save"):
                    problems = password_problems(rp1, who_pw)
                    if rp1 != rp2:
                        st.error("The two passwords differ.", icon=":material/error:")
                    elif problems:
                        st.error("Password too weak: " + "; ".join(problems) + ".", icon=":material/error:")
                    else:
                        try:
                            call_procedure(conn, f"{AUTH}.reset_password", [who_pw, hash_password(rp1)])
                            saved(f"Password of '{who_pw}' reset; the account is unlocked.")
                        except BusinessError as exc:
                            refused(exc)

# ---------------------------------------------------------------------------
# Audit log and sign-ins
# ---------------------------------------------------------------------------
with tab_audit:
    c1, c2 = st.columns([2, 1])
    table = c1.selectbox("Table", [None] + admin_data.AUDITED_TABLES, key="ad_audit_table",
                         format_func=lambda t: "All audited tables" if t is None else t)
    limit = c2.number_input("Latest entries", 10, 5000, 200, step=50, key="ad_audit_rows")
    try:
        trail = admin_data.audit_trail(conn, table, int(limit))
        st.caption("Written by generated triggers; the log itself is append-only (a trigger refuses any "
                   "UPDATE or DELETE on it). Old and new values are JSON; password hashes are never logged.")
        st.dataframe(
            trail, hide_index=True,
            column_order=["changed_at", "table_name", "operation", "record_key", "app_username", "db_user",
                          "old_values", "new_values"],
            column_config={"changed_at": st.column_config.DatetimeColumn("When", format="D MMM YYYY, HH:mm:ss"),
                           "table_name": "Table", "operation": "Change", "record_key": "Row",
                           "app_username": "App user", "db_user": "DB account",
                           "old_values": "Before", "new_values": "After"},
            alt="Audit log: who changed what, before and after",
        )
    except BusinessError as exc:
        refused(exc)

    st.subheader("Sign-in attempts")
    logins = admin_data.login_history(conn)
    st.dataframe(
        logins, hide_index=True,
        column_config={"attempted_at": st.column_config.DatetimeColumn("When", format="D MMM YYYY, HH:mm:ss"),
                       "username_attempted": "Username typed", "full_name": "Account", "role_code": "Role",
                       "success": "OK", "failure_reason": "Why it failed"},
        alt="The latest sign-in attempts, successful or not",
    )

# ---------------------------------------------------------------------------
# Data pipeline
# ---------------------------------------------------------------------------
with tab_etl:
    runs = admin_data.etl_runs(conn)
    if not runs.empty:
        with st.container(horizontal=True):
            st.metric("Runs", len(runs), border=True)
            st.metric("Rows loaded", f"{int(runs.rows_loaded.sum()):,}", border=True)
            st.metric("Rows rejected", f"{int(runs.rows_rejected.sum()):,}", border=True)
            st.metric("Unbalanced successful runs", int(((runs.status == "SUCCESS") & (runs.balanced == "N")).sum()),
                      border=True, help="A SUCCESS run must satisfy read = loaded + rejected.")
    st.dataframe(
        runs, hide_index=True,
        column_config={"run_id": "Run", "source": "Source", "status": "Status",
                       "started_at": st.column_config.DatetimeColumn("Started", format="D MMM YYYY, HH:mm"),
                       "finished_at": st.column_config.DatetimeColumn("Finished", format="D MMM YYYY, HH:mm"),
                       "rows_read": st.column_config.NumberColumn("Read", format="localized"),
                       "rows_loaded": st.column_config.NumberColumn("Loaded", format="localized"),
                       "rows_rejected": st.column_config.NumberColumn("Rejected", format="localized"),
                       "balanced": st.column_config.CheckboxColumn("Balanced"),
                       "triggered_by": "By", "error_message": "Error"},
        alt="ETL runs with their row counts and balance check",
    )
    st.subheader("Why rows were rejected")
    summary = admin_data.reject_summary(conn)
    if summary.empty:
        st.caption("No rejected rows.")
    else:
        st.dataframe(summary, hide_index=True,
                     column_config={"run_id": "Run", "source": "Source", "reason_code": "Reason",
                                    "example_reason": "Example", "rows_rejected": st.column_config.NumberColumn(
                                        "Rows", format="localized")},
                     alt="Rejected rows per run and reason")
        keys = list(zip(summary.run_id, summary.reason_code))
        pick = st.selectbox("Show the rows of", keys, key="ad_reject_pick",
                            format_func=lambda k: f"run {k[0]}  ·  {k[1]}")
        st.dataframe(admin_data.rejected_rows(conn, int(pick[0]), pick[1]), hide_index=True,
                     column_config={"source_file": "File", "source_line": "Line", "target_table": "Target",
                                    "reason_text": "Reason", "raw_record_start": "Source row (start)"},
                     alt="Rejected source rows with their reason")
