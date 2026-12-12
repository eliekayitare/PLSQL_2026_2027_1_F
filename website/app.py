"""ARMS website - Academic Records Management System.

Run with run_website.ps1 (it asks for the database passwords and starts
Streamlit). Each page calls the ARMS PL/SQL packages; the database checks
the user's role on every call, so a page can never show more than the
user's role allows.
"""

from __future__ import annotations

import anthropic
import pandas as pd
import streamlit as st

import ai_assistant
import arms_db
import charts
from arms_db import ArmsError

st.set_page_config(page_title="ARMS", page_icon=":material/school:", layout="wide")

ROLE_LABEL = {"STUDENT": "Student", "INSTRUCTOR": "Instructor",
              "REGISTRAR": "Registrar", "ADMIN": "Administrator"}
GRADES = ["A", "B", "C", "D", "F", "P", "W"]


# ----------------------------------------------------------------------
# Helpers
# ----------------------------------------------------------------------
def user() -> dict:
    return st.session_state["user"]


def uid() -> int:
    return int(user()["user_id"])


def run(action, *args, success: str | None = None):
    """Run a database call; show ARMS refusals as a clear error box."""
    try:
        result = action(*args)
    except ArmsError as e:
        code = f"ORA-{e.code}: " if e.code else ""
        st.error(f"{code}{e}", icon=":material/block:")
        return None
    if success:
        st.success(success, icon=":material/check_circle:")
    return result


def show_output(lines):
    """Show what a PL/SQL procedure printed with DBMS_OUTPUT."""
    if lines:
        st.code("\n".join(lines), language=None)


@st.cache_data(ttl=600, show_spinner=False)
def reference(name: str) -> pd.DataFrame:
    sql = {
        "courses": "SELECT course_id, title, credit_hours FROM courses ORDER BY course_id",
        "terms": "SELECT term_name, start_date, end_date FROM terms ORDER BY start_date",
    }[name]
    return arms_db.query(sql)


@st.cache_data(ttl=300, show_spinner=False)
def view(name: str) -> pd.DataFrame:
    if not name.startswith("v_ai_") or not name.replace("_", "").isalnum():
        raise ArmsError("Unknown view.")
    return arms_db.query(f"SELECT * FROM {name}")


def course_picker(label: str, key: str) -> int | None:
    courses = reference("courses")
    options = dict(zip(courses["course_id"],
                       courses["course_id"].astype(str) + " - " + courses["title"]
                       + " (" + courses["credit_hours"].astype(str) + " credits)"))
    return st.selectbox(label, list(options), format_func=options.get, key=key)


def term_picker(label: str, key: str) -> str | None:
    terms = reference("terms")
    names = list(terms["term_name"])
    return st.selectbox(label, names, index=len(names) - 1 if names else None, key=key)


def table(frame: pd.DataFrame, empty: str = "Nothing to show."):
    if frame is None:
        return
    if frame.empty:
        st.info(empty)
    else:
        st.dataframe(frame, hide_index=True, width="stretch")


# ----------------------------------------------------------------------
# Login
# ----------------------------------------------------------------------
def page_login():
    left, mid, right = st.columns([1, 1.2, 1])
    with mid:
        st.title("ARMS")
        st.caption("Academic Records Management System")
        with st.form("login"):
            username = st.text_input("Username", autocomplete="username")
            password = st.text_input("Password", type="password", autocomplete="current-password")
            submitted = st.form_submit_button("Log in", type="primary", width="stretch")
        if submitted:
            found = run(arms_db.login, username, password)
            if found:
                st.session_state["user"] = found
                st.rerun()
        st.caption("Five wrong passwords lock the account; the administrator can unlock it.")


def page_logout():
    for key in list(st.session_state):
        del st.session_state[key]
    st.rerun()


