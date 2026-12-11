"""B. Inspections (+ checklist items, approval). INSPECTIONS is audited by the existing Oracle trigger
TRG_INSPECTIONS_AUDIT; the checklist and approval are audited by the application ([app] rows)."""
import re

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth.roles import ADMIN, INSPECTOR, SUPERVISOR, ANALYST
from core import audit, lookup, notify
from core.forms import Form, today
from core.paging import Pager, page_from
from core.perms import can
from modules.bp import modules_bp
from modules.common import F, access, args_clean, fmt_date, fmt_ts, n, touch

OPS = (ADMIN, INSPECTOR, SUPERVISOR)
STATUSES = ("PLANNED", "IN_PROGRESS", "COMPLETED", "CANCELLED")
RESULTS = ("COMPLIANT", "NON_COMPLIANT", "CONDITIONAL")
TRANSITIONS = {"PLANNED": ("IN_PROGRESS", "CANCELLED"), "IN_PROGRESS": ("COMPLETED", "CANCELLED")}

_FROM = """
FROM inspections i
JOIN inspectors nn ON nn.inspector_id = i.inspector_id
JOIN app_users u ON u.user_id = nn.user_id
LEFT JOIN establishments x ON x.establishment_id = i.establishment_id
LEFT JOIN establishments_clean e ON e.source_record_id = x.source_record_id"""
_COUNT = "SELECT COUNT(*) AS total_n" + _FROM
_LIST = """
SELECT i.inspection_id, i.establishment_id, e.district_code, i.inspection_type, i.scheduled_date, i.inspection_date,
       i.inspection_status, i.overall_result, u.full_name AS inspector_name, i.approved_by,
       (SELECT COUNT(*) FROM inspection_findings f WHERE f.inspection_id = i.inspection_id) AS finding_n,
       (SELECT r.risk_level FROM risk_assessments r WHERE r.inspection_id = i.inspection_id
         ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC FETCH FIRST 1 ROWS ONLY) AS latest_risk""" + _FROM

_DETAIL = """
SELECT i.inspection_id, i.establishment_id, i.inspector_id, i.inspection_type, i.scheduled_date, i.inspection_date,
       i.inspection_status, i.overall_result, i.report_notes, i.created_at, i.approved_by, i.approved_at,
       u.full_name AS inspector_name, nn.user_id AS inspector_user_id, ap.full_name AS approver_name,
       e.province_code, e.district_code, e.economic_activity_code
FROM inspections i
JOIN inspectors nn ON nn.inspector_id = i.inspector_id
JOIN app_users u ON u.user_id = nn.user_id
LEFT JOIN app_users ap ON ap.user_id = i.approved_by
LEFT JOIN establishments x ON x.establishment_id = i.establishment_id
LEFT JOIN establishments_clean e ON e.source_record_id = x.source_record_id
WHERE i.inspection_id = :iid"""
_CHECKLIST = """
SELECT checklist_item_id, item_category, item_description, inspection_result, inspector_notes, checked_at
FROM inspection_checklist_items WHERE inspection_id = :iid ORDER BY checklist_item_id"""
_FINDINGS = """
SELECT f.finding_id, f.finding_category, f.severity, f.requires_action, f.finding_status,
       SUBSTR(f.finding_description, 1, 120) AS description,
       (SELECT COUNT(*) FROM corrective_actions a WHERE a.finding_id = f.finding_id) AS action_n
FROM inspection_findings f WHERE f.inspection_id = :iid ORDER BY f.finding_id"""
_RISK = """
SELECT r.assessment_id, r.risk_score, r.risk_level, r.assessment_method, r.assessed_at
FROM risk_assessments r WHERE r.inspection_id = :iid ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC
FETCH FIRST 5 ROWS ONLY"""
_FOLLOWUPS = """
SELECT fu.follow_up_id, fu.action_id, fu.follow_up_date, fu.follow_up_result
FROM follow_up_inspections fu WHERE fu.inspection_id = :iid ORDER BY fu.follow_up_date DESC, fu.follow_up_id DESC"""
_TYPES = "SELECT DISTINCT inspection_type FROM inspections ORDER BY 1"
_INSPECTOR_OPTS = ("SELECT n.inspector_id, u.full_name FROM inspectors n JOIN app_users u ON u.user_id = n.user_id ORDER BY u.full_name")
_INSERT = """
INSERT INTO inspections (establishment_id, inspector_id, inspection_type, scheduled_date, inspection_status, report_notes, created_at)
VALUES (:eid, :nid, :itype, :sdate, 'PLANNED', :notes, SYSTIMESTAMP)
RETURNING inspection_id INTO :new_id"""
_STATUS_UPDATE = """
UPDATE inspections SET inspection_status = :new_status, overall_result = :result,
       inspection_date = NVL(:idate, inspection_date), report_notes = NVL(:notes, report_notes)
WHERE inspection_id = :iid AND inspection_status = :old_status"""
_APPROVE = """
UPDATE inspections SET approved_by = :usr_id, approved_at = SYSTIMESTAMP
WHERE inspection_id = :iid AND inspection_status = 'COMPLETED' AND approved_by IS NULL"""
_CHECK_INSERT = """
INSERT INTO inspection_checklist_items (inspection_id, item_category, item_description, inspection_result, inspector_notes, checked_at)
VALUES (:iid, :cat, :descr, :res, :notes, SYSTIMESTAMP)
RETURNING checklist_item_id INTO :new_id"""
_SCHEDULE_FOR_START = """
SELECT s.schedule_id, s.establishment_id, s.inspector_id, s.scheduled_date, s.schedule_reason, s.schedule_status
FROM inspection_schedules s WHERE s.schedule_id = :sid"""
_SCHEDULE_DONE = """
UPDATE inspection_schedules SET schedule_status = 'COMPLETED'
WHERE schedule_id = :sid AND inspector_id = :nid AND schedule_status = 'SCHEDULED'"""

