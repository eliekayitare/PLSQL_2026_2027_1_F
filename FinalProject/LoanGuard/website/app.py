
from flask import (
    Flask, render_template, redirect, url_for,
    request, session, flash
)

from services.decision_service import (
    evaluate_loan,
    get_decision_stats,
    get_decision_history
)
from services.loan_service import search_loans, get_loan
from config import Config
from auth import authenticate, logout_user, get_authenticated_connection


app = Flask(__name__)
app.config.from_object(Config)

if not app.config.get("SECRET_KEY"):
    raise RuntimeError("FLASK_SECRET_KEY is not configured.")


@app.before_request
def protect_application():
    public_endpoints = {"index", "login", "static"}

    if request.endpoint in public_endpoints:
        return

    if not session.get("oracle_token"):
        return redirect(url_for("login"))

    if get_authenticated_connection() is None:
        logout_user()
        flash("Your session has expired. Please sign in again.", "warning")
        return redirect(url_for("login"))


@app.route("/")
def index():
    return redirect(url_for("login"))


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form.get("username", "").strip()
        password = request.form.get("password", "")

        if not username or not password:
            flash("Please enter your username and password.", "warning")
            return render_template("login.html")

        success, message = authenticate(username, password)

        if success:
            flash("Welcome to LoanGuard.", "success")
            return redirect(url_for("dashboard"))

        flash(message, "danger")

    return render_template("login.html")


@app.route("/logout", methods=["POST"])
def logout():
    logout_user()
    flash("You have been logged out successfully.", "success")
    return redirect(url_for("login"))


@app.route("/dashboard")
def dashboard():
    dashboard_data = {
        "total_loans": "1,675,864",
        "current_loans": "822,636",
        "fully_paid": "644,307",
        "charged_off": "178,785",
        "review_required": "3,676",
        "approval_rate": "49.09%",
        "charged_off_rate": "10.67%",
        "grade_labels": ["A", "B", "C", "D", "E", "F", "G"],
        "grade_rates": [2.76, 7.08, 11.95, 17.23, 25.12, 34.61, 37.31],
        "status_labels": [
            "Current", "Fully Paid", "Charged Off",
            "Late", "Grace Period", "Default"
        ],
        "status_values": [822636, 644307, 178785, 22314, 7793, 29]
    }

    return render_template("dashboard.html", data=dashboard_data)


@app.route("/loans")
def loans():
    loan_id_input = request.args.get("loan_id", "").strip()
    records = []

    try:
        if loan_id_input:
            if not loan_id_input.isdigit() or int(loan_id_input) <= 0:
                flash("Enter a valid positive Loan ID.", "warning")
            else:
                records = search_loans(int(loan_id_input))
                if not records:
                    flash("No loan record was found for that ID.", "info")
        else:
            records = search_loans()

    except Exception:
        app.logger.exception("Loan search failed")
        flash("Unable to retrieve loan records from Oracle.", "danger")

    return render_template(
        "loans.html",
        loans=records,
        search_loan_id=loan_id_input
    )


@app.route("/loans/details")
def loan_details():
    loan_id_input = request.args.get("loan_id", "").strip()
    loan = None

    if not loan_id_input.isdigit() or int(loan_id_input) <= 0:
        flash("Select a valid Loan ID to view its details.", "warning")
        return redirect(url_for("loans"))

    try:
        loan = get_loan(int(loan_id_input))

        if loan is None:
            flash("The requested loan record was not found.", "info")
            return redirect(url_for("loans"))

    except Exception:
        app.logger.exception("Loan details retrieval failed")
        flash("Unable to retrieve the loan details from Oracle.", "danger")
        return redirect(url_for("loans"))

    return render_template("loan_details.html", loan=loan)



@app.route("/decisions", methods=["GET", "POST"])
def decisions():
    result = None
    stats = {
        "total_decisions": 0,
        "approved_count": 0,
        "rejected_count": 0,
        "manual_review_count": 0
    }
    history = []

    if request.method == "POST":
        loan_id_input = request.form.get("loan_id", "").strip()

        if not loan_id_input.isdigit() or int(loan_id_input) <= 0:
            flash("Enter a valid positive Loan ID.", "warning")
        else:
            try:
                result = evaluate_loan(int(loan_id_input))

                app.logger.info(
                    "Loan decision executed for Loan ID %s: %s",
                    loan_id_input,
                    result["decision_status"]
                )

            except Exception:
                app.logger.exception("Loan decision execution failed")
                flash(
                    "Unable to execute the loan decision. "
                    "Check the application server logs.",
                    "danger"
                )

    try:
        stats = get_decision_stats()
        history = get_decision_history()

    except Exception:
        app.logger.exception("Unable to retrieve decision reports")
        flash(
            "Unable to load decision statistics or history.",
            "danger"
        )

    return render_template(
        "decisions.html",
        result=result,
        stats=stats,
        history=history
    )



@app.route("/predictions")
def predictions():
    return render_template("predictions.html")


@app.route("/analytics")
def analytics():
    return render_template("analytics.html")


@app.route("/ai-assistant")
def ai_assistant():
    return render_template("ai_assistant.html")


@app.route("/users")
def users():
    return render_template("users.html")


@app.route("/audit")
def audit():
    return render_template("audit.html")


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=5000, debug=True)