# ----------------------------------------------------------------------
# Pages for everyone
# ----------------------------------------------------------------------
def page_overview():
    st.title("Student outcomes")
    st.caption("Open University Learning Analytics dataset, loaded into ARMS. "
               "Groups smaller than 10 students are not shown.")
    summary = run(view, "v_ai_summary")
    if summary is None or summary.empty:
        return
    s = summary.iloc[0]
    cols = st.columns(5)
    cols[0].metric("Students", f"{int(s['students']):,}")
    cols[1].metric("Enrollments", f"{int(s['enrollments']):,}")
    cols[2].metric("Passed", f"{s['pass_rate_pct']:.1f}%")
    cols[3].metric("Withdrew", f"{s['withdraw_rate_pct']:.1f}%")
    cols[4].metric("Failed", f"{s['fail_rate_pct']:.1f}%")

    st.subheader("Three findings")
    findings = run(view, "v_ai_findings")
    if findings is not None:
        for _, f in findings.sort_values("finding_no").iterrows():
            with st.container(border=True):
                st.markdown(f"**{int(f['finding_no'])}. {f['title']}**")
                st.write(f["evidence"])
                st.caption(f"What to do: {f['action']}  ·  Source: {f['source_view']}")

    tab1, tab2, tab3, tab4 = st.tabs(["First assessment", "Workload", "Deprivation", "Courses"])
    with tab1:
        data = run(view, "v_ai_first_assessment")
        if data is not None:
            st.altair_chart(charts.outcome_bars(
                data, "first_assessment", "Outcome by score on the first assessment",
                "First assessment"))
    with tab2:
        data = run(view, "v_ai_workload")
        if data is not None:
            st.altair_chart(charts.outcome_bars(
                data, "credits_band", "Outcome by credits studied at the same time",
                "Credits"))
    with tab3:
        data = run(view, "v_ai_outcome_by_group")
        if data is not None:
            imd = data[data["dimension"] == "Deprivation (IMD band)"]
            imd = imd[imd["category"] != "Unknown"]
            st.altair_chart(charts.single_bars(
                imd, "category", "pass_rate_pct",
                "Pass rate by deprivation band (0-10% = most deprived areas)",
                "IMD band", "% passed"))
    with tab4:
        table(run(view, "v_ai_course_outcomes"))


def page_prediction():
    st.title("Who is at risk of failing or withdrawing?")
    comparison = run(view, "v_ai_prediction_comparison")
    if comparison is not None and not comparison.empty:
        st.subheader("Two methods, tested on students they never saw")
        first = comparison.iloc[0]
        st.caption(f"Trained on {int(first['train_rows']):,} enrollments, "
                   f"tested on {int(first['test_rows']):,} from {first['test_year']}.")
        cols = st.columns(len(comparison))
        for col, (_, m) in zip(cols, comparison.iterrows()):
            with col.container(border=True):
                st.markdown(f"**{m['method']}**")
                st.caption(m["description"])
                a, b, c, d = st.columns(4)
                a.metric("Accuracy", f"{m['accuracy_pct']:.1f}%")
                b.metric("Precision", f"{m['precision_pct']:.1f}%")
                c.metric("Recall", f"{m['recall_pct']:.1f}%")
                d.metric("F1", f"{m['f1_pct']:.1f}%")
                st.write(f"Caught **{int(m['caught']):,}** at-risk students, missed "
                         f"**{int(m['missed']):,}**, {int(m['false_alarms']):,} false alarms.")

    st.subheader("What if? Risk for a student with these facts")
    options = {
        "first": ["Not submitted", "Under 40", "40-59", "60-79", "80-100"],
        "credits": ["Up to 60", "61-90", "91-120", "Over 120"],
        "attempts": ["First attempt", "Second attempt", "Third attempt or more"],
        "imd": ["0-10%", "10-20", "20-30%", "30-40%", "40-50%", "50-60%", "60-70%",
                "70-80%", "80-90%", "90-100%", "Unknown"],
        "education": ["No Formal quals", "Lower Than A Level", "A Level or Equivalent",
                      "HE Qualification", "Post Graduate Qualification"],
        "age": ["0-35", "35-55", "55<="],
    }
    with st.form("whatif"):
        c1, c2, c3 = st.columns(3)
        first = c1.selectbox("First assessment score", options["first"], index=3)
        credits = c2.selectbox("Credits this term", options["credits"], index=0)
        attempts = c3.selectbox("Attempt", options["attempts"])
        imd = c1.selectbox("Deprivation band (IMD)", options["imd"], index=5)
        education = c2.selectbox("Highest education", options["education"], index=2)
        age = c3.selectbox("Age band", options["age"])
        go = st.form_submit_button("Estimate risk", type="primary")
    if go:
        p = run(arms_db.value_function, "pkg_predict.risk_probability", float,
                [first, credits, attempts, imd, education, age])
        if p is not None:
            st.metric("Chance of failing or withdrawing (Naive Bayes)", f"{p * 100:.1f}%")
            st.progress(min(max(p, 0.0), 1.0))
            st.caption("Based on groups of past students, not on any one person. "
                       "Use it to offer help early, never to judge a student.")

    with st.expander("Risk by factor (training data)"):
        table(run(view, "v_ai_risk_factors"))
    with st.expander("Predicted vs actual risk by course"):
        table(run(view, "v_ai_risk_by_course"))

    if user()["role_code"] == "ADMIN":
        st.subheader("Retrain and compare")
        year = st.selectbox("Test year", ["2014", "2013"])
        if st.button("Run pkg_predict.train_and_compare"):
            with st.spinner("Training both methods..."):
                lines = run(arms_db.procedure, "pkg_predict.train_and_compare", [uid(), year],
                            success="Training finished.")
            show_output(lines)
            view.clear()


