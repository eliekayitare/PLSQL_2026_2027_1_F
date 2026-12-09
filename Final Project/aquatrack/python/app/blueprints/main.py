"""Authentication, dashboard, and water-point catalog routes."""

from __future__ import annotations

import csv
import io
import secrets
from typing import Any

from flask import Blueprint, Response, flash, jsonify, redirect, render_template, request, session, url_for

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
    if request.method == "POST":
        email = (request.form.get("email") or "").strip()
        password = request.form.get("password") or ""
        if not email or not password:
            flash("Please enter your email address and password.", "danger")
            return render_template("login.html"), 400
        try:
            user = svc().authenticate_user(email=email, password=password)
        except AquaTrackError as exc:
            flash(str(exc), "danger")
            return render_template("login.html"), 401
        except Exception:
            flash("Unable to verify credentials right now. Please check database connectivity.", "danger")
            return render_template("login.html"), 500

        session.clear()
        session["user"] = user
        session["sid"] = secrets.token_hex(8)
        flash(f"Signed in as {user['full_name']}.", "success")
        return redirect(url_for("main.dashboard"))

    return render_template("login.html")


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
            "verified_row_count": 0,
            "last_refresh": None,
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
            flash(f"Water point #{new_id} registered.", "success")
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


@main_bp.route("/repair-priority")
@login_required
def repair_priority() -> Any:
    district = request.args.get("district", "")
    source_type = request.args.get("source_type", "")
    try:
        page = max(int(request.args.get("page", "1")), 1)
    except ValueError:
        page = 1

    options = svc().list_filter_options()
    result = svc().get_repair_priority(
        district=district,
        source_type=source_type,
        page=page,
        paginate=True,
    )
    return render_template(
        "repair_priority.html",
        result=result,
        options=options,
        filters={"district": district, "source_type": source_type},
    )


@main_bp.route("/repair-priority/export.csv")
@login_required
def export_repair_priority_csv() -> Any:
    district = request.args.get("district", "")
    source_type = request.args.get("source_type", "")
    result = svc().get_repair_priority(
        district=district,
        source_type=source_type,
        paginate=False,
    )

    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        [
            "Priority Rank",
            "Point ID",
            "WPdx Code",
            "Water Point Name",
            "District",
            "Province",
            "Source Type",
            "Status",
            "Open Request Status",
            "Days Open",
            "Predicted Risk",
            "Install Year",
            "Latitude",
            "Longitude",
            "Data Source",
        ]
    )
    for idx, row in enumerate(result.get("rows", []), start=1):
        origin_label = "WPdx Rwanda Dataset" if row.get("data_origin") == "WPDX_IMPORT" else "App Submission"
        risk_val = f"{float(row['risk_score']):.4f}" if row.get("risk_score") is not None else "Unknown"
        days_val = f"{float(row['days_open']):.1f}" if row.get("days_open") is not None else "0.0"
        writer.writerow(
            [
                idx,
                row.get("point_id"),
                row.get("source_code") or "Unknown",
                row.get("point_name") or "Unknown",
                row.get("district_name") or "Unknown",
                row.get("province_name") or "Unknown",
                row.get("source_type_label") or "Unknown",
                row.get("effective_status") or "UNKNOWN",
                row.get("open_request_status") or "None",
                days_val,
                risk_val,
                row.get("install_year") or "Unknown",
                row.get("latitude") if row.get("latitude") is not None else "Unknown",
                row.get("longitude") if row.get("longitude") is not None else "Unknown",
                origin_label,
            ]
        )

    return Response(
        buf.getvalue(),
        mimetype="text/csv; charset=utf-8",
        headers={"Content-Disposition": 'attachment; filename="aquatrack_repair_priority.csv"'},
    )


@main_bp.route("/map")
@login_required
def map_view() -> Any:
    district = request.args.get("district", "")
    source_type = request.args.get("source_type", "")
    status = request.args.get("status", "")
    options = svc().list_filter_options()
    return render_template(
        "map.html",
        options=options,
        filters={"district": district, "source_type": source_type, "status": status},
    )


@main_bp.route("/api/map-points")
@login_required
def map_points_api() -> Any:
    district = request.args.get("district", "")
    source_type = request.args.get("source_type", "")
    status = request.args.get("status", "")
    try:
        points_data = svc().get_map_points(district=district, source_type=source_type, status=status)
    except Exception:
        return jsonify({"error": "Unable to load map water points right now. Please try again."}), 500
    return jsonify({"points": points_data, "total": len(points_data)})
