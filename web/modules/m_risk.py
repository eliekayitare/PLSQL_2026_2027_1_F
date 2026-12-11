"""F. Risk assessments. Calculation = the EXISTING Oracle procedure CALCULATE_INSPECTION_RISK (rule-based formula,
NOT machine learning). Oracle itself restricts it to DATA ANALYST users; the app enforces the same rule first.
RISK_ASSESSMENTS has no audit trigger, so each calculation is also logged by the application."""
import re

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth.roles import ADMIN, ANALYST, SUPERVISOR
from core import audit
from core.paging import Pager, page_from
from core.perms import can
from dashboard.view import RISK_WEIGHTS, risk_breakdown
from modules.bp import modules_bp
from modules.common import access, args_clean, fmt_ts, n, touch

VIEWERS = (ADMIN, SUPERVISOR, ANALYST)
LEVELS = ("LOW", "MEDIUM", "HIGH", "CRITICAL")

_LATEST = """
WITH latest AS (
  SELECT r.*, ROW_NUMBER() OVER (PARTITION BY r.inspection_id ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC) AS rn
  FROM risk_assessments r)"""
_COUNT = _LATEST + " SELECT COUNT(*) AS total_n FROM latest l WHERE l.rn = 1"
_LIST = _LATEST + """
SELECT l.assessment_id, l.inspection_id, i.establishment_id, e.district_code, l.risk_score, l.risk_level, l.assessment_method,
       l.assessed_at, u.full_name AS assessed_by_name,
       (SELECT COUNT(*) FROM risk_assessments h WHERE h.inspection_id = l.inspection_id) AS history_n
FROM latest l
JOIN inspections i ON i.inspection_id = l.inspection_id
LEFT JOIN app_users u ON u.user_id = l.assessed_by
LEFT JOIN establishments x ON x.establishment_id = i.establishment_id
LEFT JOIN establishments_clean e ON e.source_record_id = x.source_record_id
WHERE l.rn = 1"""
_LIST_ORDER = " ORDER BY l.risk_score DESC, l.inspection_id OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY"
_HISTORY = """
SELECT r.assessment_id, r.risk_score, r.risk_level, r.assessment_method, r.risk_explanation, r.assessed_at, u.full_name AS assessed_by_name
FROM risk_assessments r LEFT JOIN app_users u ON u.user_id = r.assessed_by
WHERE r.inspection_id = :iid ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC"""
_INSPECTION = """
SELECT i.inspection_id, i.establishment_id, i.inspection_status, i.inspection_type FROM inspections i WHERE i.inspection_id = :iid"""
_UNASSESSED = """
SELECT i.inspection_id, i.establishment_id, i.inspection_status, i.scheduled_date FROM inspections i
WHERE i.inspection_status <> 'CANCELLED' AND NOT EXISTS (SELECT 1 FROM risk_assessments r WHERE r.inspection_id = i.inspection_id)
ORDER BY i.inspection_id DESC FETCH FIRST 10 ROWS ONLY"""
_NEWEST = """
SELECT r.assessment_id FROM risk_assessments r WHERE r.inspection_id = :iid
ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC FETCH FIRST 1 ROWS ONLY"""

CATALOG = {"risk_count": _COUNT, "risk_list": _LIST + " AND l.risk_level = :risk_lvl" + _LIST_ORDER, "risk_history": _HISTORY,
           "risk_inspection": _INSPECTION, "risk_unassessed": _UNASSESSED, "risk_newest": _NEWEST}

METHOD_NOTE = ("RULE_BASED_V1 is a fixed formula implemented in the Oracle procedure CALCULATE_INSPECTION_RISK: "
               + ", ".join(f"{lab.lower()} x {w}" for lab, w in RISK_WEIGHTS)
               + ". Score is capped at 100; 80+ CRITICAL, 50+ HIGH, 25+ MEDIUM, otherwise LOW. It is not machine learning.")


def _is_demo(method):
    return "DEMO" in (method or "").upper()


