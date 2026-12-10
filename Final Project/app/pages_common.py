"""Shared UI pieces used across every role's pages.

Holds the look and feel (css, header, glossary), the small helpers that turn a pm2.5
value into a coloured status card or alert line, and the two pages everyone shares:
Insights (the charts) and Ask the data (the ai). The role-specific pages live in
pages_resident / pages_officer / pages_admin.
"""
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import streamlit as st
import db
import insights
import ai

LIMIT = 60  # the safe daily pm2.5 limit, used to colour cards and draw the limit line

GLOSSARY = {
    "PM2.5": "Tiny dust in the air, smaller than 2.5 micrometres. Breathing a lot of it is bad "
             "for health. Measured in micrograms per cubic metre (ug/m3).",
    "PM10": "Bigger dust particles, up to 10 micrometres across.",
    "AQI": "Air Quality Index. One number that sums up how clean the air is. Higher is worse.",
    "The limit (60)": "India's national safe daily limit for PM2.5. Above 60 the air is unhealthy.",
    "Station": "A fixed place that measures the air every day.",
    "Status": "ACTIVE means reporting, INACTIVE means turned off, OFFLINE means no reading for "
              "more than 7 days, UNKNOWN means the status was not given.",
    "Alert": "Opened automatically when a station's PM2.5 goes above the limit.",
    "Notification": "A simulated message to residents who follow a station when an alert happens.",
    "Forecast": "A prediction of PM2.5 for the next 7 days for each station.",
}


# injects the enterprise theme (hidden streamlit chrome, card and button styling).
def inject_css():
    st.markdown(
        """
        <style>
        #MainMenu{visibility:hidden}
        header[data-testid="stHeader"]{display:none}
        [data-testid="stToolbar"]{display:none}
        [data-testid="stDecoration"]{display:none}
        footer{visibility:hidden}
        .block-container{padding-top:1.4rem;max-width:1180px}
        h1,h2,h3{color:#0f172a;font-weight:700;letter-spacing:-.01em}
        .stButton>button{border-radius:10px;font-weight:600;border:1px solid #cbd5e1}
        .stButton>button:hover{border-color:#0f766e;color:#0f766e}
        [data-testid="stDataFrame"]{border-radius:12px;overflow:hidden;border:1px solid #e2e8f0}
        [data-testid="stMetric"]{background:#fff;border:1px solid #e2e8f0;border-radius:12px;padding:12px 14px}
        .appbar{display:flex;align-items:center;justify-content:space-between;
                background:linear-gradient(90deg,#0f766e,#0e7490);color:#fff;
                padding:14px 22px;border-radius:14px;margin-bottom:20px;
                box-shadow:0 2px 10px rgba(15,118,110,.18)}
        .appbar .brand{font-size:18px;font-weight:800;letter-spacing:.2px}
        .appbar .who{font-size:13px;opacity:.92}
        </style>
        """,
        unsafe_allow_html=True,
    )


# the gradient banner at the top showing the app name, the portal, and who is signed in.
def app_header(role, name):
    portals = {"RESIDENT": "Resident portal", "OFFICER": "Officer console",
               "ADMIN": "Admin console"}
    portal = portals.get(str(role).upper(), "")
    st.markdown(
        '<div style="display:flex;align-items:center;justify-content:space-between;'
        'background:linear-gradient(90deg,#0f766e,#0e7490);color:#ffffff;'
        'padding:14px 22px;border-radius:14px;margin:0 0 20px 0;'
        'box-shadow:0 2px 10px rgba(15,118,110,.18)">'
        '<div><span style="font-size:19px;font-weight:800;letter-spacing:.2px">India Air Quality</span>'
        '<span style="font-size:13px;opacity:.9;margin-left:12px">{portal}</span></div>'
        '<div style="display:flex;align-items:center;gap:10px">'
        '<span style="font-size:13px;opacity:.92">{name}</span>'
        '<span style="background:rgba(255,255,255,.22);padding:3px 12px;border-radius:999px;'
        'font-size:12px;font-weight:700;letter-spacing:.05em">{role}</span>'
        "</div></div>".format(portal=portal, name=name, role=str(role).upper()),
        unsafe_allow_html=True,
    )


def glossary_sidebar():
    with st.sidebar.expander("Key terms (legend)"):
        for term, meaning in GLOSSARY.items():
            st.markdown("**" + term + "**: " + meaning)


# runs a package procedure for a button click and shows a success or the clean error.
def run_action(proc_name, params, success_msg):
    try:
        db.call_procedure(proc_name, params)
        st.success(success_msg)
        return True
    except Exception as exc:
        st.error(db.clean_error(exc))
        return False


def _has_value(x):
    try:
        return x is not None and float(x) == float(x)  # NaN != NaN
    except (TypeError, ValueError):
        return False


def pm25_status(pm25):
    """Return (label, color, advice) for a PM2.5 value against the limit."""
    if not _has_value(pm25):
        return ("No recent reading", "#94a3b8", "This station has not reported recently.")
    v = float(pm25)
    if v <= LIMIT:
        return ("Good", "#0f766e", "Air is within the safe daily limit of 60.")
    if v <= 2 * LIMIT:
        return ("Unhealthy", "#d97706",
                "Above the safe limit of 60. Sensitive people should take care.")
    return ("Very unhealthy", "#dc2626", "Well above the limit. Limit time outdoors today.")