NO_KEY_HELP = """**Ask the AI needs a Claude API key.**

1. Create a key at **console.anthropic.com** -> API keys (the account needs credit; each question costs a few cents).
2. In the `website` folder, create a file named `.env` with one line: `ANTHROPIC_API_KEY=your-key`
3. Reload this page. The file is never committed to Git."""


def page_ask_ai():
    st.title("Ask the AI")
    st.caption("Claude answers from the v_ai_* views only, through the read-only database user "
               "AI_READER. Each query it runs is shown below its answer.")
    try:
        catalog = st.session_state.get("ai_catalog") or arms_db.ai_catalog()
        st.session_state["ai_catalog"] = catalog
    except ArmsError as e:
        st.error(f"The AI cannot reach its views: {e}")
        return
    history = st.session_state.setdefault("ai_history", [])
    shown = st.session_state.setdefault("ai_shown", [])

    with st.sidebar:
        if st.button("Clear the conversation"):
            history.clear()
            shown.clear()
            st.rerun()

    for item in shown:
        with st.chat_message(item["role"]):
            st.markdown(item["text"])
            for q in item.get("queries", []):
                _show_query(q)

    examples = ["Which course has the highest withdrawal rate?",
                "How does the first assessment relate to passing?",
                "Which prediction method should advisers use, and why?"]
    ready = ai_assistant.has_credentials()
    if not ready:
        st.warning(NO_KEY_HELP, icon=":material/key:")
    question = st.chat_input("Ask about courses, outcomes, risk...", disabled=not ready)
    if not shown and not question:
        cols = st.columns(len(examples))
        for col, ex in zip(cols, examples):
            if col.button(ex, width="stretch", disabled=not ready):
                question = ex
    if not question:
        return

    shown.append({"role": "user", "text": question})
    with st.chat_message("user"):
        st.markdown(question)
    with st.chat_message("assistant"):
        with st.spinner("Looking at the data..."):
            try:
                answer = ai_assistant.ask(question, history, catalog)
            except anthropic.AuthenticationError:
                st.error("Claude did not accept the API key. Check the key in "
                         "`website\\.env` (or create a new one), then ask again.")
                shown.pop()
                return
            except anthropic.RateLimitError:
                st.error("The AI is busy (rate limit). Try again in a minute.")
                shown.pop()
                return
            except anthropic.APIConnectionError:
                st.error("Cannot reach the Claude API. Check the internet connection.")
                shown.pop()
                return
            except anthropic.APIStatusError as e:
                st.error(f"The Claude API returned an error ({e.status_code}).")
                shown.pop()
                return
            except TypeError as e:
                if "api_key" in str(e) or "auth" in str(e).lower():
                    st.warning(NO_KEY_HELP)
                    shown.pop()
                    return
                raise
        st.markdown(answer.text)
        if answer.note:
            st.caption(answer.note)
        for q in answer.queries:
            _show_query(q)
    shown.append({"role": "assistant", "text": answer.text, "queries": answer.queries})


