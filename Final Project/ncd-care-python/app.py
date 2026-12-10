"""NCD-CARE dashboard. Every action calls a PL/SQL package; the database enforces the roles.
Run:  streamlit run app.py"""
import os
import time
from datetime import date, timedelta
import joblib
import oracledb
import pandas as pd
import streamlit as st
from db import connect, connect_ai
from score_screenings import score_pending
from chatbot import respond, HELP
from forecast import forecast_daily

st.set_page_config(page_title="NCD-CARE", page_icon="🩺", layout="wide")

CSS = """
<style>
#MainMenu, footer {visibility: hidden;}
.block-container {padding-top: 2rem; max-width: 1200px;}
h1, h2, h3 {color:#1E3A8A;}
div[data-testid="stMetric"] {background:#fff; border:1px solid #DBEAFE; border-top:4px solid #2563EB; border-radius:12px;
  padding:14px 18px; box-shadow:0 2px 6px rgba(37,99,235,.08);}
div[data-testid="stMetricLabel"] p {color:#475569; font-size:0.85rem;}
div[data-testid="stMetricValue"] {color:#1E3A8A;}
section[data-testid="stSidebar"] {background:#1E3A8A;}
section[data-testid="stSidebar"] * {color:#FFFFFF !important;}
section[data-testid="stSidebar"] a {border-radius:10px; padding:2px 6px; font-size:1.02rem;}
section[data-testid="stSidebar"] a:hover {background:rgba(255,255,255,.14);}
section[data-testid="stSidebar"] a[aria-current="page"] {background:#2563EB;}
section[data-testid="stSidebar"] span[data-testid="stIconMaterial"] {font-size:1.45rem; color:#BFDBFE !important;}
section[data-testid="stSidebar"] .stButton button {background:#2563EB; border:0; width:100%;}
.login-box {text-align:center; padding:1rem 0 0.5rem 0;}
.login-box h1 {color:#1D4ED8; margin-bottom:0;}
.risk-card {border-radius:14px; padding:18px 22px; margin:10px 0 18px 0;}
.risk-title {font-size:1.6rem; font-weight:800; letter-spacing:.5px;}
</style>
"""
st.markdown(CSS, unsafe_allow_html=True)

RISK_COLORS = {"High": "#FCE1E1", "Medium": "#FFF1D6", "Low": "#DDF3E4",
               "Defaulted": "#FCE1E1", "Pending": "#FFF1D6", "Done": "#DDF3E4",
               "Confirmed": "#DDF3E4", "Suspected": "#FFF1D6"}
RISK_TEXT = {"High": "#9B1C1C", "Medium": "#8A5A00", "Low": "#14532D",
             "Defaulted": "#9B1C1C", "Pending": "#8A5A00", "Done": "#14532D",
             "Confirmed": "#14532D", "Suspected": "#8A5A00"}


def _color_cell(v):
    key = str(v)
    if key in RISK_COLORS:
        return f"background-color:{RISK_COLORS[key]}; color:{RISK_TEXT[key]}; font-weight:600"
    return ""


def pretty(df):
    """Readable column names, short dates, colour for risk levels and statuses."""
    out = df.copy()
    for c in out.columns:
        if str(out[c].dtype).startswith("datetime"):
            out[c] = out[c].dt.strftime("%d %b %Y")
    out.columns = [c.replace("_", " ").capitalize().replace(" id", " ID") for c in out.columns]
    colored = [c for c in out.columns if c.lower() in ("risk level", "status", "level")]
    if colored:
        return out.style.map(_color_cell, subset=colored)
    return out

MODEL_PATH = os.environ.get("NCD_MODEL", "artifacts/risk_model_v1.joblib")


# ---------- database helpers (one connection per browser session, kept in session_state) ----------
@st.cache_resource(show_spinner=False)
def load_model(path):
    return joblib.load(path)


@st.cache_data(ttl=600, show_spinner=False)
def reference_list(_conn, sql):
    cur = _conn.cursor()
    cur.execute(sql)
    return {name: key for key, name in cur.fetchall()}


@st.cache_data(ttl=1800, show_spinner=False)
def cached_report(_conn, func, user):
    """Aggregated reports over the whole survey are slow and change rarely: keep them for 30 minutes.
    The user is part of the cache key, so a role never sees another role's cached result."""
    cur = _conn.cursor()
    rc = cur.var(oracledb.DB_TYPE_CURSOR)
    cur.execute(f"begin :c := {func}; end;", c=rc)
    out = rc.getvalue()
    cols = [d[0].lower() for d in out.description]
    return pd.DataFrame(out.fetchall(), columns=cols)


def db_today():
    """Today according to the database (its clock can differ from this computer's, for example UTC)."""
    cur = conn().cursor()
    cur.execute("select trunc(sysdate) from dual")
    return cur.fetchone()[0].date()


def conn():
    if "conn" not in st.session_state:
        st.session_state.conn = connect()
    return st.session_state.conn


@st.cache_resource(show_spinner=False)
def ai_conn():
    """One read-only connection (ai_reader) for the assistant, shared by all sessions. None if it is not set up."""
    try:
        return connect_ai()
    except oracledb.DatabaseError:
        return None


def ai_frame(view):
    """Reads one v_ai_* view with the read-only user ai_reader."""
    if not view.startswith("v_ai_"):
        raise ValueError("the assistant may only read v_ai_* views")
    c = ai_conn()
    cur = c.cursor()
    cur.execute(f"select * from ncd_care.{view}")
    df = pd.DataFrame(cur.fetchall(), columns=[d[0].lower() for d in cur.description])
    return df.drop(columns=["sort_order"], errors="ignore")


def frame(func, *args):
    """Calls a package function that returns a ref cursor and gives back a DataFrame."""
    cur = conn().cursor()
    rc = cur.var(oracledb.DB_TYPE_CURSOR)
    binds = {f"a{i}": a for i, a in enumerate(args)}
    placeholders = ", ".join(f":a{i}" for i in range(len(args)))
    cur.execute(f"begin :c := {func}({placeholders}); end;", c=rc, **binds)
    out = rc.getvalue()
    cols = [d[0].lower() for d in out.description]
    return pd.DataFrame(out.fetchall(), columns=cols)


def number(func, *args):
    cur = conn().cursor()
    out = cur.var(int)
    binds = {f"a{i}": a for i, a in enumerate(args)}
    placeholders = ", ".join(f":a{i}" for i in range(len(args)))
    cur.execute(f"begin :r := {func}({placeholders}); end;", r=out, **binds)
    conn().commit()
    return out.getvalue()


def call(proc, *args):
    cur = conn().cursor()
    binds = {f"a{i}": a for i, a in enumerate(args)}
    placeholders = ", ".join(f":a{i}" for i in range(len(args)))
    cur.execute(f"begin {proc}({placeholders}); end;", **binds)
    conn().commit()


