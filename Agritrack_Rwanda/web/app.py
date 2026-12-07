"""
AgriTrack Rwanda - web/app.py
The website. Step 1: login, logout and the home page.

How a request works:
  browser -> Flask (this file) -> AGRITRACK_WEB -> PL/SQL packages -> tables
The browser only keeps a signed cookie with the user's id. On every page
the id is handed to pkg_security.set_user, which checks again that the
user still exists and is active.

Run:  python app.py   then open http://127.0.0.1:5000
"""
import os
import secrets
from functools import wraps

import oracledb
from dotenv import load_dotenv
from datetime import date

from flask import Flask, flash, redirect, render_template, request, session, url_for

from ai import ask_gemini, build_facts
from db import close_db, get_db, oracle_message, report

load_dotenv()

app = Flask(__name__)
# signs the login cookie so nobody can fake it; set FLASK_SECRET in .env
app.secret_key = os.getenv("FLASK_SECRET") or secrets.token_hex(32)
app.teardown_appcontext(close_db)

# which menu items each role sees (the database checks again anyway)
# (title, roles, page) - page None = not built yet
MENU = [
    ("Data entry",       "DATA_ENTRY,ADMIN",                    "entry"),
    ("Review & alerts",  "SUPERVISOR,ADMIN",                    "review"),
    ("Reports & graphs", "ANALYST,SUPERVISOR,ADMIN,DATA_ENTRY", "reports"),
    ("Prediction",       "ANALYST,SUPERVISOR,ADMIN",            "prediction"),
    ("Ask the AI",       "ANALYST,SUPERVISOR,ADMIN,DATA_ENTRY", "ask"),
    ("History",          "SUPERVISOR,ADMIN",                    "history"),
    ("Users",            "ADMIN",                               "users"),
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


@app.route("/", methods=["GET"])
def index():
    return redirect(url_for("home") if "user_id" in session else url_for("login"))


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
    return redirect(url_for("login"))


@app.route("/home")
@login_required
def home():
    role = session["role"]
    menu = [(name, page) for name, roles, page in MENU if role in roles.split(",")]
    return render_template("home.html", menu=menu)


def fmt(number):
    """12345.6 -> '12,346'"""
    return f"{number:,.0f}" if number is not None else "-"


@app.route("/reports")
@login_required
def reports():
    try:
        data = {
            "summary":   report("pkg_reports.summary")[0],
            "crops":     report("pkg_reports.top_crops"),
            "districts": report("pkg_reports.harvest_by_district"),
            "uses":      report("pkg_reports.harvest_use_shares"),
            "losses":    report("pkg_reports.loss_by_crop"),
            "sexes":     report("pkg_reports.farmers_by_sex"),
            "animals":   report("pkg_reports.livestock_by_species"),
            "milk":      report("pkg_reports.milk_by_month"),
        }
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
        return redirect(url_for("home"))

    # insights: the main lesson of each graph, in plain words
    crops, districts, uses = data["crops"], data["districts"], data["uses"]
    losses, sexes, milk = data["losses"], data["sexes"], data["milk"]
    top2 = crops[0]["TONNES"] + crops[1]["TONNES"]
    all_crops = data["summary"]["HARVEST_TONNES"] or 1
    insights = {
        "crops": f"{crops[0]['CROP_NAME']} and {crops[1]['CROP_NAME']} make up "
                 f"{top2 / all_crops * 100:.0f}% of all the harvest recorded.",
        "districts": f"{districts[0]['DISTRICT_NAME']} ({districts[0]['PROVINCE_NAME']}) harvested the most: "
                     f"{fmt(districts[0]['TONNES'])} tonnes. The top 5 districts are mostly in the "
                     f"{max(set(d['PROVINCE_NAME'] for d in districts[:5]), key=[d['PROVINCE_NAME'] for d in districts[:5]].count)} province.",
        "uses": f"The largest share of the harvest is '{uses[0]['USE_NAME'].lower()}' ({uses[0]['PCT']}%). "
                f"About {next((u['PCT'] for u in uses if u['USE_NAME'] == 'Lost'), 0)}% is lost.",
        "losses": f"{losses[0]['CROP_NAME']} loses the most: {losses[0]['LOSS_PCT']}% of its harvest."
                  if losses else "No losses recorded.",
        "sexes": " ".join(f"{s['SEX']}: {fmt(s['FARMERS'])} farmers, average harvest {fmt(s['AVG_HARVEST_KG'])} kg, "
                          f"{s['SOLD_PCT']}% sold." for s in sexes),
        "milk": (f"Milk was highest in {max(milk, key=lambda m: m['LITRES'])['MONTH_LABEL']} and lowest in "
                 f"{min(milk, key=lambda m: m['LITRES'])['MONTH_LABEL']}.") if milk else "No milk recorded.",
    }
    return render_template("reports.html", d=data, insights=insights, fmt=fmt)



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
    crops, districts, my_farmers, pending, rejected = [], [], [], [], []
    farmer = plots = harvests = None
    try:
        crops = report("pkg_harvest.crop_list")
        districts = report("pkg_harvest.district_list")
        my_farmers = report("pkg_harvest.my_farmers")
        pending = report("pkg_harvest.pending_harvests")
        rejected = report("pkg_harvest.rejected_harvests")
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
                           farmer=farmer, plots=plots, harvests=harvests, fmt=fmt,
                           segment=segment, farmer_no=farmer_no, today=date.today().isoformat())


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
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
    except ValueError:
        flash("Type a number for the kilograms.", "error")
    return back_to_farmer()


