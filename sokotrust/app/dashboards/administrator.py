"""Administrator: users, roles, activity and system settings."""
import re

import streamlit as st

import charts
import ui
from dashboards import shared
from dashboards.shared import me
from db import act, cached
from layout import ROLE_LABEL


def users():
    """All accounts; roles is a list of codes."""
    df = cached("SELECT user_id, username, full_name, email, phone, account_status, roles, failed_logins, created_at, last_login_at "
                "FROM v_user_accounts ORDER BY user_id")
    return df.assign(roles=[[r for r in (x or "").split(",") if r] for x in df.roles])


def role_names(codes):
    return ", ".join(ROLE_LABEL.get(c, c) for c in codes) or "No role"


def choose_user(df, key):
    uid = ui.pick("Choose a user (type to search)", df, "user_id", "full_name", "username", key=key)
    return df[df.user_id == uid].iloc[0]


def overview():
    df = users()
    has = {r: int(df.roles.map(lambda x: r in x).sum()) for r in ROLE_LABEL}
    active = int((df.account_status == "ACTIVE").sum())
    ui.stats([("Total users", len(df), "group"), ("Active accounts", active, "how_to_reg"),
              ("Inactive accounts", len(df) - active, "person_off", "", "warn" if active < len(df) else ""),
              ("Consumers", has["CONSUMER"], "shopping_bag"), ("Sellers", has["SELLER"], "storefront"),
              ("RDB officers", has["RDB_OFFICER"], "badge"), ("Compliance officers", has["COMPLIANCE_OFFICER"], "gavel"),
              ("RICA inspectors", has["RICA_INSPECTOR"], "policy")])
    st.caption("These are people who can log in. The imported Olist customers and sellers have no user accounts.")
    c1, c2 = st.columns(2)
    with c1:
        roles = df.explode("roles").roles.value_counts().rename(index=ROLE_LABEL).rename_axis("role").reset_index(name="users")
        charts.bar(roles, "role", "users", "Users by role", horizontal=True)
    with c2:
        logins = cached("SELECT TRUNC(CAST(action_ts AS DATE)) login_day, COUNT(*) logins FROM v_rica_audit WHERE action = 'LOGIN' "
                        "AND outcome = 'SUCCESS' GROUP BY TRUNC(CAST(action_ts AS DATE)) ORDER BY 1 DESC FETCH FIRST 14 ROWS ONLY")
        logins = logins.sort_values("login_day").assign(login_day=lambda d: d.login_day.map(ui.day))
        charts.bar(logins, "login_day", "logins", "Successful log-ins per day")
    ui.section("Latest refused actions", "Oracle blocked these because a rule or permission did not allow them")
    ui.table(cached("SELECT action_ts, app_username, action, table_name, record_id, new_value, outcome FROM v_rica_audit "
                    "WHERE outcome = 'DENIED' ORDER BY audit_id DESC FETCH FIRST 6 ROWS ONLY"), empty_text="No refused actions")


def manage():
    df = users()
    c1, c2, c3 = st.columns([2, 1.2, 1])
    text = c1.text_input("Search name, username or e-mail", icon=":material/search:")
    role = c2.multiselect("Role", list(ROLE_LABEL), format_func=ROLE_LABEL.get, placeholder="All")
    status = c3.selectbox("Account", [None, "ACTIVE", "INACTIVE"], format_func=lambda s: "All" if s is None else ui.words(s))
    df = ui.search(df, text, "full_name", "username", "email")
    if role:
        df = df[df.roles.map(lambda x: bool(set(x) & set(role)))]
    if status:
        df = df[df.account_status == status]
    ui.table(df.assign(roles=df.roles.map(role_names)), empty_text="No users match these filters")
    if df.empty:
        return
    u = choose_user(df, "adm_user")
    uid = int(u.user_id)
    with ui.card("user"):
        ui.facts([("Full name", u.full_name), ("Username", u.username), ("E-mail", u.email), ("Phone", u.phone),
                  ("Account", (ui.pill(u.account_status),)), ("Roles", role_names(u.roles)), ("Last log-in", ui.day(u.last_login_at)),
                  ("Failed log-ins", int(u.failed_logins))])
        if u.account_status == "ACTIVE":
            if st.button("Deactivate account", icon=":material/person_off:"):
                ui.confirm(f"Deactivate {u.full_name}? They will not be able to log in. If they are a seller, their selling is blocked too.",
                           "Deactivate account", lambda _: act("proc", "SECURITY_PKG.SET_ACCOUNT_STATUS", me(), uid, "INACTIVE",
                                                               success="Account deactivated."))
        elif st.button("Activate account", type="primary", icon=":material/how_to_reg:"):
            act("proc", "SECURITY_PKG.SET_ACCOUNT_STATUS", me(), uid, "ACTIVE", success="Account activated.")
    ui.section("Recent activity of this user")
    ui.table(cached("SELECT action_ts, action, table_name, record_id, new_value, outcome FROM v_rica_audit WHERE app_user_id = :1 "
                    "ORDER BY audit_id DESC FETCH FIRST 50 ROWS ONLY", [uid]), empty_text="No activity recorded")