def can(permission):
    """Permissions never change during a login, so each one is asked from the database only once."""
    cache = st.session_state.setdefault("perms", {})
    if permission not in cache:
        cur = conn().cursor()
        out = cur.var(int)
        cur.execute("begin :r := case when ncd_security_pkg.has_permission(:p) then 1 else 0 end; end;", r=out, p=permission)
        cache[permission] = out.getvalue() == 1
    return cache[permission]


def run(action, ok=None):
    """Runs an action and shows the database's own error text when a rule blocks it."""
    try:
        result = action()
        if ok:
            st.toast(ok, icon="✅")
        return result
    except oracledb.DatabaseError as e:
        conn().rollback()
        raw = str(e.args[0].message if e.args else e)
        friendly = {
            "UQ_SCR_PATIENT_DAY": "This patient already has a screening for that day. Only one screening per patient per day is allowed.",
            "UQ_PATIENTS_PHONE": "A patient with this phone number is already registered.",
        }
        msg = next((text for key, text in friendly.items() if key in raw), None)
        st.error(msg or raw.split("\nORA-06512")[0])
    return None


def run_df(action):
    """Like run, but always gives back a DataFrame (empty when the database refused)."""
    df = run(action)
    return pd.DataFrame() if df is None else df


def show(df, empty="Nothing to show."):
    if df.empty:
        st.info(empty, icon="ℹ️")
    else:
        st.dataframe(pretty(df), use_container_width=True, hide_index=True)


# ---------- login ----------
def login_page():
    _, mid, _ = st.columns([1, 1.2, 1])
    with mid:
        st.markdown('<div class="login-box"><h1>🩺 NCD-CARE</h1>'
                    '<p>Screening and care for diabetes and other non-communicable diseases</p></div>',
                    unsafe_allow_html=True)
        with st.form("login"):
            email = st.text_input("Email", placeholder="name@ncdcare.test")
            password = st.text_input("Password", type="password")
            go = st.form_submit_button("Log in", use_container_width=True, type="primary")
        if go:
            try:
                with st.spinner("Signing in..."):
                    cur = conn().cursor()
                    out = cur.var(int)
                    cur.execute("begin :r := ncd_security_pkg.login(:e, :p); end;", r=out, e=email.strip(), p=password)
                st.session_state.user = email.strip()
                st.rerun()
            except oracledb.DatabaseError as e:
                st.error(str(e.args[0].message).split("\nORA-06512")[0])


def logout():
    try:
        conn().cursor().execute("begin ncd_security_pkg.logout; end;")
        conn().close()
    except Exception:
        pass
    st.session_state.clear()
    st.rerun()


# ---------- pages ----------
def page_overview():
    st.title("Overview")
    unread = int(number("ncd_alert_pkg.unread_count"))
    if can("VIEW_CENTRE_PATIENTS"):
        alerts = frame("ncd_alert_pkg.get_open_alerts")
        due = frame("ncd_followup_pkg.get_due_followups", 7)
        todo = frame("ncd_risk_pkg.get_unscored_screenings") if can("RECORD_SCREENING") else pd.DataFrame()
        patients = frame("ncd_patient_pkg.list_patients", None)
        scr = frame("ncd_report_pkg.get_centre_screenings")
        today = db_today()
        today_n = 0
        if not scr.empty and "screening_date" in scr.columns:
            today_n = int((pd.to_datetime(scr["screening_date"]).dt.date == today).sum())
        st.caption(f"Today is {today:%A %d %B %Y} (database date)")
        c1, c2, c3, c4, c5, c6 = st.columns(6)
        c1.metric("Patients", len(patients))
        c2.metric("Screenings today", today_n)
        c3.metric("Open alerts", len(alerts))
        c4.metric("Follow-ups due", len(due))
        c5.metric("Waiting for a score", len(todo))
        c6.metric("Unread notifications", unread)
        cond = frame("ncd_condition_pkg.get_centre_conditions")
        if not cond.empty:
            st.subheader("Health conditions of your patients")
            st.caption("From each patient's latest screening. These are indicators, not diagnoses. Details are on the Conditions page.")
            k1, k2, k3, k4, k5 = st.columns(5)
            k1.metric("Hypertension", int((cond["hypertension"] == "Y").sum()))
            k2.metric("Obesity (BMI 30+)", int((cond["obese"] == "Y").sum()))
            k3.metric("High cholesterol", int((cond["high_chol"] == 1).sum()))
            k4.metric("Smokers", int((cond["smoker"] == 1).sum()))
            k5.metric("High diabetes risk", int((cond["diabetes_risk"] == "High").sum()))
        if can("DIAGNOSE"):
            n_req = len(run_df(lambda: frame("ncd_referral_request_pkg.get_requests")))
            if n_req:
                st.warning(f"{n_req} referral request(s) from nurses are waiting. Open Clinical work to decide.", icon="📨")
        l, r = st.columns(2)
        with l:
            st.subheader("Open alerts")
            show(alerts, "No open alerts. Everything is under control.")
        with r:
            st.subheader("Follow-ups due in 7 days or overdue")
            show(due, "No follow-ups due.")
    else:
        st.metric("Unread notifications", unread)
        st.write("Use the menu on the left to open your reports.")


def patient_card(pid):
    """The details of the patient being screened."""
    df = run_df(lambda: frame("ncd_patient_pkg.get_patient", pid))
    if df.empty:
        return
    row = df.iloc[0]
    with st.container(border=True):
        st.markdown("**Patient being screened**")
        cols = st.columns(4)
        shown = [(k, v) for k, v in row.items() if k != "patient_id"]
        for i, (k, v) in enumerate(shown):
            if hasattr(v, "strftime"):
                v = v.strftime("%d %b %Y")
            elif v is None or (not isinstance(v, str) and pd.isna(v)):
                v = "-"
            cols[i % 4].caption(k.replace("_", " ").capitalize())
            cols[i % 4].markdown(f"**{v}**")


def score_screening(sid):
    """The system decides the risk: the model scores the screening and the database stores the level."""
    if not os.path.exists(MODEL_PATH):
        return None
    bundle = load_model(MODEL_PATH)
    cur = conn().cursor()
    rc = cur.var(oracledb.DB_TYPE_CURSOR)
    cur.execute("begin :c := ncd_risk_pkg.get_model_inputs(:id); end;", c=rc, id=int(sid))
    out = rc.getvalue()
    cols = [d[0].lower() for d in out.description]
    row = dict(zip(cols, out.fetchone()))
    x = pd.DataFrame([[float(row[f]) for f in bundle["features"]]], columns=bundle["features"])
    score = round(float(bundle["pipeline"].predict_proba(x)[0, 1]), 4)
    aid = cur.var(int)
    cur.execute("begin :r := ncd_risk_pkg.store_prediction(:s, :sc, :m); end;", r=aid, s=int(sid), sc=score, m=bundle["method"])
    conn().commit()
    lv = cur.var(str)
    cur.execute("begin :l := ncd_risk_pkg.level_for_score(:s); end;", l=lv, s=score)
    return score, lv.getvalue()


