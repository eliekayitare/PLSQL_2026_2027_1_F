"""
web_app.py - demo step 12: a small website for FootRef
UCL Referee & Discipline Analytics - INSY 8311 - Sharangabo Marvin Joseph (29729)

One simple page:  1. choose who you are   2. click what you want   3. read the answer.

The website has NO rules of its own. Every button calls the same PL/SQL
procedure as in SQL Developer (pkg_app / pkg_predict), so the role checks
(-20101 no account, -20102 inactive, -20103 wrong role), the triggers and
the audit log work exactly the same here.

Background: the clip  static/background.mp4  plays in a loop behind the page
(served as a normal file thanks to .streamlit/config.toml).
Music: the switch at the top plays  static/song.mp3  or  static/song.m4a  on a loop.
Browsers only allow sound after a click, so the music starts with the switch.
No clip? An animated football pitch is drawn instead (CSS, no file needed).

Run:   streamlit run web_app.py --server.port 8502
"""

import os

import oracledb
import streamlit as st

# ---- settings -----------------------------------------------------------
DB_USER = "FOOTREF"
DB_PASSWORD = "Footref#2026"     # <- put your FOOTREF password here
DB_DSN = "localhost:1521/XEPDB1"
VIDEO = os.path.join("static", "background.mp4")
# the first song file found is used: song.mp3 or song.m4a
SONGS = {"song.mp3": "audio/mpeg", "song.m4a": "audio/mp4"}
SONG = next((f for f in SONGS if os.path.exists(os.path.join("static", f))), None)

# ---- the actions, one group per role ------------------------------------
# action: (emoji + label, procedure, inputs)   input: (label, default)
# a number default makes a number box, a text default makes a text box
GROUPS = [
    {"role": "EVERYONE", "title": "For everyone", "color": "#2f80ed", "actions": [
        ("📅 Upcoming matches",    "pkg_app.upcoming_matches",   []),
        ("🏁 Results of a season", "pkg_app.results",            [("Season (start year)", 2026)]),
        ("🟨 Strictest referees",  "pkg_app.top_referees",       []),
        ("🟥 Most carded players", "pkg_app.top_carded_players", []),
    ]},
    {"role": "LEAGUE_ADMIN", "title": "League admin", "color": "#f2a600", "actions": [
        ("📝 Record a result",     "pkg_app.record_result", [("Match id", 0), ("Home goals", 0), ("Away goals", 0)]),
        ("📦 Load report",         "pkg_app.load_report",   []),
        ("🕵️ History (audit log)", "pkg_app.show_history",  []),
    ]},
    {"role": "REF_MANAGER", "title": "Referee manager", "color": "#9b51e0", "actions": [
        ("💡 Suggest referees",    "pkg_app.suggest_referees",    [("Match id", 0)]),
        ("🧑‍⚖️ Appoint a referee",  "pkg_app.appoint",             [("Referee name", ""), ("Match id", 0)]),
        ("📋 Referee report",      "pkg_app.referee_report",      [("Referee name", "Felix Zwayer")]),
        ("⚖️ Bias review",          "pkg_app.bias_review",         []),
        ("🔮 Save predictions",    "pkg_predict.save_predictions", []),
        ("🎯 Predicted vs actual", "pkg_predict.compare",         []),
    ]},
    {"role": "CLUB_ANALYST", "title": "Club analyst", "color": "#27ae60", "actions": [
        ("📊 My club summary",     "pkg_app.my_club_summary",     []),
        ("🚫 My suspension watch", "pkg_app.my_suspension_watch", []),
        ("🔔 My alerts",           "pkg_app.my_alerts",           []),
    ]},
]
ROLE_NAMES = {"LEAGUE_ADMIN": "League admin", "REF_MANAGER": "Referee manager",
              "CLUB_ANALYST": "Club analyst", "VIEWER": "Viewer (fan, journalist)"}

# friendly words for the access errors
ACCESS = {"ORA-20101": "This person has no account in the system.",
          "ORA-20102": "This account is inactive, so it can do nothing.",
          "ORA-20103": "This role is not allowed to do that."}


# ---- database -----------------------------------------------------------
def connect():
    return oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN)


def app_users():
    """The accounts of the system: username, name, role, active?"""
    with connect() as con, con.cursor() as cur:
        cur.execute("SELECT username, full_name, role_code, is_active FROM app_users ORDER BY user_id")
        return cur.fetchall()


