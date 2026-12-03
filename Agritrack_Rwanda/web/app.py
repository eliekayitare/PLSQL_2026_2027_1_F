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
from flask import Flask, flash, redirect, render_template, request, session, url_for

from db import close_db, get_db, oracle_message, report

load_dotenv()

app = Flask(__name__)
# signs the login cookie so nobody can fake it; set FLASK_SECRET in .env
app.secret_key = os.getenv("FLASK_SECRET") or secrets.token_hex(32)
app.teardown_appcontext(close_db)

# which menu items each role sees (the database checks again anyway)
# (title, roles, page) - page None = not built yet
MENU = [
    ("Data entry",       "DATA_ENTRY,ADMIN",                    None),
    ("Review & alerts",  "SUPERVISOR,ADMIN",                    None),
    ("Reports & graphs", "ANALYST,SUPERVISOR,ADMIN,DATA_ENTRY", "reports"),
    ("Prediction",       "ANALYST,SUPERVISOR,ADMIN",            None),
    ("Ask the AI",       "ANALYST,SUPERVISOR,ADMIN,DATA_ENTRY", None),
    ("History",          "SUPERVISOR,ADMIN",                    None),
    ("Users",            "ADMIN",                               None),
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


if __name__ == "__main__":
    app.run(debug=True)