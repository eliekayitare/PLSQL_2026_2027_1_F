"""Admin routes for user activation, audit log inspection, and load reconciliation."""

from __future__ import annotations

from typing import Any

from flask import Blueprint, flash, redirect, render_template, request, session, url_for

from python.app.blueprints import role_required, svc
from python.app.services import AquaTrackError


admin_bp = Blueprint("admin", __name__, url_prefix="/admin")


@admin_bp.route("/users", methods=["GET", "POST"])
@role_required("ADMIN")
def users() -> Any:
    user = session["user"]
    if request.method == "POST":
        try:
            target_id = int(request.form.get("user_id") or 0)
            new_flag = request.form.get("is_active", "Y")
            svc().set_user_active(user["user_id"], target_id, new_flag)
            flash(f"Updated account #{target_id} status to {new_flag}.", "success")
        except (ValueError, AquaTrackError) as exc:
            flash(str(exc), "danger")
        return redirect(url_for("admin.users"))

    users_list = svc().list_users()
    return render_template("admin_users.html", users_list=users_list)


@admin_bp.route("/audit")
@role_required("ADMIN")
def audit() -> Any:
    table_name = request.args.get("table_name", "")
    app_user = request.args.get("app_user", "")
    rows = svc().list_audit_log(table_name=table_name, app_user=app_user)
    return render_template("admin_audit.html", rows=rows, table_name=table_name, app_user=app_user)


@admin_bp.route("/load")
@role_required("ADMIN")
def load_report() -> Any:
    reason_filter = request.args.get("reason_code", "")
    report = svc().get_load_report(reason_filter=reason_filter)
    return render_template("admin_load.html", report=report, reason_filter=reason_filter)
