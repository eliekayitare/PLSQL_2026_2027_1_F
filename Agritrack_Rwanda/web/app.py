"""
AgriTrack Rwanda - web/app.py
The website.

Two kinds of pages:
  PUBLIC  the home page "/" (graphs, prediction, Ask the AI): no login,
          read as AGRITRACK_PUBLIC from the V_PUB_* views (public.py, ai.py)
  STAFF   data entry, review, history, users: login, run as AGRITRACK_WEB
          through the PL/SQL packages, which check the role
          browser -> Flask (this file) -> AGRITRACK_WEB -> packages -> tables
The browser only keeps a signed cookie with the user's id. On every staff
page the id is handed to pkg_security.set_user, which checks again that
the user still exists and is active.

Run:  python app.py   then open http://127.0.0.1:5000
"""
import hashlib
import os
import secrets
import time
from functools import wraps

import oracledb
from dotenv import load_dotenv
from datetime import date

from flask import Flask, flash, jsonify, redirect, render_template, request, session, url_for

import public
from ai import AIError, answer_question
from db import close_db, get_db, oracle_message, public_query, report
from ml.predict import predict_and_save

load_dotenv()

app = Flask(__name__)
# signs the login cookie so nobody can fake it; set FLASK_SECRET in .env
app.secret_key = os.getenv("FLASK_SECRET") or secrets.token_hex(32)
app.teardown_appcontext(close_db)

# the STAFF pages each role sees (the database checks again anyway).
# Graphs, prediction and Ask the AI are on the public home page, for everyone.
# (title, roles, page, what it is for)
MENU = [
    ("Data entry",      "DATA_ENTRY",       "entry",   "Add and fix harvests, ask for deletions"),
    ("Review & alerts", "SUPERVISOR,ADMIN", "review",  "Approve, reject, alerts, requests and notes"),
    ("History",         "ADMIN",            "history", "Who did what, with which role, and when"),
    ("Users",           "ADMIN",            "users",   "Accounts, roles, passwords"),
]


def login_required(view):
    """Put on every page that needs a logged-in user."""
    @wraps(view)
    def wrapper(*args, **kwargs):
        if "user_id" not in session:
            flash("Please log in first.", "error")
            return redirect(url_for("login"))
        try:
            # tell the database who is asking (checks the user is still active)
            get_db().cursor().callproc("pkg_security.set_user", [session["user_id"]])
        except oracledb.DatabaseError as e:
            session.clear()
            flash(oracle_message(e), "error")
            return redirect(url_for("login"))
        return view(*args, **kwargs)
    return wrapper


@app.context_processor
def staff_menu():
    """The staff links for the top bar (empty for a visitor)."""
    role = session.get("role")
    menu = [(name, page) for name, roles, page, _ in MENU if role and role in roles.split(",")]
    lock = None
    if role:                                     # staff: is the data locked?
        try:
            lock = report("pkg_oversight.lock_info")[0]
        except (oracledb.DatabaseError, IndexError):
            lock = None
    return {"staff_menu": menu, "fmt": fmt, "suggested": SUGGESTED, "lock": lock}


# ---------------------------------------------------------------------
# PUBLIC home page: everything a visitor needs, no login
# ---------------------------------------------------------------------
SUGGESTED = [
    "Which crop do farmers harvest the most?",
    "Which 5 districts harvested the most maize?",
    "How much of the harvest is lost, and for which crops?",
    "Do women farmers sell less of their harvest than men?",
    "How many cows are kept in Nyagatare?",
    "Ni ikihe gihingwa cyeze cyane mu Majyaruguru?",
]


@app.route("/", methods=["GET"])
def index():
    months = int(request.args.get("months") or 6)
    est_in = {k: request.args.get(k, "") for k in ("district", "crop", "area")}
    try:
        d = public.dashboard()
        models = public.models()
        milk = public.milk_forecast(months)
        districts, crops = public.choices()
        points = public.prediction_points()
    except oracledb.DatabaseError as e:
        return render_template("index.html", error=oracle_message(e))

    estimate = None
    if all(est_in.values()):
        try:
            estimate = public.harvest_estimate(int(est_in["district"]), int(est_in["crop"]), float(est_in["area"]))
            if not estimate:
                flash("No checked harvests of this crop yet, so no estimate can be made.", "error")
        except ValueError:
            flash("Type the area as a number of square metres.", "error")

    return render_template(
        "index.html", d=d, insights=public.insights(d),
        models=models, model_insight=public.model_insight(models), points=points,
        milk=milk, milk_insight=public.milk_insight(milk), months=months,
        future=[m for m in milk if m["KIND"] == "FORECAST"],
        districts=districts, crops=crops, est_in=est_in, estimate=estimate,
    )