def status_card(name, place, pm25):
    """Render a clean air-quality card for one station."""
    label, color, advice = pm25_status(pm25)
    val = "—" if not _has_value(pm25) else str(round(float(pm25)))
    html = (
        '<div style="border-radius:14px;padding:16px 18px;margin:6px 0;background:#ffffff;'
        'border:1px solid #e2e8f0;border-left:5px solid {c};box-shadow:0 1px 3px rgba(15,23,42,.06)">'
        '<div style="font-size:15px;font-weight:700;color:#0f172a">'
        '<span style="display:inline-block;width:9px;height:9px;border-radius:50%;'
        'background:{c};margin-right:8px;vertical-align:middle"></span>{name}</div>'
        '<div style="color:#64748b;font-size:12px;margin:2px 0 8px 17px">{place}</div>'
        '<div style="font-size:30px;font-weight:800;color:{c};line-height:1">{val}'
        '<span style="font-size:13px;font-weight:600;color:#64748b"> ug/m3 PM2.5</span></div>'
        '<div style="display:inline-block;margin-top:9px;background:{c};color:#fff;font-size:12px;'
        'font-weight:700;padding:2px 10px;border-radius:999px">{label}</div>'
        '<div style="color:#475569;font-size:12px;margin-top:8px">{advice}</div>'
        "</div>"
    ).format(c=color, name=name, place=place, val=val, label=label, advice=advice)
    st.markdown(html, unsafe_allow_html=True)


def alert_line(title, body, pm25=None):
    """Coloured alert row: teal/amber/red by how far PM2.5 is over the limit."""
    if _has_value(pm25):
        label, color, _ = pm25_status(pm25)
    else:
        label, color = "Alert", "#d97706"
    html = (
        '<div style="border-left:5px solid {c};background:{c}14;border:1px solid {c}55;'
        'border-radius:10px;padding:10px 14px;margin:7px 0">'
        '<div style="font-weight:700;color:#0f172a">{title}'
        '<span style="float:right;background:{c};color:#fff;font-size:11px;font-weight:700;'
        'padding:1px 10px;border-radius:999px">{label}</span></div>'
        '<div style="font-size:13px;color:#334155;margin-top:3px">{body}</div></div>'
    ).format(c=color, title=title, body=body, label=label)
    st.markdown(html, unsafe_allow_html=True)


def aqi_donut(readings, title="Air quality mix"):
    """Donut of AQI category counts from a readings DataFrame (needs AQI_BUCKET)."""
    order = ["Good", "Satisfactory", "Moderate", "Poor", "Very Poor", "Severe"]
    colors = {"Good": "#0f766e", "Satisfactory": "#4ade80", "Moderate": "#facc15",
              "Poor": "#fb923c", "Very Poor": "#ef4444", "Severe": "#7f1d1d"}
    if readings is None or "AQI_BUCKET" not in readings or readings["AQI_BUCKET"].dropna().empty:
        st.caption("No air-quality categories to show for this station yet.")
        return
    counts = readings["AQI_BUCKET"].dropna().value_counts()
    cats = [c for c in order if c in counts.index]
    vals = [int(counts[c]) for c in cats]
    fig, ax = plt.subplots(figsize=(3.6, 3.6))
    ax.pie(vals, labels=cats, colors=[colors[c] for c in cats], autopct="%1.0f%%",
           pctdistance=0.78, startangle=90, wedgeprops=dict(width=0.42, edgecolor="white"),
           textprops={"fontsize": 8})
    ax.set_title(title, fontsize=11)
    ax.axis("equal")
    st.pyplot(fig)
    plt.close(fig)


# the shared Insights page: a dropdown of the six questions, each drawing its chart.
def insights_page():
    st.header(":material/insights: Insights")
    st.caption("Pick a question. Each chart is interactive: hover to see exact values.")
    charts = {
        "Most polluted cities and stations": insights.q1,
        "PM2.5 through the year": insights.q2,
        "Days above the limit by city": insights.q3,
        "Yearly trend for the top cities": insights.q4,
        "Stations with the most missing PM2.5": insights.q5,
        "7 day forecast": insights.q6,
    }
    choice = st.selectbox("Choose a question", list(charts.keys()))
    charts[choice]()


# the shared Ask the data page: send the question to ai.ask and show the answer, with
# the generated sql and rows tucked into an expander.
def ask_page():
    st.header(":material/smart_toy: Ask the data")
    st.caption("Type a question in plain English. A local AI writes a safe read-only query, runs "
               "it on the data, and explains the answer. It can never change data. The first "
               "question is slow while the model loads.")
    question = st.text_input("Ask a question about the air quality data")
    if st.button("Ask") and question:
        with st.spinner("The model is thinking..."):
            steps = ai.ask(question)
        st.subheader("Answer")
        st.write(steps["answer"])
        data = steps["data"]
        with st.expander("See the SQL it ran and the rows it used"):
            st.code(steps["generated_sql"], language="sql")
            if data is not None and len(data) > 0:
                st.dataframe(data)
            else:
                st.caption("No rows were returned, so the answer above does not invent any figures.")