CATALOG = {"insp_count": _COUNT + " WHERE (i.inspection_id = :q1 OR i.establishment_id = :q2) AND i.inspection_status = :status "
                                  "AND i.inspector_id = :inspector AND UPPER(i.inspection_type) LIKE '%' || UPPER(:itype) || '%' "
                                  "AND i.scheduled_date >= :dfrom AND i.scheduled_date <= :dto",
           "insp_list": _LIST + " ORDER BY i.scheduled_date DESC, i.inspection_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY",
           "insp_detail": _DETAIL, "insp_checklist": _CHECKLIST, "insp_findings": _FINDINGS, "insp_risk": _RISK,
           "insp_followups": _FOLLOWUPS, "insp_types": _TYPES, "insp_inspector_opts": _INSPECTOR_OPTS,
           "insp_insert": _INSERT, "insp_status_update": _STATUS_UPDATE, "insp_approve": _APPROVE,
           "insp_check_insert": _CHECK_INSERT, "insp_schedule_for_start": _SCHEDULE_FOR_START, "insp_schedule_done": _SCHEDULE_DONE}


def _owned_inspection(conn, iid):
    """The inspection, only if it belongs to the signed-in inspector (else 404/403)."""
    row = lookup.inspection_basic(conn, iid)
    if row is None:
        abort(404)
    if row["inspector_user_id"] != g.user["user_id"]:
        abort(403)
    return row