# Ask the AI: at most 10 questions per visitor per hour (the Gemini key has a quota)
_ASKED = {}
ASK_LIMIT, ASK_WINDOW = 10, 3600


def visitor_code():
    """The username of a staff member, or a short anonymous code for a visitor."""
    if session.get("username"):
        return session["username"]
    ip = request.headers.get("X-Forwarded-For", request.remote_addr or "?").split(",")[0]
    return "visitor-" + hashlib.sha256(ip.encode()).hexdigest()[:8]     # the IP itself is never stored


@app.route("/ask", methods=["POST"])
def ask():
    question = (request.get_json(silent=True) or {}).get("question", "").strip()
    if not question:
        return jsonify(error="Type a question first."), 400
    if len(question) > 1000:
        return jsonify(error="The question is too long (1000 characters at most)."), 400

    who = visitor_code()
    now = time.time()
    recent = [t for t in _ASKED.get(who, []) if now - t < ASK_WINDOW]
    if len(recent) >= ASK_LIMIT and "user_id" not in session:
        return jsonify(error="You asked 10 questions in the last hour. Please wait a little."), 429
    _ASKED[who] = recent + [now]

    try:
        result = answer_question(question, lambda sql: public_query(sql))
    except AIError as e:
        result = {"answer": None, "error": str(e), "sql": "", "rows": [], "columns": []}
    except Exception as e:                        # anything unexpected: say it kindly
        result = {"answer": None, "error": f"The AI could not answer right now ({e}).",
                  "sql": "", "rows": [], "columns": []}

    try:                                          # keep every question and the SQL as proof
        get_db().cursor().callfunc("pkg_ai.log_public", int, [
            question, result.get("sql") or None, len(result.get("rows") or []),
            result.get("answer") or result.get("error"), who])
    except oracledb.DatabaseError:
        pass
    return jsonify(result)


# old addresses -> the matching part of the home page
@app.route("/reports")
def reports():
    return redirect(url_for("index", _anchor="graphs"))


@app.route("/prediction")
def prediction():
    return redirect(url_for("index", _anchor="prediction"))


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "")
        try:
            cur = get_db().cursor()
            cur.callproc("pkg_security.login", [username, password])
            session.clear()
            session["user_id"] = cur.callfunc("pkg_security.get_user_id", int)
            session["username"] = cur.callfunc("pkg_security.get_username", str)
            session["role"] = cur.callfunc("pkg_security.get_role", str)
            session["district"] = cur.callfunc("pkg_security.get_district", int)
            if session["role"] == "ANALYST":          # this role was replaced by the public page
                session.clear()
                flash("Analyst accounts are closed: everything is on the public home page.", "info")
                return redirect(url_for("index"))
            return redirect(url_for("home"))
        except oracledb.DatabaseError as e:
            flash(oracle_message(e), "error")       # e.g. Wrong username or password
    return render_template("login.html")


@app.route("/logout")
@login_required
def logout():
    get_db().cursor().callproc("pkg_security.logout")   # writes LOGOUT to the history
    session.clear()
    flash("You are logged out.", "info")
    return redirect(url_for("index"))


@app.route("/home")
@login_required
def home():
    role = session["role"]
    menu = [(name, page, about) for name, roles, page, about in MENU if role in roles.split(",")]
    return render_template("home.html", menu=menu)


def fmt(number):
    """12345.6 -> '12,346'"""
    return f"{number:,.0f}" if number is not None else "-"


# ---------------------------------------------------------------------
# Data entry (PKG_HARVEST). The page only sends what the user typed;
# Oracle decides: the role (package), the district, the status, the
# yield and alerts (triggers), and writes the history.
# ---------------------------------------------------------------------
def number(field):
    """A number typed in a form field, or None when left empty."""
    text = request.form.get(field, "").strip().replace(",", "")
    return float(text) if text else None