def run(username, procedure, args):
    """Act as the chosen user, call the procedure, return (printed lines, error).
    A fresh connection each time, so one user never leaks into the next."""
    with connect() as con, con.cursor() as cur:
        cur.callproc("dbms_output.enable", [None])
        cur.callproc("pkg_security.act_as", [username])
        try:
            cur.callproc(procedure, args)
            error = None
        except oracledb.DatabaseError as e:
            error = str(e.args[0].message).split("\n")[0]   # the ORA-20xxx line

        # everything the procedure printed with DBMS_OUTPUT
        lines = []
        line, status = cur.var(str), cur.var(int)
        while True:
            cur.callproc("dbms_output.get_line", (line, status))
            if status.getvalue() != 0:
                break
            lines.append(line.getvalue() or "")
        # drop the ">> Now acting as" line: the page already shows who you are
        return [l for l in lines if not l.startswith(">> Now acting as")], error


# ---- look: colours, glass cards, animated pitch ---------------------------
def background():
    if os.path.exists(VIDEO):
        # the looping clip, darkened so the text stays readable
        st.markdown("""
            <video autoplay muted loop playsinline class="bg-video">
              <source src="app/static/background.mp4" type="video/mp4"></video>
            <div class="bg-shade"></div>""", unsafe_allow_html=True)
    else:
        # animated pitch: moving grass stripes, centre circle, a rolling ball
        st.markdown("""
            <div class="pitch"><div class="stripes"></div><div class="lines"></div>
              <div class="circle"></div><div class="ball">⚽</div></div>
            <div class="bg-shade"></div>""", unsafe_allow_html=True)

    st.markdown("""<style>
    .stApp { background: transparent; }
    [data-testid="stHeader"] { background: transparent; }
    .bg-video, .pitch, .bg-shade { position: fixed; inset: 0; z-index: 0; }
    .bg-video { width: 100vw; height: 100vh; object-fit: cover; }
    .bg-shade { background: linear-gradient(180deg, rgba(5,20,35,.55), rgba(5,20,35,.85)); }
    [data-testid="stMain"], [data-testid="stAppViewContainer"] > section { position: relative; z-index: 1; }

    /* the pitch */
    .pitch { background: #1e7a3c; overflow: hidden; }
    .stripes { position: absolute; inset: -50%;
        background: repeating-linear-gradient(90deg, #1e7a3c 0 80px, #23884a 80px 160px);
        animation: drift 18s linear infinite; }
    .lines { position: absolute; inset: 6vh 4vw; border: 3px solid rgba(255,255,255,.35); }
    .lines::after { content: ""; position: absolute; left: 50%; top: 0; bottom: 0;
        border-left: 3px solid rgba(255,255,255,.35); }
    .circle { position: absolute; left: 50%; top: 50%; width: 26vh; height: 26vh;
        margin: -13vh 0 0 -13vh; border: 3px solid rgba(255,255,255,.35); border-radius: 50%; }
    .ball { position: absolute; top: 62%; font-size: 42px; animation: roll 9s ease-in-out infinite; }
    @keyframes drift { to { transform: translateX(160px); } }
    @keyframes roll { 0% { left: -5%; transform: rotate(0); }
                      50% { left: 90%; transform: rotate(720deg); }
                      100% { left: -5%; transform: rotate(0); } }

    /* text and cards */
    h1, h2, h3, p, label, .stMarkdown { color: #f4f7fb !important; }
    .hero { padding: 22px 28px; border-radius: 18px; margin-bottom: 10px;
        background: linear-gradient(120deg, rgba(47,128,237,.85), rgba(155,81,224,.85)); }
    .hero h1 { margin: 0; font-size: 2.2rem; }
    .hero p { margin: 4px 0 0; opacity: .9; }
    .step { font-weight: 700; font-size: 1.15rem; margin: 18px 0 6px; color: #fff; }
    .card { padding: 14px 18px; border-radius: 14px; margin: 6px 0 8px;
        background: rgba(10,25,45,.72); backdrop-filter: blur(6px);
        border-left: 6px solid var(--c); color: #f4f7fb; }
    .card.locked { opacity: .55; }
    .badge { display: inline-block; padding: 2px 10px; border-radius: 99px;
        background: var(--c); color: #fff; font-size: .8rem; font-weight: 700; }
    .stButton > button { border-radius: 12px; padding: 10px 6px;
        background: rgba(255,255,255,.95); color: #10243b; font-weight: 600; border: none;
        box-shadow: 0 3px 10px rgba(0,0,0,.25); transition: transform .1s; }
    .stButton > button p { color: #10243b !important; font-weight: 600; }
    .stButton > button:hover { transform: translateY(-2px); }
    .stButton > button:hover p { color: #2f80ed !important; }
    .stButton > button[kind="primary"] { background: linear-gradient(120deg, #2f80ed, #9b51e0); }
    .stButton > button[kind="primary"] p { color: #fff !important; }
    .stButton > button[kind="primary"] { width: auto; padding: 10px 30px; }
    .stButton > button:focus, .stButton > button:active { background: #fff; outline: 3px solid #2f80ed; }
    [data-testid="stAlert"] p, [data-testid="stAlert"] code { color: #10243b !important; }
    [data-testid="stWidgetLabel"] p, .stToggle p { color: #fff !important; }
    pre { background: rgba(5,15,30,.9) !important; }
    pre, code { color: #e8f0ff !important; }
    </style>""", unsafe_allow_html=True)