@modules_bp.route("/inspections")
@access(*OPS)
def inspections():
    f = args_clean(("q", "status", "inspector", "itype", "dfrom", "dto"), 40)
    where, binds, error = [], {}, None
    if f["q"]:
        if re.fullmatch(r"\d{1,12}", f["q"]):
            where.append("(i.inspection_id = :q1 OR i.establishment_id = :q2)"); binds.update(q1=int(f["q"]), q2=int(f["q"]))
        else:
            error = "Search accepts an inspection number or an establishment ID."
    if f["status"] in STATUSES:
        where.append("i.inspection_status = :status"); binds["status"] = f["status"]
    if re.fullmatch(r"\d{1,12}", f["inspector"] or ""):
        where.append("i.inspector_id = :inspector"); binds["inspector"] = int(f["inspector"])
    if f["itype"]:
        where.append("UPPER(i.inspection_type) LIKE '%' || UPPER(:itype) || '%'"); binds["itype"] = f["itype"].replace("%", "").replace("_", "")
    from core.forms import parse_date_arg
    for key, op, bind in (("dfrom", ">=", "dfrom"), ("dto", "<=", "dto")):
        d = parse_date_arg(f[key])
        if d:
            where.append(f"i.scheduled_date {op} :{bind}"); binds[bind] = d
    w = (" WHERE " + " AND ".join(where)) if where else ""
    rows, pager, insp_opts = [], None, []
    with db.app_connection(g.user["username"]) as conn:
        insp_opts = [(r["inspector_id"], r["full_name"]) for r in db.fetch_all(_INSPECTOR_OPTS, conn=conn)]
        if not error:
            pager = Pager(n(db.fetch_all(_COUNT + w, binds, conn=conn)[0]["total_n"]), page_from(request.args))
            rows = db.fetch_all(_LIST + w + " ORDER BY i.scheduled_date DESC, i.inspection_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY",
                                dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    for r in rows:
        r["_url"] = url_for("modules.inspection_detail", iid=r["inspection_id"])
        r["approved"] = "Yes" if r["approved_by"] else None
        for k in ("scheduled_date", "inspection_date"):
            r[k] = fmt_date(r[k])
    role = g.user["role_key"]
    buttons = []
    if can(role, "inspection.write"):
        buttons.append(dict(label="New inspection", url=url_for("modules.inspection_new"), style="btn-primary"))
    buttons.append(dict(label="Schedules", url=url_for("modules.schedules")))
    cols = [dict(key="inspection_id", label="Inspection", kind="link"), dict(key="establishment_id", label="Establishment"),
            dict(key="district_code", label="District code"), dict(key="inspection_type", label="Type"),
            dict(key="scheduled_date", label="Scheduled"), dict(key="inspection_date", label="Inspected"),
            dict(key="inspection_status", label="Status", kind="badge"), dict(key="overall_result", label="Result", kind="badge"),
            dict(key="inspector_name", label="Inspector"), dict(key="finding_n", label="Findings"),
            dict(key="latest_risk", label="Latest risk", kind="badge"), dict(key="approved", label="Approved")]
    filters = [dict(name="q", label="Inspection no. / establishment ID", type="text", value=f["q"]),
               dict(name="status", label="Status", type="select", options=[(s, s.replace("_", " ").title()) for s in STATUSES], value=f["status"]),
               dict(name="inspector", label="Inspector", type="select", options=insp_opts, value=f["inspector"]),
               dict(name="itype", label="Type contains", type="text", value=f["itype"]),
               dict(name="dfrom", label="Scheduled from", type="date", value=f["dfrom"]),
               dict(name="dto", label="Scheduled to", type="date", value=f["dto"])]
    return render_template("list.html", title="Inspections", active="inspections", subtitle="Inspection records and their current status.",
                           tags=[("INSPECTION RECORDS", "tag-live")], filters=filters, cols=cols, rows=rows, pager_obj=pager, buttons=buttons, error=error)


@modules_bp.route("/inspections/<int:iid>")
@access(*OPS, ANALYST)
def inspection_detail(iid):
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_DETAIL, {"iid": iid}, conn=conn)
        if not rows:
            abort(404)
        checklist = db.fetch_all(_CHECKLIST, {"iid": iid}, conn=conn)
        findings = db.fetch_all(_FINDINGS, {"iid": iid}, conn=conn)
        risk = db.fetch_all(_RISK, {"iid": iid}, conn=conn)
        followups = db.fetch_all(_FOLLOWUPS, {"iid": iid}, conn=conn)
    d = rows[0]
    role, mine = g.user["role_key"], d["inspector_user_id"] == g.user["user_id"]
    status = d["inspection_status"]
    kv = [("Establishment", d["establishment_id"], "text"), ("District / province code", f"{d['district_code'] or '—'} / {d['province_code'] or '—'}", "text"),
          ("Economic activity code", d["economic_activity_code"], "text"), ("Inspection type", d["inspection_type"], "text"),
          ("Inspector", d["inspector_name"], "text"), ("Scheduled date", fmt_date(d["scheduled_date"]), "text"),
          ("Inspection date", fmt_date(d["inspection_date"]), "text"), ("Status", status, "badge"),
          ("Overall result", d["overall_result"], "badge"), ("Report notes", d["report_notes"], "long"),
          ("Approved by", (f"{d['approver_name']} on {fmt_ts(d['approved_at'])}" if d["approved_by"] else None), "text"),
          ("Created", fmt_ts(d["created_at"]), "text")]
    buttons = []
    if can(role, "inspection.write") and mine and status in TRANSITIONS:
        buttons.append(dict(label="Update status", url=url_for("modules.inspection_status", iid=iid), style="btn-primary"))
    if can(role, "finding.write") and mine and status != "CANCELLED":
        buttons.append(dict(label="Record finding", url=url_for("modules.finding_new", inspection_id=iid)))
    if can(role, "inspection.approve") and status == "COMPLETED" and not d["approved_by"]:
        buttons.append(dict(label="Approve inspection", url=url_for("modules.inspection_approve", iid=iid), post=True,
                            style="btn-success", confirm="Approve this completed inspection?"))
    if role in (ADMIN, SUPERVISOR, ANALYST):
        buttons.append(dict(label="Risk assessment", url=url_for("modules.risk_inspection", iid=iid)))
    if role in (ADMIN, SUPERVISOR):
        buttons.append(dict(label="Audit trail", url=url_for("modules.audit", table="INSPECTIONS", record=iid)))
    for r in findings:
        r["_url"] = url_for("modules.finding_detail", fid=r["finding_id"])
    for r in followups:
        r["follow_up_date"] = fmt_date(r["follow_up_date"])
    for r in risk:
        r["assessed_at"] = fmt_ts(r["assessed_at"])
    for r in checklist:
        r["checked_at"] = fmt_ts(r["checked_at"])
    sec_buttons = []
    if can(role, "inspection.write") and mine and status != "CANCELLED":
        sec_buttons = [dict(label="Add checklist item", url=url_for("modules.checklist_new", iid=iid))]
    sections = [
        dict(title="Checklist items", buttons=sec_buttons, rows=checklist, empty="No checklist items recorded (failed items raise the risk score).",
             cols=[dict(key="item_category", label="Category"), dict(key="item_description", label="Item", kind="long"),
                   dict(key="inspection_result", label="Result", kind="badge"), dict(key="inspector_notes", label="Notes", kind="long"),
                   dict(key="checked_at", label="Checked")]),
        dict(title="Findings", rows=findings, empty="No findings recorded.",
             cols=[dict(key="finding_id", label="Finding", kind="link"), dict(key="finding_category", label="Category"),
                   dict(key="severity", label="Severity", kind="badge"), dict(key="requires_action", label="Action required", kind="badge"),
                   dict(key="finding_status", label="Status", kind="badge"), dict(key="action_n", label="Actions"),
                   dict(key="description", label="Description", kind="long")]),
        dict(title="Risk assessments (latest 5)", rows=risk, empty="No risk assessment yet.",
             cols=[dict(key="risk_score", label="Score"), dict(key="risk_level", label="Level", kind="badge"),
                   dict(key="assessment_method", label="Method"), dict(key="assessed_at", label="Assessed")]),
        dict(title="Follow-up inspections", rows=followups, empty="No follow-ups yet.",
             cols=[dict(key="follow_up_id", label="Follow-up"), dict(key="action_id", label="Action"),
                   dict(key="follow_up_date", label="Date"), dict(key="follow_up_result", label="Result", kind="badge")])]
    return render_template("detail.html", title=f"Inspection #{iid}", active="inspections", kv=kv, sections=sections, buttons=buttons,
                           subtitle="Inspection record.", badges=[(status.replace("_", " "), "prog")], back_url=url_for("modules.inspections"))


