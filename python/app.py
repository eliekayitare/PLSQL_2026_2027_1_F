from contextlib import contextmanager

import oracledb
import pandas as pd
import streamlit as st

st.set_page_config(page_title="Vehicle Safety Tracker", layout="wide")

DSN = "localhost:1521/XEPDB1"
DB_USER = "NHTSA_PROJ"


def plsql_message(e):
    """Return the message raised by PL/SQL, without the technical stack lines."""
    error_obj = e.args[0]
    text = getattr(error_obj, "message", str(error_obj))
    lines = []
    for line in text.splitlines():
        if line.startswith("ORA-06512") or line.startswith("ORA-04088"):
            break
        lines.append(line)
    return "\n".join(lines).strip()


@contextmanager
def show_errors():
    """Run an action; if PL/SQL refuses it, show the database message on the page."""
    try:
        yield
    except oracledb.DatabaseError as e:
        st.error(plsql_message(e))


def query(sql, **binds):
    cur = st.session_state["conn"].cursor()
    cur.execute(sql, binds)
    columns = [c[0].lower() for c in cur.description]
    rows = cur.fetchall()
    cur.close()
    return pd.DataFrame(rows, columns=columns)


# ---------------------------------------------------------------- login
if "conn" not in st.session_state:
    st.title("Vehicle Safety Recall and Complaint Tracker")
    st.caption("Connect to the database to start.")
    password = st.text_input("Password for " + DB_USER, type="password")
    if st.button("Connect"):
        try:
            st.session_state["conn"] = oracledb.connect(user=DB_USER, password=password, dsn=DSN)
            st.rerun()
        except oracledb.DatabaseError as e:
            st.error(plsql_message(e))
    st.stop()

conn = st.session_state["conn"]

# ---------------------------------------------------------------- sidebar
st.sidebar.title("Vehicle Safety Tracker")
users = query("""SELECT u.user_id, u.username, r.role_name, u.status
                 FROM users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id""")
labels = {int(r.user_id): f"{r.username} ({r.role_name}, {r.status})" for r in users.itertuples()}
acting_user = st.sidebar.selectbox("Acting as", list(labels), format_func=lambda i: labels[i])
page = st.sidebar.radio("Page", ["Alerts", "Thresholds", "Users", "History", "Reports"])
st.sidebar.caption("This website has no business rules. Every action calls a PL/SQL package, "
                   "and the rule messages come from the database.")

# ---------------------------------------------------------------- alerts
if page == "Alerts":
    st.header("Alerts")
    left, right = st.columns(2)

    with left:
        st.subheader("Acknowledge an alert")
        ack_id = st.number_input("Alert ID", min_value=1, step=1, key="ack_id")
        if st.button("Acknowledge"):
            with show_errors():
                cur = conn.cursor()
                cur.execute("BEGIN nhtsa_rules_pkg.acknowledge_alert(:u, :a); END;",
                            u=acting_user, a=int(ack_id))
                cur.close()
                st.success(f"Alert {int(ack_id)} acknowledged.")

    with right:
        st.subheader("Resolve an alert")
        res_id = st.number_input("Alert ID", min_value=1, step=1, key="res_id")
        note = st.text_area("Status note (what was done)")
        if st.button("Resolve"):
            with show_errors():
                cur = conn.cursor()
                cur.execute("BEGIN nhtsa_rules_pkg.resolve_alert(:u, :a, :n); END;",
                            u=acting_user, a=int(res_id), n=note)
                cur.close()
                st.success(f"Alert {int(res_id)} resolved.")

    show = st.radio("Show", ["Open (new and acknowledged)", "Resolved", "All"], horizontal=True)
    condition = {"Open (new and acknowledged)": "WHERE a.status IN ('NEW', 'ACKNOWLEDGED')",
                 "Resolved": "WHERE a.status = 'RESOLVED'",
                 "All": ""}[show]
    alerts = query(f"""
        SELECT a.alert_id, mk.make_name, md.model_name, a.severity, a.status,
               a.complaint_count, a.period_start, a.period_end, a.status_note
        FROM   alerts a
        JOIN   models md ON md.model_id = a.model_id
        JOIN   makes  mk ON mk.make_id  = md.make_id
        {condition}
        ORDER  BY CASE a.severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
                  a.created_at DESC
        FETCH FIRST 200 ROWS ONLY""")
    st.dataframe(alerts, width="stretch", hide_index=True)

