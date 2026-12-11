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


def show_table(data, **kwargs):
    if data.empty:
        st.info("Nothing to show yet.")
    else:
        st.dataframe(data, width="stretch", hide_index=True)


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
page = st.sidebar.radio("Page", ["Alerts", "Thresholds", "Add complaint", "Users", "History", "Reports"])
st.sidebar.caption("This website has no business rules. Every action calls a PL/SQL package, "
                   "and the rule messages come from the database.")

# ---------------------------------------------------------------- alerts
if page == "Alerts":
    st.header("Alerts")
    choices = query("""
        SELECT a.alert_id, mk.make_name, md.model_name, a.severity, a.status
        FROM   alerts a
        JOIN   models md ON md.model_id = a.model_id
        JOIN   makes  mk ON mk.make_id  = md.make_id
        ORDER  BY CASE a.severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
                  a.created_at DESC
        FETCH FIRST 200 ROWS ONLY""")
    alert_labels = {int(r.alert_id): f"#{int(r.alert_id)}  {r.make_name} {r.model_name} - {r.severity} - {r.status}"
                    for r in choices.itertuples()}
    left, right = st.columns(2)

    with left:
        st.subheader("Acknowledge an alert")
        ack_id = st.selectbox("Alert", list(alert_labels), format_func=lambda i: alert_labels[i], key="ack_id")
        if st.button("Acknowledge"):
            if ack_id is None:
                st.info("There are no alerts yet.")
            else:
                with show_errors():
                    cur = conn.cursor()
                    cur.execute("BEGIN nhtsa_rules_pkg.acknowledge_alert(:u, :a); END;",
                                u=acting_user, a=int(ack_id))
                    cur.close()
                    st.success(f"Alert {int(ack_id)} acknowledged.")

    with right:
        st.subheader("Resolve an alert")
        res_id = st.selectbox("Alert", list(alert_labels), format_func=lambda i: alert_labels[i], key="res_id")
        note = st.text_area("Status note (what was done)")
        if st.button("Resolve"):
            if res_id is None:
                st.info("There are no alerts yet.")
            else:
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
    show_table(alerts)

# ---------------------------------------------------------------- thresholds
elif page == "Thresholds":
    st.header("Thresholds")
    st.write("An alert is raised when a model reaches these complaint counts within the period.")

    makes = query("SELECT make_id, make_name FROM makes ORDER BY make_name")
    make_labels = {int(r.make_id): r.make_name for r in makes.itertuples()}
    make_choice = st.selectbox("Applies to", [None] + list(make_labels),
                               format_func=lambda i: "All models (default threshold)" if i is None else make_labels[i])
    model_id = None
    if make_choice is not None:
        models = query("SELECT model_id, model_name FROM models WHERE make_id = :m ORDER BY model_name",
                       m=make_choice)
        model_labels = {int(r.model_id): r.model_name for r in models.itertuples()}
        model_id = st.selectbox("Model", list(model_labels), format_func=lambda i: model_labels[i])

    with st.form("threshold_form"):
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
            cur.execute("BEGIN nhtsa_rules_pkg.set_threshold(:u, :m, :p, :w, :wa, :c, :o); END;",
                        u=acting_user, m=model_id, p=int(period), w=int(watch),
                        wa=int(warning), c=int(critical), o=out)
            st.success(f"Threshold {int(out.getvalue())} saved.")
            cur.close()
    show_table(query("""
        SELECT t.threshold_id,
               CASE WHEN t.model_id IS NULL THEN 'ALL MODELS (default)'
                    ELSE mk.make_name || ' ' || md.model_name END AS applies_to,
               t.period_days, t.watch_count, t.warning_count, t.critical_count,
               u.username AS set_by, t.updated_at
        FROM   thresholds t
        LEFT   JOIN models md ON md.model_id = t.model_id
        LEFT   JOIN makes  mk ON mk.make_id  = md.make_id
        LEFT   JOIN users  u  ON u.user_id   = t.set_by
        ORDER  BY t.threshold_id"""))

# ---------------------------------------------------------------- add complaint
elif page == "Add complaint":
    st.header("Add a complaint")
    st.write("The database checks the rules, fills in the severity, updates the totals and raises or "
             "escalates the alert.")

    with st.expander("Models one complaint below the Watch threshold (no open alert)"):
        st.write("Add a complaint dated on the model's latest date and an alert is raised.")
        show_table(query("""SELECT make_name, model_name, latest_date, complaints_in_period, watch_count
                            FROM v_near_threshold ORDER BY make_name, model_name
                            FETCH FIRST 15 ROWS ONLY"""))

    makes = query("SELECT make_id, make_name FROM makes ORDER BY make_name")
    make_labels = {int(r.make_id): r.make_name for r in makes.itertuples()}
    make_choice = st.selectbox("Make", list(make_labels), format_func=lambda i: make_labels[i])
    models = query("SELECT model_id, model_name FROM models WHERE make_id = :m ORDER BY model_name",
                   m=make_choice)
    model_labels = {int(r.model_id): r.model_name for r in models.itertuples()}
    model_choice = st.selectbox("Model", list(model_labels), format_func=lambda i: model_labels[i])

    latest = None
    if model_choice is not None:
        info = query("SELECT MAX(received_date) AS latest, COUNT(*) AS n FROM complaints WHERE model_id = :m",
                     m=model_choice)
        if int(info["n"][0]) > 0:
            latest = pd.to_datetime(info["latest"][0]).date()
            st.caption(f"This model has {int(info['n'][0])} complaints. The latest was received on {latest}.")

    with st.form("complaint_form"):
        c1, c2 = st.columns(2)
        model_year = c1.number_input("Model year", value=2020, step=1)
        received = c2.date_input("Received date", value=latest if latest else pd.Timestamp.today().date())
        c3, c4 = st.columns(2)
        crash = c3.checkbox("Crash")
        fire = c4.checkbox("Fire")
        c5, c6 = st.columns(2)
        injured = c5.number_input("People injured", value=0, step=1)
        deaths = c6.number_input("Deaths", value=0, step=1)
        state = st.text_input("State (2 letters)", value="")
        description = st.text_area("Description")
        submitted = st.form_submit_button("Add complaint")
    if submitted:
        with show_errors():
            cur = conn.cursor()
            out = cur.var(int)
            cur.execute("""BEGIN nhtsa_complaint_pkg.add_complaint(:u, :m, :y, :d, :cr, :fi, :inj, :de, :st, :ds, :o);
                           END;""",
                        u=acting_user, m=model_choice, y=int(model_year), d=received,
                        cr="Y" if crash else "N", fi="Y" if fire else "N",
                        inj=int(injured), de=int(deaths), st=state, ds=description, o=out)
            st.success(f"Complaint {int(out.getvalue())} added. Open the Alerts page to see whether an alert was raised.")
            cur.close()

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

    show_table(query("""SELECT u.user_id, u.username, u.full_name, r.role_name, u.status, u.created_at
                          FROM users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id"""))

# ---------------------------------------------------------------- history
elif page == "History":
    st.header("History: who changed what, and when")
    show_table(query("""SELECT h.history_id, h.changed_at, u.username AS changed_by, h.table_name,
                                 h.record_id, h.action, h.column_name, h.old_value, h.new_value
                          FROM audit_history h
                          LEFT JOIN users u ON u.user_id = h.changed_by_user_id
                          ORDER BY h.history_id DESC
                          FETCH FIRST 100 ROWS ONLY"""))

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
    show_table(data)