def risk_card(level, score):
    style = {
        "High": ("#FDECEC", "#B42318", "A follow-up within 30 days and an alert were created automatically. Refer the patient to a doctor."),
        "Medium": ("#FFF4DC", "#B45309", "Give lifestyle advice and recheck at the next visit."),
        "Low": ("#E6F4EA", "#1E7B3A", "Routine screening. No follow-up is needed."),
    }
    bg, fg, advice = style.get(level, ("#EFF6FF", "#1E3A8A", ""))
    st.markdown(
        f'<div class="risk-card" style="background:{bg}; border-left:8px solid {fg};">'
        f'<div class="risk-title" style="color:{fg};">{level.upper()} RISK</div>'
        f'<div style="color:#0F172A;">Estimated chance of diabetes: <b>{score:.1%}</b></div>'
        f'<div style="color:#0F172A; margin-top:6px;">{advice}</div></div>', unsafe_allow_html=True)


def screening_form(pid):
    with st.form(f"scr{pid}", clear_on_submit=True):
        c1, c2, c3 = st.columns(3)
        bmi = c1.number_input("BMI", 10.0, 90.0, 25.0, 0.1)
        sys_bp = c2.number_input("Systolic BP", 60, 260, 120)
        dia_bp = c3.number_input("Diastolic BP", 30, 160, 80)
        c4, c5, c6 = st.columns(3)
        chol = c4.selectbox("High cholesterol", [0, 1], format_func=lambda v: "Yes" if v else "No")
        smoker = c5.selectbox("Smoker", [0, 1], format_func=lambda v: "Yes" if v else "No")
        act = c6.selectbox("Physical activity", [1, 0], format_func=lambda v: "Yes" if v else "No")
        gh = st.slider("General health (1 excellent - 5 poor)", 1, 5, 3)
        notes = st.text_input("Notes")
        go = st.form_submit_button("Save screening", type="primary")
    if go:
        sid = run(lambda: number("ncd_patient_pkg.record_screening", pid, bmi, sys_bp, dia_bp, chol, smoker, act, gh, notes or None))
        if sid:
            st.toast(f"Screening {int(sid)} saved", icon="✅")
            with st.spinner("The system is calculating the risk..."):
                result = run(lambda: score_screening(sid))
            if result:
                risk_card(result[1], result[0])
                if result[1] == "High" and can("SCHEDULE_FOLLOWUP") and not can("DIAGNOSE"):
                    st.info("High risk: open Referral requests in the menu to ask the doctor to refer this patient.", icon="📨")
            else:
                st.warning("Screening saved, but the model file was not found. Run train_risk_model.py, then use Risk scoring.")


def page_screening():
    st.title("Screening")
    st.caption("Record a new screening, then see the screenings of your health centre with their risk level.")
    if can("RECORD_SCREENING"):
        with st.expander("New screening", expanded=True):
            search = st.text_input("Find the patient by name", key="scr_search")
            pats = run_df(lambda: frame("ncd_patient_pkg.list_patients", search or None))
            if pats.empty:
                st.info("No patient found. Register the patient first on the Patients page.")
            else:
                labels = {f"{r.patient_id} - {r.full_name}": int(r.patient_id) for r in pats.head(50).itertuples()}
                pick = st.selectbox("Patient", list(labels), key="scr_pick")
                patient_card(labels[pick])
                screening_form(labels[pick])
    st.subheader("Screenings of your health centre")
    df = run_df(lambda: frame("ncd_report_pkg.get_centre_screenings"))
    cols = [c for c in ("screening_id", "patient_name", "screening_date", "bmi", "systolic_bp", "diastolic_bp",
                        "high_chol", "smoker", "risk_score", "risk_level", "screened_by_name") if c in df.columns]
    show(df[cols] if cols else df, "No screenings yet.")


def page_patients():
    st.title("Patients")
    can_register = can("REGISTER_PATIENT")
    if can_register:
        with st.expander("Register a patient"):
            districts = pd.read_sql if False else None
            dist = reference_list(conn(), "select district_id, district_name from districts order by district_name")
            with st.form("reg"):
                name = st.text_input("Full name")
                c1, c2, c3 = st.columns(3)
                sex = c1.selectbox("Sex", ["F", "M"])
                dob = c2.date_input("Date of birth", value=date(1980, 1, 1), min_value=date(1900, 1, 1), max_value=date.today())
                phone = c3.text_input("Phone")
                district = st.selectbox("District", list(dist))
                go = st.form_submit_button("Register")
            if go:
                pid = run(lambda: number("ncd_patient_pkg.register_patient", name, sex, dob, phone or None, dist[district]))
                if pid:
                    st.success(f"Patient registered (id {int(pid)}).")

    search = st.text_input("Search by name")
    df = run(lambda: frame("ncd_patient_pkg.list_patients", search or None))
    if df is None:
        return
    show(df, "No patients found.")
    if df.empty:
        return
    labels = {f"{r.patient_id} - {r.full_name}": int(r.patient_id) for r in df.itertuples()}
    pick = st.selectbox("Open a patient", list(labels))
    patient_detail(labels[pick])


def referral_request_box(pid):
    """Nurse: asks the doctor to refer a High risk patient. The doctor makes the referral."""
    hist = run_df(lambda: frame("ncd_risk_pkg.get_prediction_history", pid))
    if hist.empty or str(hist.iloc[0]["risk_level"]) != "High":
        return
    with st.expander("Ask the doctor to refer this patient", expanded=True):
        st.caption("The latest risk assessment is High. The doctor will decide on the referral.")
        note = st.text_input("Note for the doctor (optional)", key=f"rq_note{pid}")
        if st.button("Send request to the doctor", key=f"rq_btn{pid}", type="primary"):
            run(lambda: number("ncd_referral_request_pkg.request_referral", pid, note or None), "Request sent to the doctor.")


