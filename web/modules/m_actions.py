"""D. Corrective actions. Audited by the existing Oracle trigger TRG_CORRECTIVE_ACTIONS_AUDIT.
'Overdue' is calculated from today's date (due date passed and not COMPLETED), not trusted from the status column."""
import re
from datetime import timedelta

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth.roles import ADMIN, INSPECTOR, SUPERVISOR
from core import notify
from core.forms import Form, today
from core.paging import Pager, page_from
from core.perms import can
from modules.bp import modules_bp
from modules.common import F, access, args_clean, fmt_date, like_term, n, to_date, touch

OPS = (ADMIN, INSPECTOR, SUPERVISOR)
STATUSES = ("PENDING", "IN_PROGRESS", "COMPLETED", "OVERDUE")
LATE = "a.action_status <> 'COMPLETED' AND a.due_date < TRUNC(SYSDATE)"

_FROM = "FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id"
_COUNT = "SELECT COUNT(*) AS total_n " + _FROM
_LIST = f"""
SELECT a.action_id, a.finding_id, f.inspection_id, f.severity, SUBSTR(a.action_description, 1, 100) AS description,
       a.assigned_to, a.assigned_date, a.due_date, a.action_status, a.completion_date,
       CASE WHEN {LATE} THEN TRUNC(SYSDATE) - TRUNC(a.due_date) ELSE 0 END AS days_overdue
""" + _FROM
_ORDER = f""" ORDER BY CASE WHEN {LATE} THEN 0 ELSE 1 END, a.due_date ASC NULLS LAST, a.action_id
OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY"""
_SUMMARY = f"""
SELECT COUNT(*) AS total_n, COUNT(CASE WHEN a.action_status <> 'COMPLETED' THEN 1 END) AS outstanding_n,
       COUNT(CASE WHEN {LATE} THEN 1 END) AS overdue_n, COUNT(CASE WHEN a.action_status = 'COMPLETED' THEN 1 END) AS completed_n
FROM corrective_actions a"""
_ONE = """
SELECT a.action_id, a.finding_id, a.action_description, a.assigned_to, a.assigned_date, a.due_date, a.action_status,
       a.completion_date, a.verification_notes, a.created_at, f.inspection_id, f.severity, f.finding_category,
       nn.user_id AS inspector_user_id
FROM corrective_actions a
JOIN inspection_findings f ON f.finding_id = a.finding_id
JOIN inspections i ON i.inspection_id = f.inspection_id
JOIN inspectors nn ON nn.inspector_id = i.inspector_id
WHERE a.action_id = :aid"""
_FOLLOWUPS = """
SELECT fu.follow_up_id, fu.follow_up_date, fu.follow_up_result, SUBSTR(fu.follow_up_notes, 1, 120) AS notes
FROM follow_up_inspections fu WHERE fu.action_id = :aid ORDER BY fu.follow_up_date DESC, fu.follow_up_id DESC"""
_FINDING_OWNER = """
SELECT f.finding_id, f.inspection_id, f.severity, f.finding_category, f.requires_action, nn.user_id AS inspector_user_id
FROM inspection_findings f
JOIN inspections i ON i.inspection_id = f.inspection_id
JOIN inspectors nn ON nn.inspector_id = i.inspector_id
WHERE f.finding_id = :fid"""
_INSERT = """
INSERT INTO corrective_actions (finding_id, action_description, assigned_to, assigned_date, due_date, action_status, created_at)
VALUES (:fid, :descr, :assignee, :adate, :due, 'PENDING', SYSTIMESTAMP)
RETURNING action_id INTO :new_id"""
_UPDATE = """
UPDATE corrective_actions SET action_description = :descr, assigned_to = :assignee, due_date = :due, action_status = :status,
       completion_date = :cdate, verification_notes = :vnotes
WHERE action_id = :aid"""
_MARK_OVERDUE = """
UPDATE corrective_actions a SET a.action_status = 'OVERDUE'
WHERE a.action_status IN ('PENDING', 'IN_PROGRESS') AND a.due_date < TRUNC(SYSDATE)"""
_NOTIFY_OVERDUE = """
INSERT INTO inspection_notifications (user_id, notification_type, notification_message, related_inspection_id,
                                      related_action_id, notification_status, created_at)
SELECT nn.user_id, 'ACTION_OVERDUE',
       SUBSTR('Corrective action #' || a.action_id || ' is overdue (due ' || TO_CHAR(a.due_date, 'YYYY-MM-DD') || '): ' || a.action_description, 1, 1000),
       f.inspection_id, a.action_id, 'UNREAD', SYSTIMESTAMP
FROM corrective_actions a
JOIN inspection_findings f ON f.finding_id = a.finding_id
JOIN inspections i ON i.inspection_id = f.inspection_id
JOIN inspectors nn ON nn.inspector_id = i.inspector_id
WHERE a.action_status <> 'COMPLETED' AND a.due_date < TRUNC(SYSDATE)
  AND NOT EXISTS (SELECT 1 FROM inspection_notifications t WHERE t.related_action_id = a.action_id
                  AND t.notification_type = 'ACTION_OVERDUE' AND t.notification_status = 'UNREAD')"""