@app.route("/entry")
@login_required
def entry():
    segment = request.args.get("segment", "").strip()
    farmer_no = request.args.get("farmer", "").strip()
    district = request.args.get("district", "").strip()
    crops, districts, my_farmers, pending, rejected, requests, reopened = [], [], [], [], [], [], []
    unlock_choices, my_unlocks = [], []
    farmer = plots = harvests = None
    try:
        crops = report("pkg_harvest.crop_list")
        districts = report("pkg_harvest.district_list")
        my_farmers = report("pkg_harvest.my_farmers")
        pending = report("pkg_harvest.pending_harvests")
        rejected = report("pkg_harvest.rejected_harvests")
        requests = report("pkg_request.my_requests")
        reopened = report("pkg_oversight.reopened_for_me")
        if session.get("role") == "DATA_ENTRY":
            my_unlocks = report("pkg_oversight.my_unlock_requests")
            if get_db().cursor().callfunc("pkg_oversight.is_locked", str) == "Y":
                unlock_choices = report("pkg_oversight.unlock_choices")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")            # not allowed on this page at all
        return redirect(url_for("home"))

    # a district chosen in the drop-down: Oracle decides if this user may see it
    if district:
        try:
            my_farmers = report("pkg_harvest.district_farmers", int(district))
        except oracledb.DatabaseError as e:
            flash(oracle_message(e), "error")        # e.g. DATA_ENTRY choosing another district
            district = ""

    if segment and farmer_no:
        try:
            farmer = report("pkg_harvest.find_farmer", int(segment), int(farmer_no))[0]
            plots = report("pkg_harvest.farmer_plots", farmer["FARMER_ID"])
            harvests = report("pkg_harvest.farmer_harvests", farmer["FARMER_ID"])
        except oracledb.DatabaseError as e:
            flash(oracle_message(e), "error")        # wrong district, farmer not found
            farmer = None
        except ValueError:
            flash("Segment and farmer number must be numbers.", "error")

    shown = int(district) if district else session.get("district")
    return render_template("entry.html", crops=crops, districts=districts, shown=shown,
                           my_farmers=my_farmers, pending=pending, rejected=rejected,
                           requests=requests, reopened=reopened,
                           unlock_choices=unlock_choices, my_unlocks=my_unlocks,
                           passes={r["HARVEST_ID"] for r in my_unlocks if r["STATUS"] == "APPROVED"},
                           asked={r["HARVEST_ID"] for r in my_unlocks if r["STATUS"] in ("WAITING", "FORWARDED")},
                           waiting={r["HARVEST_ID"] for r in requests if r["STATUS"] == "PENDING"},
                           farmer=farmer, plots=plots, harvests=harvests, fmt=fmt,
                           segment=segment, farmer_no=farmer_no, today=date.today().isoformat())


def check_with_model(harvest_id):
    """Ask the machine-learning model what it expected, and tell the user."""
    try:
        outcome = predict_and_save(report, get_db().cursor(), harvest_id)
    except Exception as e:                     # the harvest is saved even if the model fails
        flash(f"The prediction model could not check this harvest: {e}", "error")
        return
    if outcome is None:
        return
    kg, result = outcome
    if result == "OK":
        flash(f"The model expected about {fmt(kg)} kg for this harvest - close enough.", "info")
    else:
        flash(f"The model expected about {fmt(kg)} kg - the value you typed is "
              f"{'much higher' if result == 'TOO_HIGH' else 'much lower'}. "
              f"A supervisor alert was raised; please check it.", "error")


def back_to_farmer():
    return redirect(url_for("entry", segment=request.form.get("segment"),
                            farmer=request.form.get("farmer")))


@app.route("/entry/add", methods=["POST"])
@login_required
def entry_add():
    try:
        interview = request.form.get("interview") or None
        new_id = get_db().cursor().callfunc("pkg_harvest.add_harvest", int, [
            int(request.form["plot_id"]),
            int(request.form["crop_id"]),
            number("qty_kg"),
            request.form.get("unit") or "Kg",
            request.form.get("seed_type") or None,
            request.form.get("sowing_period") or None,
            date.fromisoformat(interview) if interview else date.today(),
        ])
        flash(f"Harvest {new_id} saved. It now waits for a supervisor (PENDING).", "info")
        check_with_model(new_id)
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    except (KeyError, ValueError):
        flash("Please choose a plot and a crop, and type numbers only.", "error")
    return back_to_farmer()


@app.route("/entry/<int:harvest_id>/update", methods=["POST"])
@login_required
def entry_update(harvest_id):
    try:
        get_db().cursor().callproc("pkg_harvest.update_qty", [harvest_id, number("qty_kg")])
        flash(f"Harvest {harvest_id} changed. It goes back to the supervisor (PENDING).", "info")
        check_with_model(harvest_id)
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    except ValueError:
        flash("Type a number for the kilograms.", "error")
    return back_to_farmer()


