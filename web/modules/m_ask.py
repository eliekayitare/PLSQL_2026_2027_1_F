"""I. Ask the System - natural-language questions answered from Oracle by a FIXED catalogue of read-only queries.
How it works: the question is matched to one of the supported intents by keyword rules. The only values taken from the
question are whole numbers (e.g. 'inspection 5'), validated and passed as bind variables. User text is never placed in SQL
and no SQL is ever generated or accepted from the user. Unsupported questions get an honest 'cannot answer'.
This is deliberately rule-based (no language model, no machine learning)."""
import re

from flask import g, render_template, request

import db
from auth.roles import ADMIN, ANALYST
from dashboard.queries import SYNTH_NOTES
from modules.bp import modules_bp
from modules.common import access, fmt_date, fmt_ts, n
from modules.m_actions import LATE

LATEST_RISK = """WITH latest AS (SELECT r.*, ROW_NUMBER() OVER (PARTITION BY r.inspection_id ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC) AS rn
FROM risk_assessments r)"""


def _top(col, label):
    return (f"SELECT NVL(TRIM({col}), '(blank)') AS code, COUNT(*) AS cnt FROM establishments_clean GROUP BY NVL(TRIM({col}), '(blank)') "
            f"ORDER BY cnt DESC FETCH FIRST 10 ROWS ONLY")