def patient_detail(pid):
    patient_card(pid)

    if can("SCHEDULE_FOLLOWUP") and not can("DIAGNOSE"):
        referral_request_box(pid)

    if can("RECORD_SCREENING"):
        with st.expander("Record a screening"):
            screening_form(pid)

    tabs = st.tabs(["Screenings", "Risk", "Follow-ups"] + (["Diagnoses", "Care plans", "Referrals"] if can("DIAGNOSE") else []))
    with tabs[0]:
        show(run_df(lambda: frame("ncd_patient_pkg.get_screenings", pid)))
    with tabs[1]:
        hist = run(lambda: frame("ncd_risk_pkg.get_prediction_history", pid))
        if hist is not None and not hist.empty:
            latest = hist.iloc[0]
            c1, c2 = st.columns(2)
            c1.metric("Latest risk", latest["risk_level"])
            c2.metric("Score", f"{float(latest['risk_score']):.1%}")
        show(hist if hist is not None else pd.DataFrame(), "Not scored yet.")
    with tabs[2]:
        show(run_df(lambda: frame("ncd_followup_pkg.get_patient_followups", pid)))
        if can("SCHEDULE_FOLLOWUP"):
            d = st.date_input("Schedule a follow-up on", value=date.today() + timedelta(days=14), min_value=date.today(), key=f"fu{pid}")
            if st.button("Schedule", key=f"fub{pid}"):
                run(lambda: number("ncd_followup_pkg.schedule_followup", pid, d, None), "Follow-up scheduled.")
    if can("CLOSE_FOLLOWUP"):
        with tabs[2]:
            fu = run_df(lambda: frame("ncd_followup_pkg.get_patient_followups", pid))
            if not fu.empty and "followup_id" in fu.columns and "status" in fu.columns:
                open_fu = fu[fu["status"].isin(["Pending", "Defaulted"])]
                if not open_fu.empty:
                    st.markdown("**Close a follow-up**")
                    fid = st.selectbox("Follow-up", open_fu["followup_id"].tolist(), key=f"cfu{pid}",
                                       format_func=lambda v: f"Follow-up {v} ({open_fu.loc[open_fu['followup_id'] == v, 'status'].iloc[0]})")
                    if st.button("Mark as done", key=f"cfb{pid}", type="primary"):
                        run(lambda: call("ncd_followup_pkg.complete_followup", int(fid), None), "Follow-up closed as Done.")
    if can("DIAGNOSE"):
        dx = run_df(lambda: frame("ncd_clinical_pkg.get_diagnoses", pid))
        with tabs[3]:
            show(dx, "No diagnosis yet.")
            with st.expander("Add a diagnosis"):
                with st.form(f"dxn{pid}", clear_on_submit=True):
                    cond = st.text_input("Condition (for example Type 2 diabetes, Hypertension)")
                    stt = st.selectbox("Status", ["Suspected", "Confirmed"])
                    go = st.form_submit_button("Add diagnosis", type="primary")
                if go:
                    run(lambda: number("ncd_clinical_pkg.create_diagnosis", pid, cond, stt), "Diagnosis created.")
            if not dx.empty:
                with st.expander("Confirm or change a diagnosis"):
                    with st.form(f"dxc{pid}", clear_on_submit=True):
                        did = st.selectbox("Diagnosis", dx["diagnosis_id"].tolist(),
                                           format_func=lambda v: f"{v} - {dx.loc[dx['diagnosis_id'] == v, 'condition'].iloc[0]} ({dx.loc[dx['diagnosis_id'] == v, 'status'].iloc[0]})")
                        new_status = st.selectbox("New status", ["(keep)", "Suspected", "Confirmed", "Ruled out"])
                        new_cond = st.text_input("New condition (leave empty to keep)")
                        reason = st.text_input("Reason for the change (required)")
                        go = st.form_submit_button("Save change", type="primary")
                    if go:
                        run(lambda: call("ncd_clinical_pkg.change_diagnosis", int(did), new_cond or None,
                                         None if new_status == "(keep)" else new_status, reason or None), "Diagnosis updated. The change is in the history.")
        with tabs[4]:
            plans = run_df(lambda: frame("ncd_clinical_pkg.get_care_plans", pid))
            show(plans, "No care plan yet.")
            if dx.empty:
                st.info("Add a diagnosis first. A care plan belongs to a diagnosis.")
            else:
                with st.expander("Create a care plan"):
                    with st.form(f"cp{pid}", clear_on_submit=True):
                        did = st.selectbox("Diagnosis", dx["diagnosis_id"].tolist(),
                                           format_func=lambda v: f"{v} - {dx.loc[dx['diagnosis_id'] == v, 'condition'].iloc[0]}")
                        details = st.text_area("Care plan (treatment, medication, diet, exercise, review dates)")
                        d1, d2 = st.columns(2)
                        start = d1.date_input("Start date", value=db_today())
                        end = d2.date_input("End date (optional)", value=None)
                        go = st.form_submit_button("Create care plan", type="primary")
                    if go:
                        run(lambda: number("ncd_clinical_pkg.create_care_plan", int(did), details, start, end), "Care plan created.")
            if not plans.empty:
                with st.expander("Change the status of a care plan"):
                    with st.form(f"cps{pid}", clear_on_submit=True):
                        plan = st.selectbox("Care plan", plans["plan_id"].tolist(), format_func=lambda v: f"Plan {v}")
                        status = st.selectbox("Status", ["Active", "Completed", "Cancelled"])
                        go = st.form_submit_button("Save status")
                    if go:
                        run(lambda: call("ncd_clinical_pkg.set_care_plan_status", int(plan), status), "Care plan updated.")
        with tabs[5]:
            refs = run_df(lambda: frame("ncd_clinical_pkg.get_referrals", pid))
            show(refs, "No referral yet.")
            hist = run_df(lambda: frame("ncd_risk_pkg.get_prediction_history", pid))
            basis = {}
            if not hist.empty and str(hist.iloc[0]["risk_level"]) == "High":
                basis["Latest High risk assessment"] = (int(hist.iloc[0]["assessment_id"]), None)
            if not dx.empty:
                for r in dx.itertuples():
                    if r.status == "Confirmed":
                        basis[f"Confirmed diagnosis: {r.condition}"] = (None, int(r.diagnosis_id))
            with st.expander("Create a referral"):
                if not basis:
                    st.info("A referral needs a High risk assessment or a Confirmed diagnosis. This patient has neither yet.")
                else:
                    with st.form(f"rf{pid}", clear_on_submit=True):
                        pick = st.selectbox("Reason for the referral", list(basis))
                        dest = st.text_input("Destination (hospital or clinic)")
                        why = st.text_input("Details")
                        go = st.form_submit_button("Create referral", type="primary")
                    if go:
                        aid, did = basis[pick]
                        run(lambda: number("ncd_clinical_pkg.create_referral", pid, aid, did, dest or None, why or None), "Referral created.")
            if not refs.empty and "status" in refs.columns:
                pending = refs[refs["status"] == "Pending"]
                if not pending.empty:
                    st.markdown("**Approve a pending referral**")
                    rid = st.selectbox("Referral", pending["referral_id"].tolist(), key=f"ar{pid}", format_func=lambda v: f"Referral {v}")
                    if st.button("Approve referral", key=f"arb{pid}", type="primary"):
                        run(lambda: call("ncd_clinical_pkg.approve_referral", int(rid)), "Referral approved.")
                active = refs[refs["status"].isin(["Pending", "Approved"])] if "status" in refs.columns else refs.iloc[0:0]
                if not active.empty:
                    with st.expander("Close a referral"):
                        rid2 = st.selectbox("Referral", active["referral_id"].tolist(), key=f"cr{pid}", format_func=lambda v: f"Referral {v}")
                        end_status = st.selectbox("Close as", ["Completed", "Cancelled"], key=f"crs{pid}")
                        if st.button("Close referral", key=f"crb{pid}"):
                            run(lambda: call("ncd_clinical_pkg.set_referral_status", int(rid2), end_status), "Referral closed.")