CATALOG = {"act_count": _COUNT + " WHERE (a.action_id = :q1 OR a.finding_id = :q2 OR f.inspection_id = :q3) AND a.action_status = :status "
                                 "AND UPPER(a.assigned_to) LIKE '%' || UPPER(:assignee) || '%'",
           "act_list": _LIST + _ORDER, "act_summary": _SUMMARY, "act_one": _ONE, "act_followups": _FOLLOWUPS,
           "act_finding_owner": _FINDING_OWNER, "act_insert": _INSERT, "act_update": _UPDATE,
           "act_mark_overdue": _MARK_OVERDUE, "act_notify_overdue": _NOTIFY_OVERDUE}


@modules_bp.route("/actions")
@access(*OPS)
def actions():
    f = args_clean(("q", "status", "assignee"), 40)
    where, binds, error = [], {}, None
    if f["q"]:
        if re.fullmatch(r"\d{1,12}", f["q"]):
            where.append("(a.action_id = :q1 OR a.finding_id = :q2 OR f.inspection_id = :q3)")
            binds.update(q1=int(f["q"]), q2=int(f["q"]), q3=int(f["q"]))
        else:
            error = "Search accepts an action, finding or inspection number."
    if f["status"] == "LATE":
        where.append(LATE)
    elif f["status"] in STATUSES:
        where.append("a.action_status = :status"); binds["status"] = f["status"]
    if f["assignee"]:
        where.append("UPPER(a.assigned_to) LIKE '%' || UPPER(:assignee) || '%'"); binds["assignee"] = like_term(f["assignee"])
    w = (" WHERE " + " AND ".join(where)) if where else ""
    rows, pager, summary = [], None, {}
    with db.app_connection(g.user["username"]) as conn:
        s = db.fetch_all(_SUMMARY, conn=conn)
        summary = s[0] if s else {}
        if not error:
            pager = Pager(n(db.fetch_all(_COUNT + w, binds, conn=conn)[0]["total_n"]), page_from(request.args))
            rows = db.fetch_all(_LIST + w + _ORDER, dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    soon = today() + timedelta(days=3)
    for r in rows:
        r["_url"] = url_for("modules.action_detail", aid=r["action_id"])
        days = n(r["days_overdue"])
        due = to_date(r["due_date"])
        if days > 0:
            r["_class"] = "row-overdue"
            r["display_status"] = f"OVERDUE ({days} d)"
        else:
            r["display_status"] = r["action_status"]
            r["_class"] = "row-soon" if (r["action_status"] != "COMPLETED" and due and due <= soon) else ""
        r["due_date"], r["assigned_date"], r["completion_date"] = fmt_date(r["due_date"]), fmt_date(r["assigned_date"]), fmt_date(r["completion_date"])
    role = g.user["role_key"]
    buttons = [dict(label="Findings", url=url_for("modules.findings"))]
    if can(role, "action.monitor"):
        buttons.insert(0, dict(label="Run overdue check", url=url_for("modules.actions_monitor"), post=True, style="btn-warning",
                               confirm="Mark overdue actions as OVERDUE and notify the responsible inspectors?"))
    cols = [dict(key="action_id", label="Action", kind="link"), dict(key="finding_id", label="Finding"), dict(key="inspection_id", label="Inspection"),
            dict(key="severity", label="Severity", kind="badge"), dict(key="description", label="Description", kind="long"),
            dict(key="assigned_to", label="Responsible"), dict(key="due_date", label="Due"), dict(key="display_status", label="Status", kind="badge"),
            dict(key="completion_date", label="Completed")]
    filters = [dict(name="q", label="Action / finding / inspection no.", type="text", value=f["q"]),
               dict(name="status", label="Status", type="select", value=f["status"],
                    options=[("LATE", "Overdue (calculated)")] + [(s, s.replace("_", " ").title() + " (stored)") for s in STATUSES]),
               dict(name="assignee", label="Responsible person contains", type="text", value=f["assignee"])]
    notes = [f"{n(summary.get('total_n'))} actions - {n(summary.get('outstanding_n'))} outstanding - {n(summary.get('overdue_n'))} overdue "
             f"(due date passed, not completed) - {n(summary.get('completed_n'))} completed. Red rows are overdue; orange rows are due within 3 days."] if summary else []
    return render_template("list.html", title="Corrective actions", active="actions", subtitle="Actions required to fix inspection findings.",
                           tags=[("INSPECTION RECORDS", "tag-live")], notes=notes, filters=filters, cols=cols, rows=rows, pager_obj=pager,
                           buttons=buttons, error=error)


@modules_bp.route("/actions/<int:aid>")
@access(*OPS)
def action_detail(aid):
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_ONE, {"aid": aid}, conn=conn)
        if not rows:
            abort(404)
        fus = db.fetch_all(_FOLLOWUPS, {"aid": aid}, conn=conn)
    d, role = rows[0], g.user["role_key"]
    due = to_date(d["due_date"])
    late = d["action_status"] != "COMPLETED" and due is not None and due < today()
    kv = [("Finding", f"#{d['finding_id']} - {d['finding_category']}", "text"), ("Inspection", f"#{d['inspection_id']}", "text"),
          ("Severity", d["severity"], "badge"), ("Description", d["action_description"], "long"), ("Responsible person", d["assigned_to"], "text"),
          ("Assigned", fmt_date(d["assigned_date"]), "text"), ("Due", fmt_date(d["due_date"]) + (f"  (OVERDUE by {(today() - due).days} days)" if late else ""), "text"),
          ("Status", d["action_status"], "badge"), ("Completed", fmt_date(d["completion_date"]), "text"), ("Verification notes", d["verification_notes"], "long")]
    buttons = [dict(label="View finding", url=url_for("modules.finding_detail", fid=d["finding_id"]))]
    if can(role, "action.write") and d["inspector_user_id"] == g.user["user_id"]:
        buttons.insert(0, dict(label="Update action", url=url_for("modules.action_edit", aid=aid), style="btn-primary"))
    if can(role, "followup.write"):
        buttons.append(dict(label="Record follow-up", url=url_for("modules.followup_new", action_id=aid)))
    for r in fus:
        r["follow_up_date"] = fmt_date(r["follow_up_date"])
    sections = [dict(title="Follow-up verification", rows=fus, empty="Not yet verified by a follow-up inspection.",
                     cols=[dict(key="follow_up_id", label="Follow-up"), dict(key="follow_up_date", label="Date"),
                           dict(key="follow_up_result", label="Result", kind="badge"), dict(key="notes", label="Notes", kind="long")])]
    return render_template("detail.html", title=f"Corrective action #{aid}", active="actions", kv=kv, sections=sections, buttons=buttons,
                           badges=[("OVERDUE", "over")] if late else [], subtitle="Corrective action.", back_url=url_for("modules.actions"))