INTENTS = [
    dict(id="est_total", example="How many establishments are registered?", roles=(ADMIN, ANALYST),
         pats=[(r"\bhow many\b", 2), (r"\bestablishments?\b", 3), (r"registered|total|number of|count", 1)],
         sql="SELECT COUNT(*) AS total_n FROM establishments_clean", source="ESTABLISHMENTS_CLEAN (2017 census)",
         say=lambda rows, p: f"{n(rows[0]['total_n']):,} establishments are registered in the census table ESTABLISHMENTS_CLEAN."),
    dict(id="est_districts", example="Which districts have the highest establishment counts?", roles=(ADMIN, ANALYST),
         pats=[(r"\bdistricts?\b", 4), (r"highest|most|top|largest|biggest|counts?", 1), (r"establishments?", 1)],
         sql=_top("district_code", "district"), source="ESTABLISHMENTS_CLEAN (2017 census)", cols=[("code", "District code"), ("cnt", "Establishments")],
         say=lambda rows, p: (f"District code {rows[0]['code']} has the most establishments ({n(rows[0]['cnt']):,}). Top {len(rows)} district codes are listed. "
                              "The census stores district codes only, not names.") if rows else "No establishment data."),
    dict(id="est_provinces", example="How many establishments are in each province?", roles=(ADMIN, ANALYST),
         pats=[(r"\bprovinces?\b", 4), (r"establishments?", 1), (r"each|per|by|how many|highest|most", 1)],
         sql=_top("province_code", "province"), source="ESTABLISHMENTS_CLEAN (2017 census)", cols=[("code", "Province code"), ("cnt", "Establishments")],
         say=lambda rows, p: (f"Province code {rows[0]['code']} has the most establishments ({n(rows[0]['cnt']):,}). Codes only - no names are stored.") if rows else "No data."),
    dict(id="est_activities", example="Which economic activity codes are most common?", roles=(ADMIN, ANALYST),
         pats=[(r"\b(economic )?activit(y|ies)\b", 4), (r"common|most|top|highest|frequent", 1), (r"codes?", 1)],
         sql=_top("economic_activity_code", "activity"), source="ESTABLISHMENTS_CLEAN (2017 census)", cols=[("code", "Activity code"), ("cnt", "Establishments")],
         say=lambda rows, p: (f"The most common economic activity code is {rows[0]['code']} ({n(rows[0]['cnt']):,} establishments). Code meanings are not stored in the database.") if rows else "No data."),
    dict(id="est_size", example="What is the establishment size distribution?", roles=(ADMIN, ANALYST),
         pats=[(r"\bsize\b", 4), (r"establishments?|distribution|breakdown", 1)],
         sql=("SELECT NVL(TRIM(s.size2), '(blank)') AS code, COUNT(*) AS cnt FROM establishments_clean e LEFT JOIN census_staging s "
              "ON s.source_record_id = e.source_record_id GROUP BY NVL(TRIM(s.size2), '(blank)') ORDER BY cnt DESC FETCH FIRST 10 ROWS ONLY"),
         source="CENSUS_STAGING.SIZE2 (2017 census)", cols=[("code", "Size code (SIZE2)"), ("cnt", "Establishments")],
         say=lambda rows, p: "Establishments grouped by the census SIZE2 code (code meanings are not stored)."),
    dict(id="insp_status", example="How many inspections are in progress?", roles=(ADMIN, ANALYST),
         pats=[(r"\binspections?\b", 3), (r"in progress|ongoing|underway", 3), (r"planned|scheduled|upcoming", 3), (r"completed|finished|done", 3), (r"cancel+ed", 3),
               (r"how many|number of|count|status|total", 1)],
         sql=f"SELECT i.inspection_status AS status, COUNT(*) AS cnt, COUNT(CASE WHEN {SYNTH_NOTES} THEN 1 END) AS synth_n FROM inspections i GROUP BY i.inspection_status ORDER BY cnt DESC",
         source="INSPECTIONS (inspection records)", cols=[("status", "Status"), ("cnt", "Inspections"), ("synth_n", "of which synthetic/demo")],
         say=lambda rows, p: _insp_say(rows, p)),
    dict(id="actions_outstanding", example="Which corrective actions are outstanding?", roles=(ADMIN, ANALYST),
         pats=[(r"\b(corrective )?actions?\b", 3), (r"outstanding|open|pending|incomplete|not (yet )?completed|unfinished", 4)],
         sql=(f"SELECT a.action_id, SUBSTR(a.action_description, 1, 70) AS description, a.assigned_to, a.due_date, a.action_status AS status, f.severity "
              f"FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id WHERE a.action_status <> 'COMPLETED' "
              f"ORDER BY a.due_date NULLS LAST, a.action_id FETCH FIRST 15 ROWS ONLY"),
         source="CORRECTIVE_ACTIONS", cols=[("action_id", "Action"), ("description", "Description"), ("assigned_to", "Responsible"), ("due_date", "Due"), ("status", "Status"), ("severity", "Severity")],
         say=lambda rows, p: f"{len(rows)} outstanding corrective action(s) shown (earliest due date first)." if rows else "There are no outstanding corrective actions."),
    dict(id="actions_overdue", example="Which corrective actions are overdue?", roles=(ADMIN, ANALYST),
         pats=[(r"overdue|late|past due|missed|deadline", 5), (r"actions?", 2)],
         sql=(f"SELECT a.action_id, SUBSTR(a.action_description, 1, 70) AS description, a.assigned_to, a.due_date, TRUNC(SYSDATE) - TRUNC(a.due_date) AS days_late, f.severity "
              f"FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id WHERE {LATE} ORDER BY days_late DESC, a.action_id FETCH FIRST 15 ROWS ONLY"),
         source="CORRECTIVE_ACTIONS (overdue = due date passed and not completed)",
         cols=[("action_id", "Action"), ("description", "Description"), ("assigned_to", "Responsible"), ("due_date", "Due"), ("days_late", "Days late"), ("severity", "Severity")],
         say=lambda rows, p: f"{len(rows)} overdue action(s) shown, most late first." if rows else "No corrective action is overdue."),
    dict(id="risk_latest", example="What is the latest risk assessment?", roles=(ADMIN, ANALYST),
         pats=[(r"\brisk\b", 3), (r"latest|most recent|newest|last|recent", 4), (r"assessments?", 1)],
         sql=("SELECT r.assessment_id, r.inspection_id, r.risk_score, r.risk_level, r.assessment_method, r.assessed_at, SUBSTR(r.risk_explanation, 1, 200) AS explanation "
              "FROM risk_assessments r ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC FETCH FIRST 1 ROWS ONLY"),
         source="RISK_ASSESSMENTS (rule-based score, not machine learning)",
         cols=[("inspection_id", "Inspection"), ("risk_score", "Score"), ("risk_level", "Level"), ("assessment_method", "Method"), ("assessed_at", "Assessed"), ("explanation", "Explanation")],
         say=lambda rows, p: (f"The latest assessment is for inspection #{rows[0]['inspection_id']}: {float(rows[0]['risk_score']):g}/100 - {rows[0]['risk_level']} "
                              f"(method {rows[0]['assessment_method']}).") if rows else "No risk assessment is stored yet."),
    dict(id="risk_high", example="Which inspections have high or critical risk?", roles=(ADMIN, ANALYST),
         pats=[(r"\brisk", 3), (r"high|critical|dangerous|serious|worst", 4), (r"inspections?|establishments?", 1)],
         sql=(LATEST_RISK + " SELECT l.inspection_id, l.risk_score, l.risk_level, l.assessment_method FROM latest l WHERE l.rn = 1 AND l.risk_level IN ('HIGH', 'CRITICAL') "
              "ORDER BY l.risk_score DESC FETCH FIRST 15 ROWS ONLY"),
         source="RISK_ASSESSMENTS (latest per inspection; rule-based)", cols=[("inspection_id", "Inspection"), ("risk_score", "Score"), ("risk_level", "Level"), ("assessment_method", "Method")],
         say=lambda rows, p: f"{len(rows)} inspection(s) currently rated HIGH or CRITICAL." if rows else "No inspection is currently rated HIGH or CRITICAL."),
    dict(id="findings_attention", example="Which findings require management attention?", roles=(ADMIN, ANALYST),
         pats=[(r"\bfindings?\b", 3), (r"attention|urgent|critical|require|priority|serious|important|worry", 4)],
         sql=("SELECT f.finding_id, f.inspection_id, f.finding_category, f.severity, SUBSTR(f.finding_description, 1, 80) AS description "
              "FROM inspection_findings f WHERE f.finding_status = 'OPEN' AND f.severity IN ('CRITICAL', 'HIGH') "
              "ORDER BY CASE f.severity WHEN 'CRITICAL' THEN 1 ELSE 2 END, f.finding_id FETCH FIRST 15 ROWS ONLY"),
         source="INSPECTION_FINDINGS (open findings with CRITICAL or HIGH severity)",
         cols=[("finding_id", "Finding"), ("inspection_id", "Inspection"), ("finding_category", "Category"), ("severity", "Severity"), ("description", "Description")],
         say=lambda rows, p: f"{len(rows)} open finding(s) of HIGH or CRITICAL severity need attention (critical first)." if rows else "There are no open HIGH or CRITICAL findings."),
    dict(id="findings_severity", example="How many findings are there by severity?", roles=(ADMIN, ANALYST),
         pats=[(r"\bfindings?\b", 3), (r"severity|breakdown|by severity|each severity", 4), (r"how many|count|number", 1)],
         sql="SELECT f.severity AS severity, COUNT(*) AS cnt FROM inspection_findings f GROUP BY f.severity ORDER BY cnt DESC", source="INSPECTION_FINDINGS",
         cols=[("severity", "Severity"), ("cnt", "Findings")], say=lambda rows, p: f"{sum(n(r['cnt']) for r in rows)} finding(s) in total, grouped by severity."),
    dict(id="followups", example="What are the follow-up inspection results?", roles=(ADMIN, ANALYST),
         pats=[(r"follow[- ]?ups?", 5), (r"results?|outcomes?|how many|count|status", 1)],
         sql="SELECT follow_up_result AS result, COUNT(*) AS cnt FROM follow_up_inspections GROUP BY follow_up_result ORDER BY cnt DESC", source="FOLLOW_UP_INSPECTIONS",
         cols=[("result", "Result"), ("cnt", "Follow-ups")], say=lambda rows, p: f"{sum(n(r['cnt']) for r in rows)} follow-up inspection(s) recorded." if rows else "No follow-up inspections recorded."),
    dict(id="unapproved", example="Which completed inspections are awaiting approval?", roles=(ADMIN, ANALYST),
         pats=[(r"approv", 4), (r"inspections?", 2), (r"awaiting|waiting|pending|not|unapproved|need", 1)],
         sql=("SELECT i.inspection_id, i.establishment_id, i.inspection_date, i.overall_result FROM inspections i "
              "WHERE i.inspection_status = 'COMPLETED' AND i.approved_by IS NULL ORDER BY i.inspection_date, i.inspection_id FETCH FIRST 15 ROWS ONLY"),
         source="INSPECTIONS", cols=[("inspection_id", "Inspection"), ("establishment_id", "Establishment"), ("inspection_date", "Inspected"), ("overall_result", "Result")],
         say=lambda rows, p: f"{len(rows)} completed inspection(s) are waiting for supervisor approval." if rows else "No completed inspection is waiting for approval."),
    dict(id="inspection_lookup", example="Show inspection 1", roles=(ADMIN, ANALYST), number=r"\binspection\s*(?:no\.?|number|#)?\s*(\d{1,9})\b",
         pats=[(r"\binspection\s*(?:no\.?|number|#)?\s*\d", 8)],
         sql=("SELECT i.inspection_id, i.establishment_id, i.inspection_type, i.scheduled_date, i.inspection_status, i.overall_result, "
              "(SELECT COUNT(*) FROM inspection_findings f WHERE f.inspection_id = i.inspection_id) AS findings, "
              "(SELECT r.risk_level FROM risk_assessments r WHERE r.inspection_id = i.inspection_id ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC FETCH FIRST 1 ROWS ONLY) AS latest_risk "
              "FROM inspections i WHERE i.inspection_id = :num"),
         source="INSPECTIONS", cols=[("inspection_id", "Inspection"), ("establishment_id", "Establishment"), ("inspection_type", "Type"), ("scheduled_date", "Scheduled"),
                                     ("inspection_status", "Status"), ("overall_result", "Result"), ("findings", "Findings"), ("latest_risk", "Latest risk")],
         say=lambda rows, p: f"Inspection #{p['num']} is {rows[0]['inspection_status'].replace('_', ' ').lower()}." if rows else f"No inspection with number {p['num']} exists."),
    dict(id="establishment_lookup", example="Show establishment 162812", roles=(ADMIN, ANALYST), number=r"\bestablishment\s*(?:no\.?|number|id|#)?\s*(\d{1,12})\b",
         pats=[(r"\bestablishment\s*(?:no\.?|number|id|#)?\s*\d", 8)],
         sql=("SELECT x.establishment_id, e.province_code, e.district_code, e.economic_activity_code, s.size2, "
              "(SELECT COUNT(*) FROM inspections i WHERE i.establishment_id = x.establishment_id) AS inspections "
              "FROM establishments x JOIN establishments_clean e ON e.source_record_id = x.source_record_id "
              "LEFT JOIN census_staging s ON s.source_record_id = x.source_record_id WHERE x.establishment_id = :num"),
         source="ESTABLISHMENTS_CLEAN (2017 census) + INSPECTIONS", cols=[("establishment_id", "Establishment"), ("province_code", "Province code"), ("district_code", "District code"),
                                                                       ("economic_activity_code", "Activity code"), ("size2", "Size code"), ("inspections", "Inspections")],
         say=lambda rows, p: f"Establishment {p['num']} found (census codes shown; no name exists in the census)." if rows else f"No establishment with ID {p['num']} exists."),
    dict(id="my_notifications", example="How many unread notifications do I have?", roles=(ADMIN, ANALYST),
         pats=[(r"notifications?|alerts?|messages?", 4), (r"unread|new|my|do i have", 2)], user_bind=True,
         sql="SELECT COUNT(*) AS cnt FROM inspection_notifications t WHERE t.user_id = :usr_id AND t.notification_status = 'UNREAD'", source="INSPECTION_NOTIFICATIONS (your own)",
         say=lambda rows, p: f"You have {n(rows[0]['cnt'])} unread notification(s)."),
    dict(id="audit_recent", example="What changes were made recently?", roles=(ADMIN,),
         pats=[(r"audit|changes?|changed|history|who (changed|updated|edited)", 4), (r"recent|latest|last|made", 1)],
         sql=("SELECT a.action_date, u.username, a.action_type, a.table_name, a.record_id FROM audit_history a LEFT JOIN app_users u ON u.user_id = a.user_id "
              "ORDER BY a.action_date DESC, a.audit_id DESC FETCH FIRST 10 ROWS ONLY"),
         source="AUDIT_HISTORY", cols=[("action_date", "When"), ("username", "User"), ("action_type", "Action"), ("table_name", "Table"), ("record_id", "Record")],
         say=lambda rows, p: f"The {len(rows)} most recent audit entries are shown."),
    dict(id="users_roles", example="How many users are there per role?", roles=(ADMIN,),
         pats=[(r"\busers?\b", 4), (r"roles?|how many|per|each|active", 1)],
         sql=("SELECT TRIM(r.role_name) AS role, COUNT(*) AS cnt, COUNT(CASE WHEN u.is_active = 'Y' THEN 1 END) AS active_n FROM app_users u "
              "JOIN app_roles r ON r.role_id = u.role_id GROUP BY TRIM(r.role_name) ORDER BY cnt DESC"),
         source="APP_USERS / APP_ROLES", cols=[("role", "Role"), ("cnt", "Users"), ("active_n", "Active")],
         say=lambda rows, p: f"{sum(n(r['cnt']) for r in rows)} application user(s) across {len(rows)} role(s)."),
]
CATALOG = {f"ask_{i['id']}": i["sql"] for i in INTENTS}