# ---------------------------------------------------------------- thresholds
elif page == "Thresholds":
    st.header("Thresholds")
    st.write("An alert is raised when a model reaches these complaint counts within the period. "
             "Leave the model ID empty to change the default threshold.")
    with st.form("threshold_form"):
        model_text = st.text_input("Model ID (empty = default for all models)")
        period = st.number_input("Period (days)", min_value=1, value=30, step=1)
        c1, c2, c3 = st.columns(3)
        watch = c1.number_input("Watch at", value=10, step=1)
        warning = c2.number_input("Warning at", value=25, step=1)
        critical = c3.number_input("Critical at", value=50, step=1)
        submitted = st.form_submit_button("Save threshold")
    if submitted:
        with show_errors():
            cur = conn.cursor()
            out = cur.var(int)
            model_id = int(model_text) if model_text.strip() else None
            cur.execute("BEGIN nhtsa_rules_pkg.set_threshold(:u, :m, :p, :w, :wa, :c, :o); END;",
                        u=acting_user, m=model_id, p=int(period), w=int(watch),
                        wa=int(warning), c=int(critical), o=out)
            st.success(f"Threshold {int(out.getvalue())} saved.")
            cur.close()
    st.dataframe(query("""SELECT threshold_id, model_id, period_days, watch_count, warning_count,
                                 critical_count, set_by, updated_at
                          FROM thresholds ORDER BY threshold_id"""),
                 width="stretch", hide_index=True)

# ---------------------------------------------------------------- users
elif page == "Users":
    st.header("Users")
    left, right = st.columns(2)

    with left:
        st.subheader("Create a user")
        with st.form("create_user_form"):
            username = st.text_input("Username")
            full_name = st.text_input("Full name")
            email = st.text_input("Email")
            role_names = query("SELECT role_name FROM roles ORDER BY role_id")["role_name"].tolist()
            role = st.selectbox("Role", role_names)
            created = st.form_submit_button("Create user")
        if created:
            with show_errors():
                cur = conn.cursor()
                out = cur.var(int)
                cur.execute("BEGIN nhtsa_rules_pkg.create_user(:a, :u, :f, :e, :r, :o); END;",
                            a=acting_user, u=username, f=full_name, e=email, r=role, o=out)
                st.success(f"User {int(out.getvalue())} created.")
                cur.close()

    with right:
        st.subheader("Activate or deactivate a user")
        target = st.selectbox("User", list(labels), format_func=lambda i: labels[i], key="target_user")
        new_status = st.radio("New status", ["ACTIVE", "INACTIVE"], horizontal=True)
        if st.button("Change status"):
            with show_errors():
                cur = conn.cursor()
                cur.execute("BEGIN nhtsa_rules_pkg.set_user_status(:a, :t, :s); END;",
                            a=acting_user, t=int(target), s=new_status)
                cur.close()
                st.success("Status changed.")

    st.dataframe(query("""SELECT u.user_id, u.username, u.full_name, r.role_name, u.status, u.created_at
                          FROM users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id"""),
                 width="stretch", hide_index=True)

# ---------------------------------------------------------------- history
elif page == "History":
    st.header("History: who changed what, and when")
    st.dataframe(query("""SELECT h.history_id, h.changed_at, u.username AS changed_by, h.table_name,
                                 h.record_id, h.action, h.column_name, h.old_value, h.new_value
                          FROM audit_history h
                          LEFT JOIN users u ON u.user_id = h.changed_by_user_id
                          ORDER BY h.history_id DESC
                          FETCH FIRST 100 ROWS ONLY"""),
                 width="stretch", hide_index=True)

# ---------------------------------------------------------------- reports
else:
    st.header("Reports")
    report = st.selectbox("Report", ["Most serious complaints by model",
                                     "Early warning: rising complaints, no recall",
                                     "Months above forecast"])
    if report == "Most serious complaints by model":
        data = query("""SELECT make_name, model_name, total_complaints, serious_complaints,
                               fire_complaints, people_injured, deaths
                        FROM v_q1_model_safety ORDER BY serious_complaints DESC
                        FETCH FIRST 20 ROWS ONLY""")
        st.bar_chart(data.set_index(data["make_name"] + " " + data["model_name"])["serious_complaints"])
    elif report == "Early warning: rising complaints, no recall":
        data = query("""SELECT make_name, model_name, previous_12m, recent_12m, increase, pct_increase
                        FROM v_q3_early_warning ORDER BY increase DESC FETCH FIRST 20 ROWS ONLY""")
    else:
        data = query("""SELECT make_name, target_month, predicted_count, actual_count,
                               pct_over_forecast, status
                        FROM v_forecast_status WHERE status = 'ABOVE FORECAST'
                        ORDER BY pct_over_forecast DESC FETCH FIRST 20 ROWS ONLY""")
    st.dataframe(data, width="stretch", hide_index=True)