@modules_bp.route("/actions/new", methods=["GET", "POST"])
@access(INSPECTOR)
def action_new():
    arg = request.values.get("finding_id", "")
    if not re.fullmatch(r"\d{1,12}", arg or ""):
        flash("Open a finding and choose 'Add corrective action'.", "info")
        return redirect(url_for("modules.findings"))
    fid, form = int(arg), None
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_FINDING_OWNER, {"fid": fid}, conn=conn)
        if not rows:
            abort(404)
        fnd = rows[0]
        if fnd["inspector_user_id"] != g.user["user_id"]:
            abort(403)
        if request.method == "POST":
            form = Form(request.form)
            descr = form.text("action_description", "Description", max_len=1000)
            who = form.text("assigned_to", "Responsible person", max_len=100)
            adate = form.date("assigned_date", "Assigned date")
            due = form.date("due_date", "Due date", min_date=adate) if adate else form.date("due_date", "Due date")
            if form.ok:
                try:
                    new_id = db.insert_returning(conn, _INSERT, dict(fid=fid, descr=descr, assignee=who, adate=adate, due=due))
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Corrective action #{new_id} recorded.", "success")
                    return redirect(url_for("modules.action_detail", aid=new_id))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("action_description", "Action description", "textarea", form, rows=3),
              F("assigned_to", "Responsible person", "text", form, help="Name of the person or business contact who must fix the issue."),
              F("assigned_date", "Assigned date", "date", form, value=today()),
              F("due_date", "Due date", "date", form, help="Cannot be earlier than the assigned date.")]
    return render_template("form.html", title="New corrective action", active="actions", fields=fields, hidden={"finding_id": fid},
                           context_kv=[("Finding", f"#{fid} - {fnd['finding_category']}"), ("Severity", fnd["severity"])],
                           subtitle="New actions start as PENDING.", submit_label="Record action", cancel_url=url_for("modules.finding_detail", fid=fid))