def referral_requests_section():
    st.subheader("Referral requests from nurses")
    req = run_df(lambda: frame("ncd_referral_request_pkg.get_requests"))
    if req.empty:
        st.success("No referral request is waiting.")
        return
    st.warning(f"{len(req)} referral request(s) waiting for your decision.", icon="📨")
    show(req.drop(columns=["alert_id", "patient_id", "assessment_id"]))
    pick = st.selectbox("Request", req["alert_id"].tolist(), key="rq_pick",
                        format_func=lambda a: req.loc[req["alert_id"] == a, "patient_name"].iloc[0])
    row = req[req["alert_id"] == pick].iloc[0]
    with st.form("rq_form", clear_on_submit=True):
        dest = st.text_input("Destination (hospital or clinic)")
        why = st.text_input("Details", value="High risk assessment")
        c1, c2 = st.columns(2)
        make = c1.form_submit_button("Create referral", type="primary")
        drop = c2.form_submit_button("Dismiss request")
    if make:
        if run(lambda: number("ncd_clinical_pkg.create_referral", int(row["patient_id"]), int(row["assessment_id"]), None, dest or None, why or None), "Referral created."):
            st.rerun()
    if drop:
        if run(lambda: (call("ncd_alert_pkg.resolve_alert", int(pick)), True)[1], "Request dismissed."):
            st.rerun()


def page_referral_requests():
    st.title("Referral requests")
    st.caption("When the latest risk assessment of a patient is High, ask the doctor to decide on a referral. The doctor creates the referral.")
    st.subheader("High risk patients without a request")
    hi = run_df(lambda: frame("ncd_referral_request_pkg.get_high_risk_patients"))
    if hi.empty:
        st.success("No High risk patient is waiting for a request.")
    else:
        show(hi.drop(columns=["patient_id"]))
        labels = {f"{r.patient_name} (patient {r.patient_id})": int(r.patient_id) for r in hi.itertuples()}
        pick = st.selectbox("Patient", list(labels), key="rr_pick")
        note = st.text_input("Note for the doctor (optional)", key="rr_note")
        if st.button("Send request to the doctor", type="primary", key="rr_send"):
            if run(lambda: number("ncd_referral_request_pkg.request_referral", labels[pick], note or None), "Request sent to the doctor."):
                st.rerun()
    st.subheader("Requests waiting for the doctor")
    req = run_df(lambda: frame("ncd_referral_request_pkg.get_requests"))
    show(req.drop(columns=["alert_id", "patient_id", "assessment_id"]) if not req.empty else req, "No request is waiting.")


def page_clinical():
    st.title("Clinical work")
    st.caption("Everything the doctor decides: diagnoses, care plans, referrals and follow-ups of the patients of your health centre.")
    referral_requests_section()
    st.subheader("Diagnoses of your health centre")
    show(run_df(lambda: frame("ncd_report_pkg.get_centre_clinical")), "No diagnosis yet.")
    st.subheader("Follow-ups overdue or due soon")
    days = st.slider("Days ahead", 0, 60, 14, key="clin_days")
    due = run_df(lambda: frame("ncd_followup_pkg.get_due_followups", days))
    show(due, "No follow-ups due.")
    if can("CLOSE_FOLLOWUP") and not due.empty and "followup_id" in due.columns:
        fid = st.selectbox("Close a follow-up as Done", due["followup_id"].tolist(), key="clin_fu")
        if st.button("Mark as done", key="clin_fub", type="primary"):
            run(lambda: call("ncd_followup_pkg.complete_followup", int(fid), None), "Follow-up closed as Done.")
    st.info("To create a care plan, approve a referral or change a diagnosis, open the patient on the Patients page.", icon="ℹ️")


def page_scoring():
    st.title("Risk scoring")
    st.write("Scores every screening of your health centre that has no assessment yet, using the trained model.")
    show(run_df(lambda: frame("ncd_risk_pkg.get_unscored_screenings")), "Everything is scored.")
    if st.button("Score now"):
        if not os.path.exists(MODEL_PATH):
            st.error(f"Model file not found: {MODEL_PATH}. Run train_risk_model.py first.")
            return
        bundle = load_model(MODEL_PATH)
        lines = []
        n = run(lambda: score_pending(conn(), bundle["pipeline"], bundle["features"], bundle["method"], log=lines.append))
        if n is not None:
            st.success(f"{n} screening(s) scored.")
            st.code("\n".join(lines))


def page_followups():
    st.title("Follow-ups")
    days = st.slider("Days ahead", 0, 60, 7)
    df = run(lambda: frame("ncd_followup_pkg.get_due_followups", days))
    show(df if df is not None else pd.DataFrame(), "No follow-ups due.")
    if can("CLOSE_FOLLOWUP") and df is not None and not df.empty and "followup_id" in df.columns:
        fid = st.selectbox("Close a follow-up as Done", df["followup_id"].tolist())
        if st.button("Mark done"):
            run(lambda: call("ncd_followup_pkg.complete_followup", int(fid), None), "Follow-up completed.")


def page_alerts():
    st.title("Alerts and notifications")
    c1, c2 = st.columns(2)
    with c1:
        st.subheader("Open alerts")
        if can("VIEW_CENTRE_PATIENTS"):
            df = run(lambda: frame("ncd_alert_pkg.get_open_alerts"))
            show(df if df is not None else pd.DataFrame(), "No open alerts.")
            if df is not None and not df.empty and "alert_id" in df.columns:
                aid = st.selectbox("Resolve alert", df["alert_id"].tolist())
                if st.button("Resolve"):
                    run(lambda: call("ncd_alert_pkg.resolve_alert", int(aid)), "Alert resolved.")
    with c2:
        st.subheader("My notifications")
        show(frame("ncd_alert_pkg.get_my_notifications", "N"), "No notifications.")
        if st.button("Mark all as read"):
            call("ncd_alert_pkg.mark_all_read")
            st.rerun()


