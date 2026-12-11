"""
Land Parcel Tracker - website (Option A)

The website has NO business rules. Every action calls a PL/SQL procedure in
pkg_land (or pkg_access for viewing), and shows Oracle's answer on the page:
the OK message in green, or the PL/SQL error (ORA-200xx) in red.

Run from the land_final folder (Git Bash):
    export LAND_DB_PASSWORD='your land_db password'
    py -m streamlit run web/app.py
"""
import datetime as dt
import os

import oracledb
import pandas as pd
import streamlit as st

DSN = "localhost:1521/XEPDB1"
st.set_page_config(page_title="Land Parcel Tracker", layout="wide")


# ---------------------------------------------------------------------------
# Database helpers
# ---------------------------------------------------------------------------
@st.cache_resource
def connect(password):
    return oracledb.connect(user="land_db", password=password, dsn=DSN)


def query(sql, **binds):
    """Run a SELECT and return a DataFrame."""
    with con.cursor() as cur:
        cur.execute(sql, binds)
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)


def read_output(cur):
    """Collect the DBMS_OUTPUT lines that the procedure printed."""
    line, status, lines = cur.var(str), cur.var(int), []
    while True:
        cur.callproc("dbms_output.get_line", (line, status))
        if status.getvalue() != 0:
            return lines
        lines.append(line.getvalue() or "")


def call(procedure, args):
    """Call a PL/SQL procedure and show its messages or its error on the page."""
    with con.cursor() as cur:
        cur.callproc("dbms_output.enable", [None])
        try:
            cur.callproc(procedure, args)
            ok = True
        except oracledb.DatabaseError as e:
            ok, error = False, e.args[0].message.splitlines()[0]
        for text in read_output(cur):
            if text.startswith("WARNING"):
                st.warning(text)
            elif text:
                st.success(text) if ok else st.info(text)
        if not ok:
            st.error(error)
    return ok


def allowed(action):
    """Ask PL/SQL (pkg_access) whether this user may do this action."""
    with con.cursor() as cur:
        try:
            cur.callproc("pkg_access.check_access", [user, action])
            return True
        except oracledb.DatabaseError as e:
            st.error(e.args[0].message.splitlines()[0])
            return False
        finally:
            cur.callproc("pkg_access.clear_actor")


def lookup(table):
    """Fixed lists (land use, unit, role...) as {label: id} for drop-downs."""
    df = query(f"SELECT * FROM {table} ORDER BY 1")
    return {str(row.iloc[1]): int(row.iloc[0]) for _, row in df.iterrows()}


# ---------------------------------------------------------------------------
# Connection: the land_db password comes from the LAND_DB_PASSWORD
# environment variable, so end users never see it.
# ---------------------------------------------------------------------------
db_password = os.environ.get("LAND_DB_PASSWORD")
if not db_password:
    st.error("Set the LAND_DB_PASSWORD environment variable before starting the website.")
    st.stop()
con = connect(db_password)

# ---------------------------------------------------------------------------
# Login page: the check is done by PL/SQL (pkg_auth.login)
# ---------------------------------------------------------------------------
if "user" not in st.session_state:
    st.title("Land Parcel Tracker")
    st.caption("Rwanda land parcel registration and dispute tracking")
    left, middle, right = st.columns([1, 1.2, 1])
    with middle:
        with st.form("login"):
            st.subheader("Log in")
            username = st.text_input("Username")
            password = st.text_input("Password", type="password")
            if st.form_submit_button("Log in", use_container_width=True):
                with con.cursor() as cur:
                    try:
                        st.session_state.user = cur.callfunc("pkg_auth.login", str,
                                                             [username, password])
                        st.rerun()
                    except oracledb.DatabaseError as e:
                        st.error(e.args[0].message.splitlines()[0])
    st.stop()

user = st.session_state.user
users = query("SELECT username FROM app_user ORDER BY username")["username"].tolist()
me = query("SELECT u.full_name, u.is_active, u.household_id, u.role_id "
           "FROM app_user u WHERE u.username = :u", u=user).iloc[0]
roles = {v: k for k, v in lookup("role").items()}   # {role_id: role name}

st.sidebar.title("Land Parcel Tracker")
st.sidebar.write(f"**{me['full_name']}** ({user})")
st.sidebar.write(f"Role: {roles.get(int(me['role_id']), me['role_id'])}")
if st.sidebar.button("Log out"):
    del st.session_state.user
    st.rerun()
st.sidebar.caption("Every action is checked by PL/SQL, not by this website.")

st.title("Land Parcel Tracker")
tab_parcel, tab_officer, tab_owner, tab_admin, tab_report = st.tabs(
    ["Parcels", "Land officer", "Landowner", "Administrator", "Reports"])

# ---------------------------------------------------------------------------
# Parcels (VIEW_PARCEL)
# ---------------------------------------------------------------------------
with tab_parcel:
    st.subheader("Look up a parcel")
    pid = st.number_input("Parcel id", min_value=1, step=1, key="view_pid")
    if st.button("Show parcel") and allowed("VIEW_PARCEL"):
        df = query("SELECT ps.*, pkg_predict.risk_pct(ps.parcel_id) AS risk_pct "
                   "FROM v_ai_parcel_summary ps WHERE ps.parcel_id = :p", p=pid)
        if df.empty:
            st.warning(f"Parcel {pid} does not exist.")
        else:
            st.dataframe(df.T.rename(columns={0: "value"}), use_container_width=True)

    if pd.notna(me["household_id"]):
        st.subheader("My parcels")
        if st.button("Show my parcels") and allowed("VIEW_PARCEL"):
            st.dataframe(query("SELECT parcel_id, parcel_no, sector_key, land_use_name, area_sqm, "
                               "is_registered, status, disputes_open FROM v_ai_parcel_summary "
                               "WHERE household_id = :h ORDER BY parcel_no", h=int(me["household_id"])),
                         use_container_width=True)