@app.route("/entry/<int:harvest_id>/request-delete", methods=["POST"])
@login_required
def entry_request_delete(harvest_id):
    try:
        req = get_db().cursor().callfunc("pkg_request.request_delete", int,
                                         [harvest_id, request.form.get("reason", "")])
        flash(f"Delete request {req} sent. Harvest {harvest_id} stays until a supervisor approves.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return back_to_farmer()



# ---------------------------------------------------------------------
# Review & alerts (PKG_REVIEW): the supervisor's desk
# ---------------------------------------------------------------------
@app.route("/review")
@login_required
def review():
    try:
        lists = {
            "pending":  report("pkg_review.pending_harvests"),
            "approved": report("pkg_review.approved_harvests"),
            "locked":   report("pkg_review.locked_harvests"),
            "alerts":   report("pkg_review.open_alerts"),
            "refused":  report("pkg_review.refused_attempts"),
            "reviewed": report("pkg_review.reviewed_alerts"),
            "del_open": report("pkg_request.open_requests"),
            "del_done": report("pkg_request.closed_requests"),
            "notes":    report("pkg_oversight.open_notes"),
            "notes_done": report("pkg_oversight.closed_notes"),
        }
        lists["unlock_open"] = report("pkg_oversight.open_unlock_requests")
        lists["unlock_closed"] = report("pkg_oversight.closed_unlock_requests")
        if session["role"] == "ADMIN":               # the data lock panel
            lists["lock_history"] = report("pkg_oversight.lock_history")
            lists["next_lock"] = get_db().cursor().callfunc("pkg_oversight.next_lock", str)
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")           # e.g. DATA_ENTRY or ANALYST
        return redirect(url_for("home"))
    return render_template("review.html", fmt=fmt, **lists)


# button name -> (package procedure, message)
REVIEW_ACTIONS = {
    "approve":   ("pkg_review.approve_harvest", "approved"),
    "send_back": ("pkg_review.send_back",       "sent back to PENDING"),
}


@app.route("/review/<int:harvest_id>/<action>", methods=["POST"])
@login_required
def review_action(harvest_id, action):
    try:
        if action == "unlock":
            get_db().cursor().callproc("pkg_oversight.reopen",
                                       [harvest_id, request.form.get("reason", "")])
            flash(f"Harvest {harvest_id} reopened. Data entry sees your reason and can fix it.", "info")
        elif action == "reject":
            get_db().cursor().callproc("pkg_review.reject_harvest",
                                       [harvest_id, request.form.get("reason", "")])
            flash(f"Harvest {harvest_id} rejected. Data entry will see your reason and fix it.", "info")
        elif action in REVIEW_ACTIONS:
            procedure, done = REVIEW_ACTIONS[action]
            get_db().cursor().callproc(procedure, [harvest_id])
            flash(f"Harvest {harvest_id} {done}.", "info")
        else:
            flash("Unknown action.", "error")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))


@app.route("/review/alert/<int:alert_id>/<decision>", methods=["POST"])
@login_required
def review_alert(alert_id, decision):
    try:
        get_db().cursor().callproc("pkg_review.review_alert",
                                   [alert_id, decision.upper(), request.form.get("note", "")])
        flash(f"Alert {alert_id} {'accepted' if decision.upper() == 'APPROVED' else 'rejected'}.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))



@app.route("/review/request/<int:request_id>/<decision>", methods=["POST"])
@login_required
def review_request(request_id, decision):
    note = request.form.get("note", "")
    try:
        if decision == "approve":
            get_db().cursor().callproc("pkg_request.approve_request", [request_id, note])
            flash(f"Delete request {request_id} approved. The harvest was deleted.", "info")
        elif decision == "reject":
            get_db().cursor().callproc("pkg_request.reject_request", [request_id, note])
            flash(f"Delete request {request_id} rejected. The harvest stays.", "info")
        else:
            flash("Unknown decision.", "error")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))