def page_reports():
    st.title("District reports")
    reports = {
        "Risk by district": "ncd_report_pkg.get_district_risk",
        "Conditions by district (hypertension, obesity...)": "ncd_condition_pkg.get_district_conditions",
        "Follow-ups by district": "ncd_report_pkg.get_district_followups",
        "Alerts by district": "ncd_report_pkg.get_district_alerts",
        "Screenings per month": "ncd_report_pkg.get_monthly_screenings",
        "Risk by age group": "ncd_report_pkg.get_age_group_risk",
        "Survey prevalence": "ncd_report_pkg.get_survey_prevalence",
        "Survey cleaning summary": "ncd_report_pkg.get_survey_cleaning",
    }
    name = st.selectbox("Report", list(reports))
    df = run(lambda: frame(reports[name]))
    if df is not None:
        show(df)
        num = df.select_dtypes("number")
        if not num.empty and len(df) > 1:
            first_text = [c for c in df.columns if c not in num.columns]
            if first_text:
                st.bar_chart(df.set_index(first_text[0])[num.columns[:3]])


def trend_section():
    st.subheader("Rise of risk and disease over time")
    st.caption("Built from the screenings of your registered patients (own centre for nurse and doctor, all centres for the district manager).")
    period = st.radio("Group screenings by", ["Day", "Week", "Month"], horizontal=True, key="trend_period")
    df = run_df(lambda: frame("ncd_trend_pkg.get_trend", period.upper()))
    if df.empty:
        st.info("No screenings yet.")
        return
    for c in df.columns[1:]:
        df[c] = pd.to_numeric(df[c], errors="coerce").fillna(0)
    df["period_start"] = pd.to_datetime(df["period_start"])
    df = df.set_index("period_start")
    last = df.iloc[-1]
    m1, m2, m3, m4 = st.columns(4)
    m1.metric("Screenings (all periods)", int(df["screenings"].sum()))
    m2.metric("High risk (all periods)", int(df["high_risk"].sum()))
    m3.metric(f"High risk, latest {period.lower()}", int(last["high_risk"]), delta=int(last["change_high_risk"]) if len(df) > 1 else None, delta_color="inverse")
    m4.metric("High risk share, latest", f"{last['high_risk_pct']:.1f}%")
    st.write("Screenings by risk level")
    r = df[["low_risk", "medium_risk", "high_risk"]]
    r.columns = ["Low", "Medium", "High"]
    st.bar_chart(r, color=["#16A34A", "#F59E0B", "#DC2626"])
    st.write("Rise of High risk: per period and running total")
    h = df[["high_risk", "cumulative_high_risk"]]
    h.columns = ["High risk in the period", "High risk, running total"]
    st.line_chart(h, color=["#F59E0B", "#DC2626"])
    st.write("Rise of disease signs in screenings")
    cum = st.toggle("Show running total", value=False, key="trend_cum")
    d = df[["hypertension", "obese", "high_cholesterol", "smokers"]]
    d.columns = ["Hypertension", "Obesity", "High cholesterol", "Smokers"]
    if cum:
        d = d.cumsum()
    st.line_chart(d, color=["#1E3A8A", "#2563EB", "#60A5FA", "#93C5FD"])
    if period == "Day":
        st.write("Forecast for the next 7 days")
        what = st.selectbox("Forecast of", ["High risk cases", "Screenings", "Hypertension cases", "Obesity cases"], key="fc_what")
        col = {"High risk cases": "high_risk", "Screenings": "screenings", "Hypertension cases": "hypertension", "Obesity cases": "obese"}[what]
        res = forecast_daily(df[col])
        if res is None:
            st.info("At least 14 days of screenings are needed for a forecast.")
        else:
            table, best, fc = res
            hist = df[col].astype(float)
            hist.index = pd.to_datetime(hist.index)
            hist = hist.reindex(pd.date_range(hist.index.min(), hist.index.max(), freq="D"), fill_value=0.0)
            chart = pd.DataFrame({"Actual": hist, "Forecast": fc})
            chart.loc[hist.index[-1], "Forecast"] = hist.iloc[-1]
            st.line_chart(chart.tail(28 + 7), color=["#2563EB", "#F59E0B"])
            c1, c2 = st.columns([2, 3])
            c1.metric(f"Expected {what.lower()}, next 7 days", f"{fc.sum():.0f}")
            c2.dataframe(table, hide_index=True, use_container_width=True)
            st.caption(f"Two methods were tested on the last 7 days of the history (mae = average error per day, lower is better). "
                       f"{best} is used. It is an estimate from your own screening history, not a certainty.")
    with st.expander("Table"):
        show(df.reset_index())


