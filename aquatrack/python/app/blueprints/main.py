"""Authentication, dashboard, and water-point catalog routes."""

from __future__ import annotations

import secrets
from typing import Any

from flask import Blueprint, flash, redirect, render_template, request, session, url_for

from python.app.blueprints import login_required, svc
from python.app.services import AquaTrackError


main_bp = Blueprint("main", __name__)


@main_bp.route("/")
def index() -> Any:
    if session.get("user"):
        return redirect(url_for("main.dashboard"))
    return redirect(url_for("main.login"))


@main_bp.route("/login", methods=["GET", "POST"])
def login() -> Any:
    try:
        demo_accounts = svc().list_demo_accounts()
    except Exception:
        demo_accounts = []

    if request.method == "POST":
        email = (request.form.get("email") or "").strip()
        password = request.form.get("password") or ""
        if not email or not password:
            flash("Please select an account or enter your email and password.", "danger")
            return render_template("login.html", demo_accounts=demo_accounts), 400
        try:
            user = svc().authenticate_user(email=email, password=password)
        except AquaTrackError as exc:
            flash(str(exc), "danger")
            return render_template("login.html", demo_accounts=demo_accounts), 401
        except Exception:
            flash("Unable to verify credentials right now. Check database connectivity.", "danger")
            return render_template("login.html", demo_accounts=demo_accounts), 500

        session.clear()
        session["user"] = user
        session["sid"] = secrets.token_hex(8)
        flash(f"Signed in as {user['full_name']} ({user['role_code']}).", "success")
        return redirect(url_for("main.dashboard"))

    return render_template("login.html", demo_accounts=demo_accounts)


@main_bp.route("/logout", methods=["POST"])
def logout() -> Any:
    session.clear()
    flash("You have been signed out.", "info")
    return redirect(url_for("main.login"))


@main_bp.route("/dashboard")
@login_required
def dashboard() -> Any:
    try:
        data = svc().get_dashboard_data()
    except AquaTrackError as exc:
        flash(str(exc), "danger")
        data = {
            "total_points": 0,
            "non_functional_rate_pct": 0.0,
            "open_requests": 0,
            "unresolved_alerts": 0,
            "status_counts": {"FUNCTIONAL": 0, "PARTIAL": 0, "NON_FUNCTIONAL": 0, "UNKNOWN": 0},
            "top_districts": [],
            "top_risk_points": [],
            "origin_counts": [],
        }
    return render_template("dashboard.html", data=data)


@main_bp.route("/points", methods=["GET", "POST"])
@login_required
def points() -> Any:
    user = session["user"]
    if request.method == "POST":
        try:
            district_id = int(request.form.get("district_id") or 0)
            type_id = int(request.form.get("type_id") or 0)
            install_year = int(request.form.get("install_year") or 0)
            latitude = float(request.form.get("latitude") or 0)
            longitude = float(request.form.get("longitude") or 0)
            point_name = (request.form.get("point_name") or "").strip()
            new_id = svc().register_point(
                user_id=user["user_id"],
                district_id=district_id,
                type_id=type_id,
                point_name=point_name,
                install_year=install_year,
                latitude=latitude,
                longitude=longitude,
            )
            flash(f"Water point #{new_id} registered (data_origin=APP_SUBMISSION).", "success")
            return redirect(url_for("main.point_detail", point_id=new_id))
        except ValueError:
            flash("Please provide numeric coordinates and a valid install year.", "danger")
        except AquaTrackError as exc:
            flash(str(exc), "danger")

    q = request.args.get("q", "")
    district = request.args.get("district", "")
    source_type = request.args.get("source_type", "")
    status = request.args.get("status", "")
    origin = request.args.get("origin", "")
    try:
        page = max(int(request.args.get("page", "1")), 1)
    except ValueError:
        page = 1

    options = svc().list_filter_options()
    result = svc().list_points(
        q=q,
        district=district,
        source_type=source_type,
        status=status,
        origin=origin,
        page=page,
    )
    return render_template(
        "points.html",
        result=result,
        options=options,
        filters={"q": q, "district": district, "source_type": source_type, "status": status, "origin": origin},
    )


@main_bp.route("/points/<int:point_id>", methods=["GET", "POST"])
@login_required
def point_detail(point_id: int) -> Any:
    user = session["user"]
    if request.method == "POST":
        action = request.form.get("action")
        try:
            if action == "override_status":
                status_code = request.form.get("status_code", "")
                reason = request.form.get("reason", "")
                svc().set_reported_status(user["user_id"], point_id, status_code, reason)
                flash("Reported status updated and audited.", "success")
            elif action == "resolve_alert":
                alert_id = int(request.form.get("alert_id") or 0)
                svc().resolve_alert(user["user_id"], alert_id)
                flash(f"Alert #{alert_id} marked resolved.", "success")
        except (ValueError, AquaTrackError) as exc:
            flash(str(exc), "danger")
        return redirect(url_for("main.point_detail", point_id=point_id))

    detail = svc().get_point_detail(point_id)
    if detail is None:
        flash("That water point does not exist.", "danger")
        return redirect(url_for("main.points")), 404
    return render_template("point_detail.html", detail=detail)
