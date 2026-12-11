"""H. Prediction Centre.
HONEST SCOPE: no machine-learning model is trained or used. The database holds no history of real inspection outcomes
(see the data-readiness table, computed live), so a trained model would have to learn from invented data.
What this page provides instead - all deterministic and explained:
  1. Data readiness: what a real ML model would need versus what exists now (live counts).
  2. Early-warning watchlist: upcoming deadlines projected from real dates (rule-based, not ML).
  3. Risk what-if simulator: the weights of the Oracle procedure CALCULATE_INSPECTION_RISK applied to numbers you type."""
from datetime import timedelta

from flask import g, render_template, request

import db
from auth.roles import ADMIN, ANALYST
from core.forms import Form, today
from dashboard.view import RISK_WEIGHTS
from modules.bp import modules_bp
from modules.common import access, fmt_date, n, to_date
from modules.m_actions import LATE

_READINESS = """
SELECT (SELECT COUNT(*) FROM inspections) AS insp_n,
       (SELECT COUNT(*) FROM inspections WHERE inspection_status = 'COMPLETED' AND overall_result IS NOT NULL) AS labelled_n,
       (SELECT COUNT(*) FROM inspections WHERE inspection_status = 'COMPLETED' AND overall_result = 'NON_COMPLIANT') AS noncompliant_n,
       (SELECT COUNT(*) FROM inspections WHERE inspection_status = 'COMPLETED' AND overall_result = 'COMPLIANT') AS compliant_n,
       (SELECT COUNT(DISTINCT establishment_id) FROM inspections) AS establishments_n,
       (SELECT COUNT(*) FROM corrective_actions WHERE action_status = 'COMPLETED' AND completion_date IS NOT NULL) AS closed_actions_n,
       (SELECT COUNT(*) FROM follow_up_inspections) AS followups_n
FROM dual"""
_DUE_SOON = """
SELECT a.action_id, SUBSTR(a.action_description, 1, 80) AS description, a.assigned_to, a.due_date, f.severity, f.inspection_id
FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id
WHERE a.action_status <> 'COMPLETED' AND a.due_date >= TRUNC(SYSDATE) AND a.due_date <= TRUNC(SYSDATE) + 7
ORDER BY a.due_date, a.action_id FETCH FIRST 15 ROWS ONLY"""
_PLANNED_SOON = """
SELECT i.inspection_id, i.establishment_id, i.inspection_type, i.scheduled_date
FROM inspections i WHERE i.inspection_status = 'PLANNED' AND i.scheduled_date <= TRUNC(SYSDATE) + 7
ORDER BY i.scheduled_date, i.inspection_id FETCH FIRST 15 ROWS ONLY"""
_HIGH_UNVERIFIED = """
WITH latest AS (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY r.inspection_id ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC) AS rn
                FROM risk_assessments r)
SELECT l.inspection_id, l.risk_score, l.risk_level, l.assessment_method,
       (SELECT COUNT(*) FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id
         WHERE f.inspection_id = l.inspection_id AND a.action_status <> 'COMPLETED') AS open_actions_n,
       (SELECT COUNT(*) FROM follow_up_inspections u WHERE u.inspection_id = l.inspection_id) AS followups_n
FROM latest l WHERE l.rn = 1 AND l.risk_level IN ('HIGH', 'CRITICAL')
ORDER BY l.risk_score DESC FETCH FIRST 15 ROWS ONLY"""
CATALOG = {"pred_readiness": _READINESS, "pred_due_soon": _DUE_SOON, "pred_planned_soon": _PLANNED_SOON, "pred_high_unverified": _HIGH_UNVERIFIED}

# thresholds are a rule of thumb chosen for this page, stated as such - not a statistical guarantee
MIN_LABELLED, MIN_PER_CLASS, MIN_ESTABLISHMENTS = 100, 20, 50
SIM_FIELDS = [("critical", "Critical findings", 50), ("high", "High findings", 40), ("medium", "Medium findings", 25), ("low", "Low findings", 10),
              ("failed", "Failed checklist items", 20), ("required", "Findings requiring action", 10), ("pending", "Corrective actions not completed", 5)]


def level_for(score):
    return "CRITICAL" if score >= 80 else "HIGH" if score >= 50 else "MEDIUM" if score >= 25 else "LOW"


@modules_bp.route("/prediction")
@access(ADMIN, ANALYST)
def prediction():
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_READINESS, conn=conn)
        r = dict.fromkeys(("insp_n", "labelled_n", "noncompliant_n", "compliant_n", "establishments_n", "closed_actions_n", "followups_n"), 0)
        r.update(rows[0] if rows else {})
        due = db.fetch_all(_DUE_SOON, conn=conn)
        planned = db.fetch_all(_PLANNED_SOON, conn=conn)
        high = db.fetch_all(_HIGH_UNVERIFIED, conn=conn)
    cls_min = min(n(r["noncompliant_n"]), n(r["compliant_n"]))
    readiness = [
        dict(req="Completed inspections with a recorded overall result", need=f"at least {MIN_LABELLED}", have=n(r["labelled_n"]), met=n(r["labelled_n"]) >= MIN_LABELLED),
        dict(req="Examples of the rarer outcome (COMPLIANT vs NON_COMPLIANT)", need=f"at least {MIN_PER_CLASS} of each", have=f"{n(r['compliant_n'])} compliant / {n(r['noncompliant_n'])} non-compliant", met=cls_min >= MIN_PER_CLASS),
        dict(req="Different establishments inspected", need=f"at least {MIN_ESTABLISHMENTS}", have=n(r["establishments_n"]), met=n(r["establishments_n"]) >= MIN_ESTABLISHMENTS),
        dict(req="Closed corrective actions with completion dates (for time-to-fix models)", need=f"at least {MIN_LABELLED}", have=n(r["closed_actions_n"]), met=n(r["closed_actions_n"]) >= MIN_LABELLED),
    ]
    ready = all(x["met"] for x in readiness)
    for x in due:
        x["due_date"] = fmt_date(x["due_date"])
    for x in planned:
        x["scheduled_date"] = fmt_date(x["scheduled_date"])
    for x in high:
        x["risk_score"] = f"{float(x['risk_score']):g}"
        x["why"] = (f"{n(x['open_actions_n'])} action(s) still open" if n(x["open_actions_n"]) else "all actions completed") + \
                   ("; no follow-up recorded" if not n(x["followups_n"]) else f"; {n(x['followups_n'])} follow-up(s)")
        x["needs"] = "Yes" if (n(x["open_actions_n"]) or not n(x["followups_n"])) else "No"
    # what-if simulator (GET parameters; nothing is stored)
    sim, sim_form = None, None
    if request.args.get("sim") == "1":
        sim_form = Form(request.args)
        vals = {k: sim_form.integer(k, lab, required=False, min_value=0, max_value=999) or 0 for k, lab, _ in SIM_FIELDS}
        if sim_form.ok:
            parts = [dict(label=lab, count=vals[k], weight=w, points=vals[k] * w) for k, lab, w in SIM_FIELDS if vals[k]]
            raw = sum(p["points"] for p in parts)
            sim = dict(parts=parts, raw=raw, score=min(100, raw), level=level_for(min(100, raw)))
    return render_template("prediction.html", title="Prediction Centre", active="prediction", readiness=readiness, ready=ready,
                           due=due, planned=planned, high=high, sim=sim, sim_fields=SIM_FIELDS, sim_values=(sim_form.raw if sim_form else {}),
                           sim_errors=(sim_form.errors if sim_form else {}), counts=r, weights=RISK_WEIGHTS)
