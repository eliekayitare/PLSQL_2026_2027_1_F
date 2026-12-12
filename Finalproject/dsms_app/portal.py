import streamlit as st

PACKAGES = [
    {"name": "Starter Pack (5 hrs)", "price": "$75", "desc": "Basic vehicle controls & initial road session"},
    {"name": "Standard Course (15 hrs)", "price": "$200", "desc": "Junctions, roundabouts, maneuvers & city driving"},
    {"name": "Intensive Test Prep (25 hrs)", "price": "$310", "desc": "Full syllabus + mock practical tests"},
]

TEACHERS = [
    {"name": "Jean Bosco Uwimana", "exp": "7 yrs", "gear": "Manual & Auto"},
    {"name": "Claire Mukamana", "exp": "5 yrs", "gear": "Manual"},
    {"name": "Eric Nshimiyimana", "exp": "9 yrs", "gear": "Automatic"},
]

COURSES = [
    {"course": "Foundation Vehicle Control", "pass_rate": "89%"},
    {"course": "Urban Roads, Junctions & Signals", "pass_rate": "78%"},
    {"course": "Roundabouts & Lane Discipline", "pass_rate": "71%"},
    {"course": "Parking & Reversing Maneuvers", "pass_rate": "74%"},
    {"course": "Pre-Test Mock Readiness", "pass_rate": "82%"},
]

DEFAULT_TEACHER_RECORDS = [
    {
        "student_id": "STU-101",
        "name": "Aline Habimana",
        "phone": "+250 788 214 501",
        "score": 92,
        "risk": "Low Risk",
        "tuition_paid": True,
        "done": "Completed Foundation & Junctions; passed Mock #1",
    },
    {
        "student_id": "STU-102",
        "name": "David Mugisha",
        "phone": "+250 788 349 812",
        "score": 81,
        "risk": "Low–Medium Risk",
        "tuition_paid": True,
        "done": "Completed 10/15 hrs; practicing multi-lane roundabouts",
    },
    {
        "student_id": "STU-103",
        "name": "Grace Ingabire",
        "phone": "+250 788 562 190",
        "score": 68,
        "risk": "Moderate Risk",
        "tuition_paid": False,
        "done": "Completed 6/15 hrs; parallel parking session logged",
    },
    {
        "student_id": "STU-104",
        "name": "Patrick Irakoze",
        "phone": "+250 788 790 433",
        "score": 54,
        "risk": "High Risk",
        "tuition_paid": False,
        "done": "Completed 3/5 hrs; clutch control & observation drills logged",
    },
]


def _init_portal_state():
    if "student_selection" not in st.session_state:
        st.session_state.student_selection = {
            "package": PACKAGES[1]["name"],
            "teacher": TEACHERS[0]["name"],
        }
    if "teacher_records" not in st.session_state:
        st.session_state.teacher_records = [dict(r) for r in DEFAULT_TEACHER_RECORDS]


def render_portal():
    _init_portal_state()

    role = (st.session_state.get("role") or "student").lower()
    user_name = st.session_state.get("user_name") or "User"

    col_title, col_logout = st.columns([5, 1])
    with col_title:
        st.title(f"DSMS {role.capitalize()} Portal")
        st.caption(f"Signed in as: {user_name}")
    with col_logout:
        if st.button("Log Out"):
            st.session_state.role = None
            st.session_state.user_name = ""
            st.rerun()

    st.divider()

    # ---------------- STUDENT VIEW (AFTER LOGIN) ----------------
    if role == "student":
        st.subheader("1. Choose Package & Teacher")
        c1, c2 = st.columns(2)
        with c1:
            pkg_choice = st.selectbox(
                "Select Package",
                [f"{p['name']} — {p['price']}" for p in PACKAGES],
            )
            st.session_state.student_selection["package"] = pkg_choice
        with c2:
            t_choice = st.selectbox(
                "Select Teacher",
                [f"{t['name']} ({t['gear']}, {t['exp']})" for t in TEACHERS],
            )
            st.session_state.student_selection["teacher"] = t_choice

        if st.button("Save Package & Teacher"):
            st.success(f"Saved: **{pkg_choice}** with **{t_choice}**")

        st.divider()

        st.subheader("2. Courses to Study & Pass Rates")
        st.table(
            [
                {"Course": item["course"], "Pass Rate": item["pass_rate"]}
                for item in COURSES
            ]
        )

    # ---------------- TEACHER VIEW (AFTER LOGIN) ----------------
    else:
        st.subheader("Records of Things Done")
        st.table(
            [
                {
                    "ID": rec["student_id"],
                    "Student": rec["name"],
                    "Phone Number": rec["phone"],
                    "Things Done": rec["done"],
                }
                for rec in st.session_state.teacher_records
            ]
        )

        st.divider()

        st.subheader("Students Ranked Best to Worst (Risk of Failure & Tuition)")
        st.caption("Students who have not paid tuition are underlined in red.")

        ranked = sorted(
            st.session_state.teacher_records,
            key=lambda x: x["score"],
            reverse=True,
        )
        for rank, s in enumerate(ranked, start=1):
            tuition_text = "Tuition Paid" if s["tuition_paid"] else "Tuition Not Paid"
            if s["tuition_paid"]:
                name_html = f"<strong>#{rank}. {s['name']}</strong>"
                tuition_html = f"<span style='color:green;'>{tuition_text}</span>"
            else:
                red_underline = (
                    "text-decoration: underline; "
                    "text-decoration-color: red; "
                    "text-decoration-thickness: 2px;"
                )
                name_html = f"<strong style='{red_underline}'>#{rank}. {s['name']}</strong>"
                tuition_html = f"<span style='{red_underline}'>{tuition_text}</span>"

            st.markdown(
                f"{name_html} ({s['student_id']} | {s['phone']}) — "
                f"Score: **{s['score']}/100** | "
                f"Risk of Failure: **{s['risk']}** | {tuition_html}",
                unsafe_allow_html=True,
            )