def _form_context(conn, form=None, prefill=None):
    prefill = prefill or {}
    types = [r["inspection_type"] for r in db.fetch_all(_TYPES, conn=conn)]
    eid_field = F("establishment_id", "Establishment ID", "number", form, value=prefill.get("establishment_id"),
                  help="Use the Establishment ID from the Establishments page (it must exist in ESTABLISHMENTS).")
    type_field = F("inspection_type", "Inspection type", "text", form, value=prefill.get("inspection_type"),
                   help="Free text up to 30 characters; suggestions come from existing records.")
    type_field["datalist"] = types
    return [eid_field, type_field,
            F("scheduled_date", "Scheduled date", "date", form, value=prefill.get("scheduled_date") or today()),
            F("report_notes", "Notes (optional)", "textarea", form, required=False)]


@modules_bp.route("/inspections/new", methods=["GET", "POST"])
@access(INSPECTOR)
def inspection_new():
    sid = request.values.get("schedule_id", "")
    with db.app_connection(g.user["username"]) as conn:
        me = lookup.my_inspector(conn, g.user)
        if me is None:
            flash("Your account is not registered as an active inspector. Ask an administrator to register you (User Management).", "warning")
            return redirect(url_for("modules.inspections"))
        prefill, schedule = {}, None
        if re.fullmatch(r"\d{1,12}", sid):
            rows = db.fetch_all(_SCHEDULE_FOR_START, {"sid": int(sid)}, conn=conn)
            if rows and rows[0]["inspector_id"] == me["inspector_id"] and rows[0]["schedule_status"] == "SCHEDULED":
                schedule = rows[0]
                prefill = dict(establishment_id=schedule["establishment_id"], scheduled_date=schedule["scheduled_date"])
        if not prefill and request.args.get("establishment_id", "").isdigit():
            prefill = dict(establishment_id=request.args["establishment_id"])
        form = None
        if request.method == "POST":
            form = Form(request.form)
            eid = form.integer("establishment_id", "Establishment ID")
            itype = form.text("inspection_type", "Inspection type", max_len=30)
            sdate = form.date("scheduled_date", "Scheduled date")
            notes = form.text("report_notes", "Notes", required=False, max_len=1000)
            if eid and lookup.establishment(conn, eid) is None:
                form.errors["establishment_id"] = "No establishment with this ID exists."
            if form.ok:
                try:
                    new_id = db.insert_returning(conn, _INSERT, dict(eid=eid, nid=me["inspector_id"], itype=itype, sdate=sdate, notes=notes))
                    if schedule is not None and db.execute(conn, _SCHEDULE_DONE, {"sid": schedule["schedule_id"], "nid": me["inspector_id"]}):
                        audit.log(conn, g.user, "UPDATE", "INSPECTION_SCHEDULES", schedule["schedule_id"],
                                  new_value=f"SCHEDULE_STATUS=COMPLETED; INSPECTION_ID={new_id}", description="Schedule converted to inspection")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Inspection #{new_id} created (status PLANNED).", "success")
                    return redirect(url_for("modules.inspection_detail", iid=new_id))
            else:
                flash("Please correct the highlighted fields.", "danger")
        fields = _form_context(conn, form, prefill)
    hidden = {"schedule_id": schedule["schedule_id"]} if schedule else None
    return render_template("form.html", title="New inspection", active="inspections", fields=fields, hidden=hidden,
                           subtitle=f"You will be recorded as the inspector. The inspection starts as PLANNED.",
                           notes=["Created from a schedule: the schedule will be marked COMPLETED."] if schedule else None,
                           submit_label="Create inspection", cancel_url=url_for("modules.inspections"))