# ---- the page -----------------------------------------------------------
st.set_page_config(page_title="FootRef", page_icon="⚽", layout="wide")
background()

st.markdown("""<div class="hero"><h1>⚽ FootRef</h1>
  <p>UEFA Champions League referees & discipline - real data 2022 to today</p></div>""",
            unsafe_allow_html=True)

# music switch (top right)
if SONG:
    _, right = st.columns([5, 1])
    with right:
        if st.toggle("🎵 Music"):
            st.markdown(f"""<audio autoplay loop>
                <source src="app/static/{SONG}" type="{SONGS[SONG]}"></audio>""",
                        unsafe_allow_html=True)

# STEP 1 - who are you?
st.markdown('<div class="step">1 · Who are you?</div>', unsafe_allow_html=True)
users = app_users()
labels = [f"{name}  ({ROLE_NAMES.get(role, role)}{'' if active == 'Y' else ' - INACTIVE'})"
          for _, name, role, active in users]
pick = st.selectbox("Choose an account", labels, label_visibility="collapsed")
username, _, my_role, active = users[labels.index(pick)]

# a new person starts with a clean page
if st.session_state.get("user") != username:
    st.session_state.user = username
    st.session_state.action = None
    st.session_state.result = None

# STEP 2 - what do you want to do?
st.markdown('<div class="step">2 · What do you want to do?</div>', unsafe_allow_html=True)
cols = st.columns(len(GROUPS))
for col, group in zip(cols, GROUPS):
    with col:
        mine = group["role"] in ("EVERYONE", my_role)
        note = "your tools" if mine else "🔒 not your role - try it, the database will refuse"
        st.markdown(f"""<div class="card {'' if mine else 'locked'}" style="--c:{group['color']}">
            <span class="badge" style="--c:{group['color']}">{group['title']}</span>
            <div style="font-size:.8rem;margin-top:4px">{note}</div></div>""", unsafe_allow_html=True)
        for label, procedure, inputs in group["actions"]:
            if st.button(label, key=procedure, use_container_width=True):
                st.session_state.action = (label, procedure, inputs, group["color"])
                # no boxes to fill in: ask the database straight away
                st.session_state.result = None if inputs else run(username, procedure, [])

# STEP 3 - the answer
action = st.session_state.action
if action:
    label, procedure, inputs, color = action
    st.markdown(f'<div class="step">3 · {label}</div>', unsafe_allow_html=True)

    # the boxes this action needs (if any), then the Run button
    args = []
    if inputs:
        boxes = st.columns(len(inputs))
        for box, (name, default) in zip(boxes, inputs):
            with box:
                if isinstance(default, int):
                    args.append(int(st.number_input(name, value=default, step=1)))
                else:
                    args.append(st.text_input(name, value=default))
        if st.button("▶ Run", key="run", type="primary"):
            st.session_state.result = run(username, procedure, args)

    if st.session_state.result:
        lines, error = st.session_state.result
        if error:
            code = error[:9]
            st.error(f"**Refused by the database.** {ACCESS.get(code, '')}\n\n`{error}`")
        else:
            st.success(f"Answer from the database, as **{username}**")
        if lines:
            st.code("\n".join(lines), language=None)
        st.caption(f"Called {procedure} - the same procedure as in SQL Developer.")