def _show_query(q):
    with st.expander(f"SQL: {q.purpose or 'query'}" + ("  (refused)" if q.error else "")):
        st.code(q.sql, language="sql")
        if q.error:
            st.error(q.error)
        elif q.rows is not None:
            st.dataframe(q.rows, hide_index=True, width="stretch")


def page_account():
    st.title("My account")
    u = user()
    st.write(f"**{u['full_name']}** ({u['username']}), {ROLE_LABEL[u['role_code']]}")
    with st.form("password", clear_on_submit=True):
        old = st.text_input("Current password", type="password", autocomplete="current-password")
        new = st.text_input("New password (at least 8 characters)", type="password",
                            autocomplete="new-password")
        again = st.text_input("New password again", type="password", autocomplete="new-password")
        if st.form_submit_button("Change password"):
            if new != again:
                st.error("The two new passwords are not the same.")
            else:
                run(arms_db.procedure, "pkg_security.change_own_password", [uid(), old, new],
                    success="Your password was changed.")


# ----------------------------------------------------------------------
# Student
# ----------------------------------------------------------------------
def rules_note():
    max_credits = run(arms_db.plsql_number, "pkg_rules.c_max_credits_per_term")
    deadline = run(arms_db.plsql_number, "pkg_rules.c_enroll_deadline_days")
    if max_credits is not None and deadline is not None:
        st.caption(f"Rules now in force (pkg_rules): at most {max_credits:.0f} credits per term; "
                   f"enrollment closes {deadline:.0f} days after the term starts; "
                   "prerequisites must be passed first.")


def page_my_record():
    st.title("My academic record")
    record = run(arms_db.cursor_function, "pkg_web.my_record", [uid()])
    if record is not None:
        if not record.empty:
            c = st.columns(3)
            c[0].metric("Courses", len(record))
            passed = (record["final_result"].isin(["Pass", "Distinction"])
                      | record["grade"].isin(["A", "B", "C", "D", "P"]))
            c[1].metric("Passed", int(passed.sum()))
            c[2].metric("Credits", int(record["credits"].sum()))
        table(record, "You have no courses yet.")

    st.subheader("Enroll in a course")
    rules_note()
    with st.form("enroll_self"):
        course = course_picker("Course", "self_course")
        term = term_picker("Term", "self_term")
        if st.form_submit_button("Enroll", type="primary"):
            lines = run(arms_db.procedure, "pkg_academic.enroll",
                        [uid(), int(user()["student_id"]), course, term])
            if lines is not None:
                st.success("Enrolled.")
                show_output(lines)


# ----------------------------------------------------------------------
# Instructor
# ----------------------------------------------------------------------
def page_my_students():
    st.title("My students")
    st.caption("Students you teach now, and former students: you can still open their records "
               "years later. Every record you open is written to the access log.")
    c1, c2 = st.columns([1, 2])
    which = c1.radio("Show", ["CURRENT", "FORMER", "ALL"], horizontal=True,
                     format_func=str.title)
    search = c2.text_input("Search by name or student ID")
    students = run(arms_db.cursor_function, "pkg_web.my_students", [uid(), which, search or None])
    table(students, "No students match.")
    if students is not None and len(students) >= 500:
        st.caption("Showing the 500 most recent; search by name or ID to find others.")
    if students is None or students.empty:
        return
    labels = dict(zip(students["student_id"],
                      students["student_id"].astype(str) + " - " + students["name"]))
    sid = st.selectbox("Open the record of", list(labels), format_func=labels.get)
    if sid is not None:
        record = run(arms_db.cursor_function, "pkg_instructor_records.student_record_cur",
                     [uid(), int(sid)])
        table(record)


