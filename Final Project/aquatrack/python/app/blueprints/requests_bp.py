"""Citizen request submission and technician board routes."""

from __future__ import annotations

from typing import Any

from flask import Blueprint, flash, redirect, render_template, request, session, url_for

from python.app.blueprints import login_required, svc
from python.app.services import AquaTrackError


requests_bp = Blueprint("requests_bp", __name__)


@requests_bp.route("/requests/new", methods=["GET", "POST"])
@login_required
def new_request() -> Any:
    user = session["user"]
    if request.method == "POST":
        try:
            point_id = int(request.form.get("point_id") or 0)
            description = (request.form.get("description") or "").strip()
            req_id = svc().open_request(user["user_id"], point_id, description)
            flash(f"Maintenance request #{req_id} opened. Trigger updated point status and alert.", "success")
            return redirect(url_for("main.point_detail", point_id=point_id))
        except ValueError:
            flash("Please select a valid water point ID.", "danger")
        except AquaTrackError as exc:
            flash(str(exc), "danger")

    selected_point_id = request.args.get("point_id", type=int)
    points_list = svc().list_points_for_request_form(
        district_id=user.get("district_id"),
        selected_point_id=selected_point_id,
    )
    return render_template("request_new.html", points_list=points_list, selected_point_id=selected_point_id)


@requests_bp.route("/requests", methods=["GET", "POST"])
@login_required
def requests_board() -> Any:
    user = session["user"]
    if request.method == "POST":
        action = request.form.get("action")
        try:
            req_id = int(request.form.get("request_id") or 0)
            if action == "assign":
                tech_id = int(request.form.get("technician_id") or 0)
                svc().assign_technician(user["user_id"], req_id, tech_id)
                flash(f"Request #{req_id} assigned.", "success")
            elif action == "close":
                note = request.form.get("closing_note") or ""
                svc().close_request(user["user_id"], req_id, note)
                flash(f"Request #{req_id} closed and point status restored if no other open request exists.", "success")
        except ValueError:
            flash("Invalid request or technician selection.", "danger")
        except AquaTrackError as exc:
            flash(str(exc), "danger")
        return redirect(url_for("requests_bp.requests_board"))

    board = svc().list_requests_board(user["role_code"], user.get("district_id"))
    return render_template("requests_board.html", board=board)