def page_analytics():
    st.title("Analytics")
    if can("VIEW_AGGREGATES") or can("VIEW_CENTRE_PATIENTS"):
        trend_section()
    st.subheader("Risk model performance")
    import json
    art = os.path.dirname(MODEL_PATH) or "artifacts"
    summ = os.path.join(art, "model_summary.json")
    if os.path.exists(summ):
        m = json.load(open(summ))
        c1, c2, c3, c4 = st.columns(4)
        c1.metric("AUC", f"{m['auc']:.3f}")
        c2.metric("Average precision", f"{m['average_precision']:.3f}")
        c3.metric("Medium threshold", m["medium_threshold"])
        c4.metric("High threshold", m["high_threshold"])
        st.caption(f"Method {m['method']}, trained on {m['rows']:,} cleaned survey rows.")
        i1, i2, i3 = st.columns(3)
        for col, f in zip((i1, i2, i3), ("roc_curve.png", "calibration.png", "score_distribution.png")):
            p = os.path.join(art, f)
            if os.path.exists(p):
                col.image(p)
        g, k = os.path.join(art, "risk_groups.csv"), os.path.join(art, "coefficients.csv")
        t1, t2 = st.columns(2)
        if os.path.exists(g):
            t1.write("Diabetes rate by risk group (test data)")
            t1.dataframe(pd.read_csv(g), hide_index=True, use_container_width=True)
        if os.path.exists(k):
            t2.write("Model coefficients (effect on risk)")
            t2.dataframe(pd.read_csv(k), hide_index=True, use_container_width=True)
    else:
        st.info("Run train_risk_model.py first to create the model results.")
    cmp_path = os.path.join(art, "method_comparison.csv")
    st.subheader("Which prediction method is used, and why")
    if os.path.exists(cmp_path):
        cmp_df = pd.read_csv(cmp_path).fillna("")
        st.caption("Three methods on the same test people. AUC: how well the score separates people with and without diabetes (higher is better).")
        cl, cr = st.columns([3, 2])
        cl.dataframe(cmp_df, hide_index=True, use_container_width=True)
        png = os.path.join(art, "method_comparison.png")
        if os.path.exists(png):
            cr.image(png)
        best = cmp_df.loc[cmp_df["selected"] == "yes", "method"]
        if len(best):
            st.success(f"{best.iloc[0]} is used: highest AUC on the same test data. The score is stored for every screening and decides Low, Medium or High.")
    else:
        st.info("Run compare_methods.py to compare the prediction methods.")
    if can("VIEW_AGGREGATES") or can("VIEW_CENTRE_PATIENTS"):
        st.subheader("Diseases in the survey")
        st.caption("Six diseases and risk factors in the cleaned BRFSS 2015 survey (about 229,000 adults). Survey data, not your patients.")
        prev = run_df(lambda: cached_report(conn(), "ncd_disease_analytics_pkg.get_prevalence", st.session_state.user))
        if not prev.empty:
            cols = st.columns(len(prev))
            for col, r in zip(cols, prev.itertuples()):
                col.metric(r.disease, f"{float(r.prevalence_pct):.1f}%")
            st.bar_chart(prev.set_index("disease")["prevalence_pct"], horizontal=True, color="#2563EB")
        by_age = run_df(lambda: cached_report(conn(), "ncd_disease_analytics_pkg.get_prevalence_by_age", st.session_state.user))
        if not by_age.empty:
            st.write("How each disease grows with age (% of people in the age group)")
            chart = by_age.set_index("age_group")[["diabetes_pct", "hypertension_pct", "high_cholesterol_pct",
                                                   "heart_disease_pct", "stroke_pct", "obesity_pct"]]
            chart.columns = ["Diabetes", "Hypertension", "High cholesterol", "Heart disease", "Stroke", "Obesity"]
            st.line_chart(chart)
        como = run_df(lambda: cached_report(conn(), "ncd_disease_analytics_pkg.get_comorbidity", st.session_state.user))
        if not como.empty:
            st.write("Other conditions in people with and without diabetes")
            show(como.rename(columns={"condition_name": "condition"}).drop(columns=["sort_order"]))
            st.bar_chart(como.set_index("condition_name")[["pct_with_diabetes", "pct_without_diabetes"]], color=["#2563EB", "#93C5FD"])
            st.caption("The ratio shows how many times more common the condition is among people with diabetes.")

    if can("VIEW_AGGREGATES"):
        st.subheader("Health conditions by district")
        cond = run_df(lambda: cached_report(conn(), "ncd_condition_pkg.get_district_conditions", st.session_state.user))
        if not cond.empty:
            show(cond)
            st.bar_chart(cond.set_index("district_name")[["hypertension", "obese", "high_cholesterol", "smokers", "high_diabetes_risk"]])
        st.subheader("Population analytics (survey and registered patients)")
        for title, fn in (("Diabetes prevalence in the survey", "get_survey_prevalence"),
                          ("Risk by age group", "get_age_group_risk"),
                          ("Screenings per month", "get_monthly_screenings")):
            df = run_df(lambda: cached_report(conn(), f"ncd_report_pkg.{fn}", st.session_state.user))
            st.write(title)
            show(df)
        st.caption("Reports are refreshed every 30 minutes to keep this page fast.")


def page_chat():
    st.title("Assistant")
    st.caption("Ask a question or tap a suggestion. It uses your own login, so you only see what your role allows.")
    if "chat" not in st.session_state:
        st.session_state.chat = [("assistant", "Hello. How can I help?", None)]

    if can("VIEW_CENTRE_PATIENTS"):
        ideas = ["open alerts", "follow-ups due", "hypertension", "unscored screenings", "what do Low, Medium and High mean?"]
    elif can("VIEW_AGGREGATES"):
        ideas = ["district risk", "district conditions", "age group risk", "monthly screenings", "model accuracy"]
    else:
        ideas = ["my notifications", "model accuracy", "what do Low, Medium and High mean?"]
    cols = st.columns(len(ideas))
    clicked = None
    for col, idea in zip(cols, ideas):
        if col.button(idea, use_container_width=True, key=f"idea_{idea}"):
            clicked = idea

    for role, msg, df in st.session_state.chat:
        with st.chat_message(role):
            st.markdown(msg)
            if df is not None and not df.empty:
                st.dataframe(pretty(df), use_container_width=True, hide_index=True)

    q = st.chat_input("Ask a question") or clicked
    if q:
        st.session_state.chat.append(("user", q, None))
        try:
            cur = conn().cursor()
            cur.execute("select config_key, config_value from system_config where config_key in ('risk_medium_threshold','risk_high_threshold')")
            th = dict(cur.fetchall())
            thr = (th.get("risk_medium_threshold"), th.get("risk_high_threshold"))
            msg, df = respond(q, frame, number, thr, ai_frame if ai_conn() is not None else None, can)
        except oracledb.DatabaseError as e:
            conn().rollback()
            err = str(e.args[0].message).split("\nORA-06512")[0]
            msg, df = f"The database refused that: {err}", None
        st.session_state.chat.append(("assistant", msg, df))
        st.rerun()


def page_conditions():
    st.title("Conditions")
    st.caption("Diabetes risk, hypertension, obesity, cholesterol and smoking, from the latest screening of each patient.")
    full = run_df(lambda: frame("ncd_condition_pkg.get_centre_conditions"))
    if full.empty:
        st.info("No screenings yet.", icon="ℹ️")
        return

    with st.container(border=True):
        st.markdown("**Filter the patients**")
        f1, f2, f3, f4 = st.columns(4)
        has = f1.multiselect("Has all of", ["Hypertension", "Obese", "High cholesterol", "Smoker", "High diabetes risk"],
                             placeholder="Any condition")
        bp_sel = f2.multiselect("Blood pressure", ["Normal", "Elevated", "Stage 1", "Stage 2", "Crisis"], placeholder="Any")
        bmi_sel = f3.multiselect("BMI category", ["Underweight", "Normal", "Overweight", "Obese"], placeholder="Any")
        risk_sel = f4.multiselect("Diabetes risk", ["High", "Medium", "Low"], placeholder="Any")
        name = st.text_input("Patient name contains", placeholder="Type part of a name")

    df = full.copy()
    if "Hypertension" in has:
        df = df[df["hypertension"] == "Y"]
    if "Obese" in has:
        df = df[df["obese"] == "Y"]
    if "High cholesterol" in has:
        df = df[df["high_chol"] == 1]
    if "Smoker" in has:
        df = df[df["smoker"] == 1]
    if "High diabetes risk" in has:
        df = df[df["diabetes_risk"] == "High"]
    if bp_sel:
        df = df[df["bp_category"].isin(bp_sel)]
    if bmi_sel:
        df = df[df["bmi_category"].isin(bmi_sel)]
    if risk_sel:
        df = df[df["diabetes_risk"].isin(risk_sel)]
    if name.strip():
        df = df[df["patient_name"].str.contains(name.strip(), case=False, na=False)]

    st.caption(f"Showing **{len(df)}** of {len(full)} patients")
    if df.empty:
        st.info("No patient matches these filters. Remove a filter to see more.", icon="ℹ️")
        return

    c1, c2, c3, c4, c5, c6 = st.columns(6)
    c1.metric("Patients", len(df))
    c2.metric("Hypertension", int((df["hypertension"] == "Y").sum()))
    c3.metric("Obese", int((df["obese"] == "Y").sum()))
    c4.metric("High cholesterol", int((df["high_chol"] == 1).sum()))
    c5.metric("Smokers", int((df["smoker"] == 1).sum()))
    c6.metric("High diabetes risk", int((df["diabetes_risk"] == "High").sum()))
    a, b = st.columns(2)
    with a:
        st.write("Blood pressure categories")
        order = ["Normal", "Elevated", "Stage 1", "Stage 2", "Crisis"]
        st.bar_chart(df["bp_category"].value_counts().reindex(order, fill_value=0), color="#2563EB")
    with b:
        st.write("BMI categories")
        order = ["Underweight", "Normal", "Overweight", "Obese"]
        st.bar_chart(df["bmi_category"].value_counts().reindex(order, fill_value=0), color="#2563EB")
    show(df.rename(columns={"bp_category": "blood pressure"}), "No patients in this group.")