def page_grades():
    st.title("Enter or change a grade")
    st.caption("After the term has ended, a change does not apply at once: it becomes a request "
               "that the registrar approves or rejects (rule R8).")
    with st.form("grade"):
        c1, c2 = st.columns(2)
        sid = c1.number_input("Student ID", min_value=1, step=1, value=None)
        with c1:
            course = course_picker("Course", "g_course")
            term = term_picker("Term", "g_term")
        grade = c2.selectbox("Grade", GRADES)
        comments = c2.text_input("Comment / reason for a change")
        if st.form_submit_button("Submit grade", type="primary"):
            if sid is None:
                st.error("Enter a student ID.")
            else:
                lines = run(arms_db.procedure, "pkg_academic.submit_grade",
                            [uid(), int(sid), course, term, grade, comments or None])
                if lines is not None:
                    st.success("Done.")
                    show_output(lines)


# ----------------------------------------------------------------------
# Registrar
# ----------------------------------------------------------------------
def page_records():
    st.title("Student records")
    search = st.text_input("Find a student by name or ID")
    if not search:
        return
    found = run(arms_db.cursor_function, "pkg_web.find_students", [uid(), search])
    table(found, "No student found.")
    if found is None or found.empty:
        return
    labels = dict(zip(found["student_id"], found["student_id"].astype(str) + " - " + found["name"]))
    sid = st.selectbox("Open the record of", list(labels), format_func=labels.get)
    table(run(arms_db.cursor_function, "pkg_web.student_record", [uid(), int(sid)]))


def page_enroll():
    st.title("Enroll a student")
    rules_note()
    with st.form("enroll"):
        sid = st.number_input("Student ID", min_value=1, step=1, value=None)
        course = course_picker("Course", "r_course")
        term = term_picker("Term", "r_term")
        if st.form_submit_button("Enroll", type="primary"):
            if sid is None:
                st.error("Enter a student ID.")
            else:
                lines = run(arms_db.procedure, "pkg_academic.enroll", [uid(), int(sid), course, term])
                if lines is not None:
                    st.success("Enrolled.")
                    show_output(lines)


def page_grade_changes():
    st.title("Grade change requests")
    pending = run(arms_db.cursor_function, "pkg_web.pending_changes", [uid()])
    table(pending, "No grade change is waiting for a decision.")
    if pending is None or pending.empty:
        return
    with st.form("decide"):
        request = st.selectbox("Request", list(pending["request_id"]))
        note = st.text_input("Note (required to reject)")
        a, r = st.columns(2)
        approve = a.form_submit_button("Approve", type="primary", width="stretch")
        reject = r.form_submit_button("Reject", width="stretch")
    if approve or reject:
        name = "pkg_academic.approve_grade_change" if approve else "pkg_academic.reject_grade_change"
        lines = run(arms_db.procedure, name, [uid(), int(request), note or None])
        if lines is not None:
            show_output(lines)
            st.button("Refresh the list")


def page_audit():
    st.title("Audit history")
    st.caption("Written by database triggers. It shows which website user made each change; "
               "nobody can edit or delete these rows.")
    c1, c2 = st.columns(2)
    tables = ["(all)", "GRADES", "ENROLLMENTS", "STUDENTS", "APP_USERS", "LOAD_RUNS"]
    which = c1.selectbox("Table", tables)
    rows = c2.slider("Rows", 10, 500, 50, step=10)
    table(run(arms_db.cursor_function, "pkg_web.audit_history",
              [uid(), None if which == "(all)" else which, rows]), "No changes recorded.")