@modules_bp.route("/risk")
@access(*VIEWERS)
def risk():
    f = args_clean(("level",), 20)
    where, binds = "", {}
    if f["level"] in LEVELS:
        where, binds = " AND l.risk_level = :risk_lvl", {"risk_lvl": f["level"]}
    count_sql = _COUNT + (" AND l.risk_level = :risk_lvl" if where else "")
    with db.app_connection(g.user["username"]) as conn:
        pager = Pager(n(db.fetch_all(count_sql, binds, conn=conn)[0]["total_n"]), page_from(request.args))
        rows = db.fetch_all(_LIST + where + _LIST_ORDER, dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
        waiting = db.fetch_all(_UNASSESSED, conn=conn) if can(g.user["role_key"], "risk.calculate") else []
    for r in rows:
        r["_url"] = url_for("modules.risk_inspection", iid=r["inspection_id"])
        r["assessed_at"] = fmt_ts(r["assessed_at"])
        r["risk_score"] = f"{float(r['risk_score']):g}"
        r["method"] = r["assessment_method"] + ("  (illustrative demo row)" if _is_demo(r["assessment_method"]) else "")
    cols = [dict(key="inspection_id", label="Inspection (details)", kind="link"), dict(key="establishment_id", label="Establishment"),
            dict(key="district_code", label="District code"), dict(key="risk_score", label="Score / 100"), dict(key="risk_level", label="Risk level", kind="badge"),
            dict(key="method", label="Assessment method"), dict(key="assessed_at", label="Assessed"), dict(key="assessed_by_name", label="Assessed by"),
            dict(key="history_n", label="Assessments")]
    notes = [METHOD_NOTE]
    if waiting:
        notes.append("Inspections without any assessment yet (open one to calculate): " + ", ".join(f"#{w['inspection_id']}" for w in waiting) + ".")
    filters = [dict(name="level", label="Risk level", type="select", value=f["level"], options=[(l, l.title()) for l in LEVELS])]
    return render_template("list.html", title="Risk assessments", active="risk", subtitle="Latest stored assessment per inspection (highest score first).",
                           tags=[("RULE-BASED SCORES", "tag-rule"), ("INSPECTION RECORDS", "tag-live")], notes=notes, filters=filters,
                           cols=cols, rows=rows, pager_obj=pager)


@modules_bp.route("/risk/inspection/<int:iid>")
@access(*VIEWERS)
def risk_inspection(iid):
    with db.app_connection(g.user["username"]) as conn:
        insp = db.fetch_all(_INSPECTION, {"iid": iid}, conn=conn)
        if not insp:
            abort(404)
        hist = db.fetch_all(_HISTORY, {"iid": iid}, conn=conn)
    d = insp[0]
    rows = []
    for h in hist:
        bd = risk_breakdown(h["risk_explanation"], h["risk_score"])
        parts = ""
        if bd:
            parts = "; ".join(f"{p['count']} x {p['label'].lower()} ({p['weight']}) = {p['points']}" for p in bd["parts"]) or "no scoring factors"
            parts += f" -> {bd['raw_total']}" + (", capped at 100" if bd["raw_total"] > 100 else "")
            parts += "  [reproduces the stored score]" if bd["matches_stored"] else "  [DOES NOT match the stored score]"
        rows.append(dict(assessment_id=h["assessment_id"], risk_score=f"{float(h['risk_score']):g}", risk_level=h["risk_level"],
                         method=h["assessment_method"] + ("  (illustrative demo row)" if _is_demo(h["assessment_method"]) else ""),
                         assessed_at=fmt_ts(h["assessed_at"]), assessed_by_name=h["assessed_by_name"],
                         why=parts or (h["risk_explanation"] or "No explanation stored")))
    buttons = [dict(label="View inspection", url=url_for("modules.inspection_detail", iid=iid)),
               dict(label="All risk assessments", url=url_for("modules.risk"))]
    sections = [dict(title="Assessment history", rows=rows, empty="This inspection has no risk assessment yet.",
                     notes=[METHOD_NOTE],
                     cols=[dict(key="assessment_id", label="No."), dict(key="risk_score", label="Score / 100"), dict(key="risk_level", label="Level", kind="badge"),
                           dict(key="method", label="Method"), dict(key="assessed_at", label="Assessed"), dict(key="assessed_by_name", label="By"),
                           dict(key="why", label="Explanation (score breakdown)", kind="long")])]
    can_calc = can(g.user["role_key"], "risk.calculate") and d["inspection_status"] != "CANCELLED"
    has_v1 = any(h["assessment_method"] == "RULE_BASED_V1" for h in hist)
    return render_template("risk_detail.html", title=f"Risk - inspection #{iid}", active="risk", sections=sections, buttons=buttons,
                           subtitle=f"Establishment {d['establishment_id']} - inspection status {d['inspection_status'].replace('_', ' ').title()}",
                           can_calc=can_calc, has_v1=has_v1, iid=iid, back_url=url_for("modules.risk"))


@modules_bp.route("/risk/calculate/<int:iid>", methods=["POST"])
@access(ANALYST)
def risk_calculate(iid):
    try:
        with db.app_connection(g.user["username"]) as conn:
            insp = db.fetch_all(_INSPECTION, {"iid": iid}, conn=conn)
            if not insp:
                abort(404)
            if insp[0]["inspection_status"] == "CANCELLED":
                raise db.WriteError("A cancelled inspection cannot be assessed.")
            existing = db.fetch_all(_HISTORY, {"iid": iid}, conn=conn)
            if any(h["assessment_method"] == "RULE_BASED_V1" for h in existing) and request.form.get("confirm_repeat") != "1":
                raise db.WriteError("This inspection already has a RULE_BASED_V1 assessment. Tick the confirmation box to add another assessment row.")
            score, level = db.call_risk(conn, iid)          # existing Oracle procedure; inserts one row, does not commit
            newest = db.fetch_all(_NEWEST, {"iid": iid}, conn=conn)
            audit.log(conn, g.user, "INSERT", "RISK_ASSESSMENTS", newest[0]["assessment_id"] if newest else None,
                      new_value=f"INSPECTION_ID={iid}; SCORE={score:g}; LEVEL={level}; METHOD=RULE_BASED_V1",
                      description=f"Risk assessment calculated for inspection {iid}")
            conn.commit()
    except db.WriteError as exc:
        flash(exc.message, "danger")
    else:
        touch()
        flash(f"Risk assessment saved: {score:g}/100 - {level} (rule-based, RULE_BASED_V1).", "success")
    return redirect(url_for("modules.risk_inspection", iid=iid))