def create():
    with st.form("create_user"):
        c1, c2 = st.columns(2)
        name = c1.text_input("Full name", max_chars=120)
        username = c2.text_input("Username", max_chars=50)
        email = c1.text_input("E-mail", max_chars=120)
        phone = c2.text_input("Phone (optional)", placeholder="+250788123456")
        role = c1.selectbox("Role", list(ROLE_LABEL), format_func=ROLE_LABEL.get)
        d = shared.districts()
        dist = c2.selectbox("District", d.district_id.tolist(), format_func=d.set_index("district_id").district_name.get,
                            help="Used for consumers")
        pwd = c1.text_input("Temporary password", type="password", help="At least 8 characters, with letters and digits")
        if st.form_submit_button("Create user", type="primary", icon=":material/person_add:"):
            if not all(v.strip() for v in (name, username, email, pwd)):
                st.error("Please fill in the name, username, e-mail and password.")
            elif not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email.strip()):
                st.error("Please enter a valid e-mail address.")
            elif phone.strip() and not re.fullmatch(r"\+?[0-9]{9,15}", phone.strip()):
                st.error("Please enter the phone number with digits only, for example +250788123456.")
            else:
                act("func", "SECURITY_PKG.ADMIN_CREATE_USER", me(), username, pwd, name, email, phone.strip() or None, role, int(dist),
                    success=f"User {username.strip().lower()} created as {ROLE_LABEL[role]}.".replace("{", "(").replace("}", ")"))


def roles_page():
    df = users()
    info = cached("SELECT role_code, role_name, description FROM roles ORDER BY role_id")
    info["users"] = [int(df.roles.map(lambda x: r in x).sum()) for r in info.role_code]
    ui.table(info[["role_name", "description", "users"]])
    ui.section("Give or remove a role", "Oracle checks the role again for every action, so changes apply at once")
    u = choose_user(df, "role_user")
    uid = int(u.user_id)
    with ui.card("roles"):
        st.write(f"**{u.full_name}** currently has: {role_names(u.roles)}")
        a, b = st.columns(2, gap="medium")
        other = [r for r in ROLE_LABEL if r not in u.roles]
        with a:
            add = st.selectbox("Role to give", other, format_func=ROLE_LABEL.get, key=f"add_{uid}")
            if st.button("Give role", type="primary", disabled=not other):
                act("proc", "SECURITY_PKG.ASSIGN_ROLE", me(), uid, add, success=f"{ROLE_LABEL[add]} role given.")
        with b:
            rem = st.selectbox("Role to remove", u.roles, format_func=ROLE_LABEL.get, key=f"rem_{uid}")
            if st.button("Remove role", disabled=not u.roles):
                ui.confirm(f"Remove the role {ROLE_LABEL[rem]} from {u.full_name}?", "Remove role",
                           lambda _: act("proc", "SECURITY_PKG.REVOKE_ROLE", me(), uid, rem, success=f"{ROLE_LABEL[rem]} role removed."))


def activity():
    shared.audit_log("adm")


def settings():
    t1, t2 = st.tabs(["Business-rule settings", "Data import report"])
    with t1:
        cfg = cached("SELECT config_key, description, config_value, min_value, max_value, updated_at FROM system_config ORDER BY config_key")
        ui.table(cfg, height=420)
        key = st.selectbox("Setting to change", cfg.config_key.tolist())
        row = cfg[cfg.config_key == key].iloc[0]
        with st.form(f"cfg_{key}"):
            st.write(row.description)
            val = st.number_input("New value", value=float(row.config_value), min_value=None if ui.missing(row.min_value) else float(row.min_value),
                                  max_value=None if ui.missing(row.max_value) else float(row.max_value))
            if st.form_submit_button("Save setting", type="primary"):
                act("proc", "SECURITY_PKG.SET_CONFIG", me(), key, val, success="Setting saved. Oracle uses the new value from now on.")
    with t2:
        ui.table(cached("SELECT * FROM v_import_report ORDER BY import_id"))
        ui.section("Why rows were rejected")
        ui.table(cached("SELECT * FROM v_import_reject_reasons ORDER BY entity_name, rejected_rows DESC"))


def notifications():
    df = users()
    off = int((df.account_status == "INACTIVE").sum())
    denied = int(cached("SELECT COUNT(*) n FROM v_rica_audit WHERE outcome = 'DENIED' AND action_ts > SYSTIMESTAMP - INTERVAL '1' DAY").n[0])
    return [n for n in [off and (f"{off} inactive account(s)", "person_off", "User Management"),
                        denied and (f"{denied} refused action(s) in the last 24 hours", "block", "Activity Logs")] if n]


PAGES = [
    ("Overview", "dashboard", "Users and access", overview),
    ("User Management", "group", "Search, activate and deactivate accounts", manage),
    ("Create User", "person_add", "Add a new account", create),
    ("Roles and Permissions", "admin_panel_settings", "What each role may do, and who has it", roles_page),
    ("Activity Logs", "manage_search", "Who did what, and what was refused", activity),
    ("System Settings", "settings", "Business-rule limits and the data import report", settings),
    ("Platform Analytics", "monitoring", "The six analysis questions", shared.analysis),
    shared.AI_PAGE,
]