@modules_bp.route("/actions/<int:aid>/edit", methods=["GET", "POST"])
@access(INSPECTOR)
def action_edit(aid):
    form = None
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_ONE, {"aid": aid}, conn=conn)
        if not rows:
            abort(404)
        d = rows[0]
        if d["inspector_user_id"] != g.user["user_id"]:
            abort(403)
        if request.method == "POST":
            form = Form(request.form)
            adate = to_date(d["assigned_date"])
            descr = form.text("action_description", "Description", max_len=1000)
            who = form.text("assigned_to", "Responsible person", max_len=100)
            due = form.date("due_date", "Due date", min_date=adate)
            status = form.choice("action_status", "Status", STATUSES)
            cdate = form.date("completion_date", "Completion date", required=False, min_date=adate, max_date=today())
            vnotes = form.text("verification_notes", "Verification notes", required=False, max_len=1000)
            if status == "COMPLETED":
                cdate = cdate or today()
            else:
                if cdate:
                    form.errors["completion_date"] = "Only a COMPLETED action has a completion date."
                cdate = None
            if form.ok:
                try:
                    db.execute(conn, _UPDATE, dict(descr=descr, assignee=who, due=due, status=status, cdate=cdate, vnotes=vnotes, aid=aid))
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Corrective action #{aid} updated.", "success")
                    return redirect(url_for("modules.action_detail", aid=aid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("action_description", "Action description", "textarea", form, value=d["action_description"]),
              F("assigned_to", "Responsible person", "text", form, value=d["assigned_to"]),
              F("due_date", "Due date", "date", form, value=d["due_date"]),
              F("action_status", "Status", "select", form, value=d["action_status"], options=[(s, s.replace("_", " ").title()) for s in STATUSES]),
              F("completion_date", "Completion date (set automatically to today when COMPLETED)", "date", form, value=d["completion_date"], required=False),
              F("verification_notes", "Verification notes (optional)", "textarea", form, value=d["verification_notes"], required=False)]
    return render_template("form.html", title=f"Update corrective action #{aid}", active="actions", fields=fields,
                           context_kv=[("Finding", f"#{d['finding_id']}"), ("Assigned", fmt_date(d["assigned_date"]))],
                           subtitle="Changes are recorded by the Oracle audit trigger.", submit_label="Save changes",
                           cancel_url=url_for("modules.action_detail", aid=aid))


@modules_bp.route("/actions/monitor", methods=["POST"])
@access(SUPERVISOR, ADMIN)
def actions_monitor():
    try:
        with db.app_connection(g.user["username"]) as conn:
            marked = db.execute(conn, _MARK_OVERDUE)
            notified = db.execute(conn, _NOTIFY_OVERDUE)
            conn.commit()
    except db.WriteError as exc:
        flash(exc.message, "danger")
    else:
        touch()
        flash(f"Overdue check finished: {marked} action(s) marked OVERDUE, {notified} notification(s) sent to inspectors.", "success")
    return redirect(url_for("modules.actions"))