# ---------------------------------------------------------------------
# The data lock (read-only mode) and unlock requests (PKG_OVERSIGHT)
# ---------------------------------------------------------------------
@app.route("/lock", methods=["POST"])
@login_required
def lock_data():
    try:
        get_db().cursor().callproc("pkg_oversight.lock_data", ["MANUAL"])
        flash("The data is locked. Checked records can now only be changed through an unlock request.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))


@app.route("/unlock-request", methods=["POST"])
@login_required
def request_unlock():
    """DATA_ENTRY: ask to unlock ONE checked record (chosen with the filters)."""
    try:
        n = get_db().cursor().callfunc("pkg_oversight.request_unlock", int, [
            int(request.form.get("harvest_id") or 0), request.form.get("reason", "")])
        flash(f"Unlock request {n} sent to your supervisor.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("entry"))


@app.route("/unlock-request/<int:request_id>/<decision>", methods=["POST"])
@login_required
def decide_unlock(request_id, decision):
    """SUPERVISOR: forward / reject. ADMIN: approve (unlock that record) / reject."""
    note = request.form.get("note", "") or None
    decision = decision.upper()
    try:
        if session.get("role") == "SUPERVISOR":
            get_db().cursor().callproc("pkg_oversight.supervisor_decide", [request_id, decision, note])
            flash("Request forwarded to the administrator." if decision == "FORWARD"
                  else "Request rejected. Data entry sees your reason.", "info")
        else:
            get_db().cursor().callproc("pkg_oversight.admin_decide", [request_id, decision, note])
            flash("Request approved: that record can be changed once." if decision == "APPROVE"
                  else "Request rejected. Data entry and the supervisor see your reason.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))


@app.route("/review/<int:harvest_id>/note", methods=["POST"])
@login_required
def review_add_note(harvest_id):
    try:
        note = get_db().cursor().callfunc("pkg_oversight.add_note", int, [
            harvest_id, request.form.get("advice", ""), request.form.get("message", "")])
        flash(f"Harvest {harvest_id} sent back to the supervisor (note {note}).", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))


@app.route("/review/note/<int:note_id>/<decision>", methods=["POST"])
@login_required
def review_note(note_id, decision):
    answer = request.form.get("answer", "")
    try:
        if decision == "follow":
            get_db().cursor().callproc("pkg_oversight.follow_note", [note_id, answer or None])
            flash(f"Note {note_id}: sent to data entry. It comes back to you once they fix it.", "info")
        elif decision == "decline":
            get_db().cursor().callproc("pkg_oversight.decline_note", [note_id, answer])
            flash(f"Note {note_id}: kept as correct. The admin sees your reason.", "info")
        else:
            flash("Unknown decision.", "error")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("review"))


# ---------------------------------------------------------------------
# History (PKG_ADMIN): who did what, with which role, and when
# ---------------------------------------------------------------------
@app.route("/history")
@login_required
def history():
    f = {
        "user":   request.args.get("user") or None,
        "action": request.args.get("action") or None,
        "table":  request.args.get("table") or None,
        "days":   int(request.args.get("days") or 7),
    }
    try:
        rows = report("pkg_admin.history", f["user"], f["action"], f["table"], f["days"])
        summary = report("pkg_admin.history_summary", f["days"])
        users = [u["USERNAME"] for u in report("pkg_admin.usernames")]
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
        return redirect(url_for("home"))
    return render_template("history.html", rows=rows, summary=summary, users=users, f=f)


# ---------------------------------------------------------------------
# Users (PKG_ADMIN to read, PKG_SECURITY to change) - ADMIN only
# ---------------------------------------------------------------------
@app.route("/users")
@login_required
def users():
    try:
        accounts = report("pkg_admin.user_list")
        roles = report("pkg_admin.role_list")
        districts = report("pkg_harvest.district_list")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
        return redirect(url_for("home"))
    return render_template("users.html", accounts=accounts, roles=roles, districts=districts)


@app.route("/users/create", methods=["POST"])
@login_required
def users_create():
    try:
        district = request.form.get("district_id")
        get_db().cursor().callproc("pkg_security.create_user", [
            request.form["username"], request.form["full_name"], request.form["password"],
            request.form["role"], int(district) if district else None,
        ])
        flash(f"User {request.form['username']} created.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("users"))


@app.route("/users/<username>/active/<flag>", methods=["POST"])
@login_required
def users_active(username, flag):
    try:
        get_db().cursor().callproc("pkg_security.set_active", [username, flag.upper()])
        flash(f"User {username} {'activated' if flag.upper() == 'Y' else 'deactivated'}.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("users"))


@app.route("/users/<username>/password", methods=["POST"])
@login_required
def users_password(username):
    try:
        get_db().cursor().callproc("pkg_security.change_password",
                                   [username, request.form.get("password", "")])
        flash(f"Password of {username} changed.", "info")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    return redirect(url_for("users"))



if __name__ == "__main__":
    app.run(debug=True)