@app.route("/entry/<int:harvest_id>/delete", methods=["POST"])
@login_required
def entry_delete(harvest_id):
    try:
        get_db().cursor().callproc("pkg_harvest.delete_harvest", [harvest_id])
        flash(f"Harvest {harvest_id} deleted.", "info")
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
        }
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")           # e.g. DATA_ENTRY or ANALYST
        return redirect(url_for("home"))
    return render_template("review.html", fmt=fmt, **lists)


# button name -> (package procedure, message)
REVIEW_ACTIONS = {
    "approve":   ("pkg_review.approve_harvest", "approved"),
    "lock":      ("pkg_review.lock_harvest",    "locked"),
    "send_back": ("pkg_review.send_back",       "sent back to PENDING"),
}


@app.route("/review/<int:harvest_id>/<action>", methods=["POST"])
@login_required
def review_action(harvest_id, action):
    try:
        if action == "unlock":
            get_db().cursor().callproc("pkg_review.unlock_harvest",
                                       [harvest_id, request.form.get("reason", "")])
            flash(f"Harvest {harvest_id} unlocked. Your reason is saved in the history.", "info")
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



# ---------------------------------------------------------------------
# Prediction (PKG_FORECAST)
# ---------------------------------------------------------------------
@app.route("/prediction")
@login_required
def prediction():
    months = int(request.args.get("months") or 6)
    est_in = {k: request.args.get(k, "") for k in ("district", "crop", "area")}
    estimate = None
    try:
        milk = report("pkg_forecast.milk_forecast", months)
        crops = report("pkg_harvest.crop_list")
        districts = report("pkg_harvest.district_list")
    except oracledb.DatabaseError as e:
        flash(oracle_message(e), "error")
        return redirect(url_for("home"))

    if all(est_in.values()):
        try:
            estimate = report("pkg_forecast.harvest_estimate", int(est_in["district"]),
                              int(est_in["crop"]), float(est_in["area"]))[0]
            if not estimate["HARVESTS"]:
                flash("No checked harvests of this crop yet, so no estimate can be made.", "error")
                estimate = None
        except oracledb.DatabaseError as e:
            flash(oracle_message(e), "error")
        except ValueError:
            flash("Type the area as a number of square metres.", "error")

    # the lesson of the milk forecast, in plain words
    actual = [m for m in milk if m["KIND"] == "ACTUAL"]
    future = [m for m in milk if m["KIND"] == "FORECAST"]
    slope, r2 = milk[0]["LITRES_PER_MONTH"], milk[0]["R2"]
    trust = "a good fit" if r2 >= 0.7 else "a rough guide only" if r2 >= 0.3 else "a weak guide: milk changes a lot from month to month"
    milk_insight = (
        f"Milk {'goes up' if slope > 0 else 'goes down'} by about {fmt(abs(slope))} litres per month. "
        f"Expected in {future[0]['MONTH_LABEL']}: {fmt(future[0]['LITRES'])} litres; "
        f"in {future[-1]['MONTH_LABEL']}: {fmt(future[-1]['LITRES'])} litres. "
        f"The straight line explains {r2 * 100:.0f}% of the ups and downs (R\u00b2 = {r2}), so it is {trust}."
    ) if actual and future else "Not enough milk data for a forecast."
    return render_template("prediction.html", milk=milk, future=future, months=months,
                           milk_insight=milk_insight, crops=crops, districts=districts,
                           est_in=est_in, estimate=estimate, fmt=fmt)



# ---------------------------------------------------------------------
# Ask the AI: facts from Oracle -> Gemini -> plain answer -> AI_QUERY_LOG
# ---------------------------------------------------------------------
SUGGESTED = [
    "Which crop do farmers harvest the most?",
    "Which district produced the most, and how much?",
    "How much of the harvest is lost, and for which crops?",
    "Do women farmers sell less of their harvest than men?",
    "How much milk can we expect in the coming months?",
    "Ni ikihe gihingwa cyeze cyane?",
]


@app.route("/ask", methods=["GET", "POST"])
@login_required
def ask():
    question = answer = None
    if request.method == "POST":
        question = request.form.get("question", "").strip()
        if not question:
            flash("Type a question first.", "error")
        else:
            try:
                facts, sources = build_facts(report, session["role"])
                answer = ask_gemini(question, facts)
                get_db().cursor().callfunc("pkg_ai.log_question", int,
                                           [question, answer, ",".join(sources)])
            except oracledb.DatabaseError as e:
                flash(oracle_message(e), "error")
            except Exception as e:          # no key, no internet, wrong model name ...
                flash(f"The AI could not answer: {e}", "error")
                answer = None
    try:
        history = report("pkg_ai.my_questions")
    except oracledb.DatabaseError:
        history = []
    return render_template("ask.html", question=question, answer=answer,
                           history=history, suggested=SUGGESTED)


if __name__ == "__main__":
    app.run(debug=True)