# ---------------------------------------------------------------------------
# Land officer actions (pkg_land)
# ---------------------------------------------------------------------------
with tab_officer:
    land_uses, units = lookup("land_use"), lookup("unit")
    acquisitions, dispute_types = lookup("acquisition_type"), lookup("dispute_type")

    with st.form("register"):
        st.subheader("Register a new parcel")
        c1, c2, c3 = st.columns(3)
        household = c1.number_input("Household id", min_value=1, step=1)
        parcel_no = c2.number_input("Parcel number", min_value=1, step=1)
        area = c3.number_input("Area", value=0.0)
        land_use = c1.selectbox("Land use", list(land_uses))
        unit = c2.selectbox("Unit", list(units))
        acq = c3.selectbox("Acquired by", ["(unknown)"] + list(acquisitions))
        if st.form_submit_button("Register"):
            call("pkg_land.register_parcel",
                 [user, household, parcel_no, land_uses[land_use], area, units[unit],
                  acquisitions.get(acq)])

    with st.form("transfer"):
        st.subheader("Transfer a parcel")
        c1, c2 = st.columns(2)
        t_parcel = c1.number_input("Parcel id", min_value=1, step=1)
        t_to = c2.number_input("New household id", min_value=1, step=1)
        if st.form_submit_button("Transfer"):
            call("pkg_land.transfer_parcel", [user, t_parcel, t_to])

    with st.form("open_dispute"):
        st.subheader("Open a dispute")
        c1, c2 = st.columns(2)
        d_parcel = c1.number_input("Parcel id", min_value=1, step=1)
        d_type = c2.selectbox("Dispute type", list(dispute_types))
        notes = st.text_input("Notes")
        if st.form_submit_button("Open dispute"):
            call("pkg_land.open_dispute", [user, d_parcel, dispute_types[d_type], notes or None])

    with st.form("close_dispute"):
        st.subheader("Close a dispute")
        c1, c2 = st.columns(2)
        dispute_id = c1.number_input("Dispute id", min_value=1, step=1)
        resolved = c2.date_input("Resolution date", value=dt.date.today())
        if st.form_submit_button("Close dispute"):
            call("pkg_land.close_dispute",
                 [user, dispute_id, dt.datetime.combine(resolved, dt.time())])

# ---------------------------------------------------------------------------
# Landowner (pkg_land.request_transfer)
# ---------------------------------------------------------------------------
with tab_owner:
    with st.form("request"):
        st.subheader("Ask the land officers to transfer one of my parcels")
        c1, c2 = st.columns(2)
        r_parcel = c1.number_input("My parcel id", min_value=1, step=1)
        r_to = c2.number_input("New household id", min_value=1, step=1)
        if st.form_submit_button("Send request"):
            call("pkg_land.request_transfer", [user, r_parcel, r_to])

# ---------------------------------------------------------------------------
# Administrator (pkg_land.create_user, set_user_active, history)
# ---------------------------------------------------------------------------
with tab_admin:
    with st.form("create_user"):
        st.subheader("Create a user")
        c1, c2 = st.columns(2)
        new_user = c1.text_input("Username")
        full_name = c2.text_input("Full name")
        role_name = c1.selectbox("Role", list(roles.values()))
        new_household = c2.number_input("Household id (landowners only, 0 = none)", min_value=0, step=1)
        if st.form_submit_button("Create user"):
            call("pkg_land.create_user",
                 [user, new_user, full_name, role_name, new_household or None])

    with st.form("set_active"):
        st.subheader("Switch an account on or off")
        c1, c2 = st.columns(2)
        target = c1.selectbox("User", users, key="active_user")
        active = c2.radio("Active", ["Y", "N"], horizontal=True)
        if st.form_submit_button("Save"):
            call("pkg_land.set_user_active", [user, target, active])

    with st.form("set_password"):
        st.subheader("Set a user's password")
        c1, c2 = st.columns(2)
        pw_user = c1.selectbox("User", users, key="pw_user")
        pw_new = c2.text_input("New password", type="password")
        if st.form_submit_button("Set password"):
            call("pkg_auth.set_password", [user, pw_user, pw_new])

    st.subheader("History")
    if st.button("Show the latest changes") and allowed("VIEW_HISTORY"):
        st.dataframe(query("SELECT * FROM audit_log ORDER BY 1 DESC FETCH FIRST 20 ROWS ONLY"),
                     use_container_width=True)

# ---------------------------------------------------------------------------
# Reports (VIEW_REPORT)
# ---------------------------------------------------------------------------
with tab_report:
    if st.button("Show the sector report") and allowed("VIEW_REPORT"):
        st.subheader("Sectors with the most open disputes")
        st.dataframe(query("SELECT s.sector_key, s.parcels, s.registered_parcels, s.disputed_parcels, "
                           "s.open_disputes, s.dispute_rate_pct, r.sector_rate_pct AS risk_pct "
                           "FROM v_ai_sector_stats s LEFT JOIN v_ai_sector_risk r "
                           "ON r.sector_key = s.sector_key ORDER BY s.open_disputes DESC"),
                     use_container_width=True)
        st.subheader("Latest alerts")
        st.dataframe(query("SELECT alert_id, alert_type, message, created_at FROM alert "
                           "ORDER BY alert_id DESC FETCH FIRST 10 ROWS ONLY"),
                     use_container_width=True)
