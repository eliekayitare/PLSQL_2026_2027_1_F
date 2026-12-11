"""Live dashboard (Oracle data only). Same data for every role; access requires login."""
from flask import Blueprint, current_app, flash, g, redirect, render_template, url_for

from auth.decorators import login_required
from modules.registry import nav_for_role
from dashboard import service

dashboard_bp = Blueprint("dashboard", __name__)


def _get(force):
    c = current_app.config
    return service.get_dashboard(
        g.user["username"], c["DASHBOARD_CACHE_SECONDS"], c["REFRESH_MIN_INTERVAL_SECONDS"],
        c["EXPECTED_CENSUS_RECORDS"], force=force)


@dashboard_bp.route("/")
@login_required
def index():
    view, meta = _get(False)
    allowed = {m["slug"] for m in nav_for_role(g.user["role_key"])}
    return render_template("dashboard.html", v=view, meta=meta, allowed=allowed, active="dashboard")


@dashboard_bp.route("/dashboard/refresh", methods=["POST"])
@login_required
def refresh():
    _, meta = _get(True)
    if meta["throttled"]:
        flash(f"Data was refreshed {meta['age_seconds']} s ago; please wait {meta['min_interval']} s between refreshes.", "info")
    else:
        flash("Dashboard refreshed from Oracle.", "success")
    return redirect(url_for("dashboard.index"))