def page_admin():
    st.title("Administration")
    st.subheader("System settings")
    cur = conn().cursor()
    cur.execute("select config_key, config_value from system_config order by config_key")
    show(pd.DataFrame(cur.fetchall(), columns=["key", "value"]))
    with st.form("cfg"):
        k = st.text_input("Setting key")
        v = st.text_input("New value")
        go = st.form_submit_button("Save setting")
    if go:
        run(lambda: call("ncd_reference_pkg.set_config", k, v), "Setting saved.")
    st.subheader("Users")
    cur.execute("""select u.user_id, u.full_name, u.email, nvl(listagg(r.role_name, ', ') within group (order by r.role_name), '-') as role,
                          nvl(h.centre_name, '-') as health_centre, case when u.is_active = 'Y' then 'Active' else 'Inactive' end as status
                     from app_users u
                     left join user_roles ur on ur.user_id = u.user_id
                     left join roles r on r.role_id = ur.role_id
                     left join health_centres h on h.centre_id = u.centre_id
                    group by u.user_id, u.full_name, u.email, h.centre_name, u.is_active
                    order by u.full_name""")
    users = pd.DataFrame(cur.fetchall(), columns=["user_id", "full_name", "email", "role", "health_centre", "status"])
    show(users.drop(columns=["user_id"]))
    if not users.empty:
        pick = st.selectbox("User", users["user_id"].tolist(), key="adm_user",
                            format_func=lambda i: f"{users.loc[users['user_id'] == i, 'full_name'].iloc[0]} ({users.loc[users['user_id'] == i, 'status'].iloc[0]})")
        is_active = users.loc[users["user_id"] == pick, "status"].iloc[0] == "Active"
        if is_active:
            if st.button("Deactivate this user", key="adm_off"):
                if run(lambda: (call("ncd_security_pkg.set_user_active", int(pick), "N"), True)[1], "User deactivated."):
                    st.rerun()
        else:
            if st.button("Activate this user", type="primary", key="adm_on"):
                if run(lambda: (call("ncd_security_pkg.set_user_active", int(pick), "Y"), True)[1], "User activated."):
                    st.rerun()
        st.caption("An inactive user cannot log in or act. You cannot deactivate your own account.")
    st.subheader("Create a user")
    centres = reference_list(conn(), "select centre_id, centre_name from health_centres order by centre_name")
    with st.form("usr"):
        full = st.text_input("Full name")
        mail = st.text_input("Email")
        pwd = st.text_input("Password (8+ chars, upper, lower, digit)", type="password")
        role = st.selectbox("Role", ["Nurse", "Doctor", "District Health Manager", "Admin"])
        centre = st.selectbox("Health centre", ["(none)"] + list(centres))
        go = st.form_submit_button("Create user")
    if go:
        run(lambda: number("ncd_security_pkg.create_user", full, mail, pwd, role, centres.get(centre)), "User created.")
    if can("READ_AUDIT"):
        st.subheader("Audit history")
        cur.execute("select * from (select * from v_audit_history order by 1 desc) where rownum <= 100")
        cols = [d[0].lower() for d in cur.description]
        show(pd.DataFrame(cur.fetchall(), columns=cols))


# ---------- layout ----------
if "user" not in st.session_state:
    # only the login page before login: no menu, no sidebar
    st.navigation([st.Page(login_page, title="Log in", url_path="login")], position="hidden").run()
    st.stop()

from functools import wraps


def guarded(fn):
    @wraps(fn)
    def wrapper():
        run(fn)
    return wrapper


def P(fn, title, icon, path):
    return st.Page(guarded(fn), title=title, icon=f":material/{icon}:", url_path=path)


nav_pages = [P(page_overview, "Overview", "dashboard", "overview")]
if can("VIEW_CENTRE_PATIENTS"):
    nav_pages += [
        P(page_patients, "Patients", "groups", "patients"),
        P(page_screening, "Screening", "clinical_notes", "screening"),
        P(page_conditions, "Conditions", "ecg_heart", "conditions"),
        P(page_scoring, "Risk scoring", "monitoring", "scoring"),
        P(page_followups, "Follow-ups", "event_upcoming", "followups"),
    ]
if can("SCHEDULE_FOLLOWUP") and not can("DIAGNOSE"):
    nav_pages.insert(3, P(page_referral_requests, "Referral requests", "send", "referrals"))
if can("DIAGNOSE"):
    nav_pages.insert(3, P(page_clinical, "Clinical work", "medical_services", "clinical"))
nav_pages += [
    P(page_alerts, "Alerts", "notifications_active", "alerts"),
    P(page_analytics, "Analytics", "insights", "analytics"),
    P(page_chat, "Assistant", "smart_toy", "assistant"),
]
if can("VIEW_AGGREGATES"):
    nav_pages.append(P(page_reports, "District reports", "map", "reports"))
if can("MANAGE_USERS"):
    nav_pages.append(P(page_admin, "Administration", "admin_panel_settings", "admin"))

if "role_label" not in st.session_state:
    st.session_state.role_label = ("Admin" if can("MANAGE_USERS") else "Doctor" if can("DIAGNOSE") else
                                   "Nurse" if can("REGISTER_PATIENT") else
                                   "District health manager" if can("VIEW_AGGREGATES") else "User")

current = st.navigation(nav_pages)
with st.sidebar:
    st.divider()
    st.markdown(f"**{st.session_state.role_label}**")
    st.caption(st.session_state.user)
    if st.button("Log out", icon=":material/logout:"):
        logout()

_t0 = time.perf_counter()
current.run()
st.sidebar.caption(f"Page ready in {time.perf_counter() - _t0:.2f} s")
