"""Registers every module page on the shared blueprint, plus the admin DB status page."""
from flask import render_template

import db
from auth.decorators import login_required, role_required
from auth.roles import ADMIN
from modules.bp import modules_bp

# importing the files registers their routes
from modules import (m_actions, m_analytics, m_ask, m_audit, m_establishments, m_findings, m_followups,  # noqa: F401,E402
                     m_inspections, m_notifications, m_prediction, m_risk, m_schedules, m_users)


@modules_bp.route("/admin/db-status")
@login_required
@role_required(ADMIN)
def db_status():
    ok, msg = db.test_connection()  # read-only: SELECT 1 FROM DUAL
    return render_template("db_status.html", ok=ok, msg=msg, active="")