_STATUS_WORDS = {"IN_PROGRESS": r"in progress|ongoing|underway", "PLANNED": r"planned|scheduled|upcoming", "COMPLETED": r"completed|finished|done",
                 "CANCELLED": r"cancel+ed"}


def _insp_say(rows, p):
    total = sum(n(r["cnt"]) for r in rows)
    want = p.get("status")
    if want:
        hit = next((n(r["cnt"]) for r in rows if r["status"] == want), 0)
        return f"{hit} inspection(s) are {want.replace('_', ' ').lower()} (out of {total} in total)."
    return f"{total} inspection(s) in total, grouped by status."


def match(question, role):
    """Return (intent, params) or (None, None). Pure function: the only extracted values are validated integers/status words."""
    q = re.sub(r"[^a-z0-9#. ]+", " ", question.lower())
    best, best_score = None, 0
    for it in INTENTS:
        if role not in it["roles"]:
            continue
        score = sum(w for pat, w in it["pats"] if re.search(pat, q))
        if score > best_score:
            best, best_score = it, score
    if best is None or best_score < 5:
        return None, None
    params = {}
    if best.get("number"):
        m = re.search(best["number"], q)
        if not m:
            return None, None
        params["num"] = int(m.group(1))
    if best["id"] == "insp_status":
        for status, pat in _STATUS_WORDS.items():
            if re.search(pat, q):
                params["status"] = status
                break
    return best, params