# ----------------------------------------------------------------------
# Admin
# ----------------------------------------------------------------------
def page_users():
    st.title("Users")
    users = run(arms_db.cursor_function, "pkg_web.users", [uid()])
    table(users)
    if users is None:
        return
    labels = dict(zip(users["user_id"], users["user_id"].astype(str) + " - " + users["username"]))
    t1, t2, t3, t4 = st.tabs(["Status", "Password", "Role", "New user"])
    with t1, st.form("status"):
        who = st.selectbox("User", list(labels), format_func=labels.get, key="st_user")
        status = st.radio("Status", ["ACTIVE", "INACTIVE"], horizontal=True)
        if st.form_submit_button("Save status"):
            show_output(run(arms_db.procedure, "pkg_security.set_status", [uid(), int(who), status]))
    with t2, st.form("setpw", clear_on_submit=True):
        who = st.selectbox("User", list(labels), format_func=labels.get, key="pw_user")
        pw = st.text_input("New password (at least 8 characters)", type="password",
                           autocomplete="new-password")
        if st.form_submit_button("Set password (also unlocks)"):
            show_output(run(arms_db.procedure, "pkg_security.set_password", [uid(), int(who), pw]))
    with t3, st.form("role"):
        who = st.selectbox("User", list(labels), format_func=labels.get, key="ro_user")
        role = st.selectbox("New role", list(ROLE_LABEL), format_func=ROLE_LABEL.get)
        link = st.number_input("Student or instructor ID (for those roles)", min_value=1,
                               step=1, value=None)
        if st.form_submit_button("Change role"):
            sid = int(link) if role == "STUDENT" and link else None
            iid = int(link) if role == "INSTRUCTOR" and link else None
            show_output(run(arms_db.procedure, "pkg_security.change_role",
                            [uid(), int(who), role, sid, iid]))
    with t4, st.form("newuser", clear_on_submit=True):
        c1, c2 = st.columns(2)
        username = c1.text_input("Username")
        full_name = c2.text_input("Full name")
        role = c1.selectbox("Role", list(ROLE_LABEL), format_func=ROLE_LABEL.get, key="nu_role")
        link = c2.number_input("Student or instructor ID (for those roles)", min_value=1,
                               step=1, value=None, key="nu_link")
        if st.form_submit_button("Create user"):
            sid = int(link) if role == "STUDENT" and link else None
            iid = int(link) if role == "INSTRUCTOR" and link else None
            show_output(run(arms_db.procedure, "pkg_security.create_user",
                            [uid(), username, full_name, role, sid, iid]))
            st.caption("Set a password for the new user on the Password tab.")


# ----------------------------------------------------------------------
# Navigation: each role sees only its own pages
# ----------------------------------------------------------------------
def main():
    if "user" not in st.session_state:
        st.navigation([st.Page(page_login, title="Log in", icon=":material/login:")]).run()
        return

    u = user()
    role = u["role_code"]
    common = [
        st.Page(page_overview, title="Outcomes", icon=":material/bar_chart:", default=True),
        st.Page(page_prediction, title="Risk prediction", icon=":material/insights:"),
        st.Page(page_ask_ai, title="Ask the AI", icon=":material/smart_toy:"),
    ]
    mine = {
        "STUDENT": [st.Page(page_my_record, title="My record", icon=":material/description:")],
        "INSTRUCTOR": [
            st.Page(page_my_students, title="My students", icon=":material/groups:"),
            st.Page(page_grades, title="Grades", icon=":material/grading:"),
        ],
        "REGISTRAR": [
            st.Page(page_records, title="Student records", icon=":material/folder_shared:"),
            st.Page(page_enroll, title="Enroll a student", icon=":material/how_to_reg:"),
            st.Page(page_grade_changes, title="Grade changes", icon=":material/rule:"),
            st.Page(page_audit, title="Audit history", icon=":material/history:"),
        ],
        "ADMIN": [
            st.Page(page_users, title="Users", icon=":material/manage_accounts:"),
            st.Page(page_audit, title="Audit history", icon=":material/history:"),
        ],
    }[role]
    account = [st.Page(page_account, title="My account", icon=":material/person:"),
               st.Page(page_logout, title="Log out", icon=":material/logout:")]

    with st.sidebar:
        st.markdown(f"**{u['full_name']}**  \n{ROLE_LABEL[role]}")
    st.navigation({"ARMS": common, ROLE_LABEL[role]: mine, "Account": account}).run()


main()