@modules_bp.route("/inspections/<int:iid>/status", methods=["GET", "POST"])
@access(INSPECTOR)
def inspection_status(iid):
    with db.app_connection(g.user["username"]) as conn:
        _owned_inspection(conn, iid)
        row = db.fetch_all(_DETAIL, {"iid": iid}, conn=conn)[0]
        old = row["inspection_status"]
        if old not in TRANSITIONS:
            flash(f"An inspection that is {old.replace('_', ' ').lower()} can no longer change status.", "warning")
            return redirect(url_for("modules.inspection_detail", iid=iid))
        form = None
        if request.method == "POST":
            form = Form(request.form)
            new = form.choice("new_status", "New status", TRANSITIONS[old])
            result = form.choice("overall_result", "Overall result", RESULTS, required=(new == "COMPLETED"))
            idate = form.date("inspection_date", "Inspection date", required=(new in ("IN_PROGRESS", "COMPLETED")), max_date=today())
            notes = form.text("report_notes", "Notes", required=False, max_len=1000)
            if form.ok:
                try:
                    changed = db.execute(conn, _STATUS_UPDATE, dict(new_status=new, result=result if new == "COMPLETED" else row["overall_result"],
                                                                     idate=idate, notes=notes, iid=iid, old_status=old))
                    if not changed:
                        raise db.WriteError("This inspection was changed by someone else. Reload the page and try again.")
                    if new == "COMPLETED":
                        notify.send_to_role(conn, "INSPECTION SUPERVISOR", "INSPECTION_COMPLETED",
                                            f"Inspection #{iid} was completed and awaits approval.", inspection_id=iid)
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Inspection #{iid} is now {new.replace('_', ' ')}.", "success")
                    return redirect(url_for("modules.inspection_detail", iid=iid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("new_status", "New status", "select", form, options=[(s, s.replace("_", " ").title()) for s in TRANSITIONS[old]]),
              F("overall_result", "Overall result (required when completing)", "select", form, required=False,
                options=[(r, r.replace("_", " ").title()) for r in RESULTS], value=row["overall_result"]),
              F("inspection_date", "Inspection date", "date", form, value=row["inspection_date"] or today(), required=False),
              F("report_notes", "Notes (optional; kept if left blank)", "textarea", form, required=False, value=row["report_notes"])]
    return render_template("form.html", title=f"Update inspection #{iid}", active="inspections", fields=fields,
                           subtitle=f"Current status: {old.replace('_', ' ')}", submit_label="Save status",
                           cancel_url=url_for("modules.inspection_detail", iid=iid))


@modules_bp.route("/inspections/<int:iid>/approve", methods=["POST"])
@access(SUPERVISOR)
def inspection_approve(iid):
    try:
        with db.app_connection(g.user["username"]) as conn:
            base = lookup.inspection_basic(conn, iid)
            if base is None:
                abort(404)
            if not db.execute(conn, _APPROVE, {"usr_id": g.user["user_id"], "iid": iid}):
                raise db.WriteError("Only a completed, not-yet-approved inspection can be approved.")
            audit.log(conn, g.user, "APPROVE", "INSPECTIONS", iid, new_value=f"APPROVED_BY={g.user['username']}",
                      description=f"Inspection {iid} approved by supervisor")
            notify.send(conn, base["inspector_user_id"], "INSPECTION_APPROVED", f"Your inspection #{iid} was approved.", inspection_id=iid)
            conn.commit()
    except db.WriteError as exc:
        flash(exc.message, "danger")
    else:
        touch()
        flash(f"Inspection #{iid} approved.", "success")
    return redirect(url_for("modules.inspection_detail", iid=iid))


@modules_bp.route("/inspections/<int:iid>/checklist/new", methods=["GET", "POST"])
@access(INSPECTOR)
def checklist_new(iid):
    form = None
    with db.app_connection(g.user["username"]) as conn:
        base = _owned_inspection(conn, iid)
        if base["inspection_status"] == "CANCELLED":
            flash("Checklist items cannot be added to a cancelled inspection.", "warning")
            return redirect(url_for("modules.inspection_detail", iid=iid))
        if request.method == "POST":
            form = Form(request.form)
            cat = form.text("item_category", "Category", max_len=100)
            descr = form.text("item_description", "Item", max_len=500)
            res = form.choice("inspection_result", "Result", ("PASS", "FAIL", "NOT_APPLICABLE"))
            notes = form.text("inspector_notes", "Notes", required=False, max_len=1000)
            if form.ok:
                try:
                    new_id = db.insert_returning(conn, _CHECK_INSERT, dict(iid=iid, cat=cat, descr=descr, res=res, notes=notes))
                    audit.log(conn, g.user, "INSERT", "INSPECTION_CHECKLIST_ITEMS", new_id, new_value=f"INSPECTION_ID={iid}; RESULT={res}; CATEGORY={cat}")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash("Checklist item added.", "success")
                    return redirect(url_for("modules.inspection_detail", iid=iid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("item_category", "Category", "text", form), F("item_description", "Item description", "textarea", form),
              F("inspection_result", "Result", "select", form, options=[("PASS", "Pass"), ("FAIL", "Fail"), ("NOT_APPLICABLE", "Not applicable")]),
              F("inspector_notes", "Notes (optional)", "textarea", form, required=False)]
    return render_template("form.html", title=f"Add checklist item - inspection #{iid}", active="inspections", fields=fields,
                           subtitle="Each FAILED item adds 20 points to the rule-based risk score.", submit_label="Add item",
                           cancel_url=url_for("modules.inspection_detail", iid=iid))