def run(intent, params, user):
    binds = {}
    if intent.get("number"):
        binds["num"] = params["num"]
    if intent.get("user_bind"):
        binds["usr_id"] = user["user_id"]
    with db.app_connection(user["username"]) as conn:
        rows = db.fetch_all(intent["sql"], binds, conn=conn)
    return rows


def _cell(v):
    if v is None:
        return ""
    if hasattr(v, "strftime"):
        return fmt_date(v) if getattr(v, "hour", 0) == 0 and getattr(v, "minute", 0) == 0 else fmt_ts(v)
    if isinstance(v, float):
        return f"{v:g}"
    return str(v)


@modules_bp.route("/ask")
@access(ADMIN, ANALYST)
def ask():
    question = (request.args.get("q") or "").strip()[:200]
    role = g.user["role_key"]
    examples = [i["example"] for i in INTENTS if role in i["roles"]]
    result = None
    if question:
        intent, params = match(question, role)
        if intent is None:
            result = dict(understood=False, question=question)
        else:
            rows = run(intent, params, g.user)
            cols = intent.get("cols") or []
            result = dict(understood=True, question=question, intent=intent, answer=intent["say"](rows, params), source=intent["source"],
                          cols=[c[1] for c in cols], table=[[_cell(r.get(k)) for k, _ in cols] for r in rows] if cols else [], sql=" ".join(intent["sql"].split()))
    return render_template("ask.html", title="Ask the System", active="ask", question=question, result=result, examples=examples)
