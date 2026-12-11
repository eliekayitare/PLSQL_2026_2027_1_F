"""C. Inspection findings. Audited by the existing Oracle trigger TRG_FINDINGS_AUDIT."""
import re

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth.roles import ADMIN, INSPECTOR, SUPERVISOR
from core import lookup
from core.forms import Form
from core.paging import Pager, page_from
from core.perms import can
from modules.bp import modules_bp
from modules.common import F, access, args_clean, fmt_date, fmt_ts, n, touch

OPS = (ADMIN, INSPECTOR, SUPERVISOR)
SEVERITIES = ("LOW", "MEDIUM", "HIGH", "CRITICAL")
STATUSES = ("OPEN", "RESOLVED", "CLOSED")

_FROM = "FROM inspection_findings f JOIN inspections i ON i.inspection_id = f.inspection_id"
_COUNT = "SELECT COUNT(*) AS total_n " + _FROM
_LIST = """
SELECT f.finding_id, f.inspection_id, f.finding_category, f.severity, f.requires_action, f.finding_status,
       SUBSTR(f.finding_description, 1, 110) AS description,
       (SELECT COUNT(*) FROM corrective_actions a WHERE a.finding_id = f.finding_id) AS action_n,
       (SELECT COUNT(*) FROM corrective_actions a WHERE a.finding_id = f.finding_id AND a.action_status <> 'COMPLETED') AS open_action_n
""" + _FROM
_ORDER = """ ORDER BY CASE f.severity WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2 WHEN 'MEDIUM' THEN 3 ELSE 4 END, f.finding_id DESC
OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY"""
_ONE = """
SELECT f.finding_id, f.inspection_id, f.finding_category, f.finding_description, f.severity, f.requires_action,
       f.finding_status, f.created_at, i.inspection_status, i.establishment_id, nn.user_id AS inspector_user_id
FROM inspection_findings f
JOIN inspections i ON i.inspection_id = f.inspection_id
JOIN inspectors nn ON nn.inspector_id = i.inspector_id
WHERE f.finding_id = :fid"""
_ACTIONS = """
SELECT a.action_id, SUBSTR(a.action_description, 1, 100) AS description, a.assigned_to, a.due_date, a.action_status, a.completion_date
FROM corrective_actions a WHERE a.finding_id = :fid ORDER BY a.action_id"""
_ACTION_STATE = """
SELECT COUNT(*) AS total_n, COUNT(CASE WHEN action_status <> 'COMPLETED' THEN 1 END) AS open_n
FROM corrective_actions WHERE finding_id = :fid"""
_CATEGORIES = "SELECT DISTINCT finding_category FROM inspection_findings ORDER BY 1"
_INSERT = """
INSERT INTO inspection_findings (inspection_id, finding_category, finding_description, severity, requires_action, finding_status, created_at)
VALUES (:iid, :cat, :descr, :sev, :req, 'OPEN', SYSTIMESTAMP)
RETURNING finding_id INTO :new_id"""
_UPDATE = """
UPDATE inspection_findings SET finding_category = :cat, finding_description = :descr, severity = :sev,
       requires_action = :req, finding_status = :status
WHERE finding_id = :fid"""

CATALOG = {"find_count": _COUNT + " WHERE (f.finding_id = :q1 OR f.inspection_id = :q2) AND f.severity = :severity AND f.finding_status = :status "
                                 "AND f.requires_action = :req AND UPPER(f.finding_category) LIKE '%' || UPPER(:cat) || '%'",
           "find_list": _LIST + _ORDER, "find_one": _ONE, "find_actions": _ACTIONS, "find_action_state": _ACTION_STATE,
           "find_categories": _CATEGORIES, "find_insert": _INSERT, "find_update": _UPDATE}


@modules_bp.route("/findings")
@access(*OPS)
def findings():
    f = args_clean(("q", "severity", "status", "req", "cat"), 40)
    where, binds, error = [], {}, None
    if f["q"]:
        if re.fullmatch(r"\d{1,12}", f["q"]):
            where.append("(f.finding_id = :q1 OR f.inspection_id = :q2)"); binds.update(q1=int(f["q"]), q2=int(f["q"]))
        else:
            error = "Search accepts a finding number or an inspection number."
    if f["severity"] in SEVERITIES:
        where.append("f.severity = :severity"); binds["severity"] = f["severity"]
    if f["status"] in STATUSES:
        where.append("f.finding_status = :status"); binds["status"] = f["status"]
    if f["req"] in ("Y", "N"):
        where.append("f.requires_action = :req"); binds["req"] = f["req"]
    if f["cat"]:
        where.append("UPPER(f.finding_category) LIKE '%' || UPPER(:cat) || '%'"); binds["cat"] = f["cat"].replace("%", "").replace("_", "")
    w = (" WHERE " + " AND ".join(where)) if where else ""
    rows, pager = [], None
    if not error:
        with db.app_connection(g.user["username"]) as conn:
            pager = Pager(n(db.fetch_all(_COUNT + w, binds, conn=conn)[0]["total_n"]), page_from(request.args))
            rows = db.fetch_all(_LIST + w + _ORDER, dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    for r in rows:
        r["_url"] = url_for("modules.finding_detail", fid=r["finding_id"])
        r["_class"] = "row-overdue" if r["severity"] == "CRITICAL" and r["finding_status"] == "OPEN" else ""
    buttons = [dict(label="Inspections", url=url_for("modules.inspections"))]
    cols = [dict(key="finding_id", label="Finding", kind="link"), dict(key="inspection_id", label="Inspection"),
            dict(key="finding_category", label="Category"), dict(key="severity", label="Severity", kind="badge"),
            dict(key="requires_action", label="Action required", kind="badge"), dict(key="finding_status", label="Status", kind="badge"),
            dict(key="open_action_n", label="Open actions"), dict(key="description", label="Description", kind="long")]
    filters = [dict(name="q", label="Finding / inspection no.", type="text", value=f["q"]),
               dict(name="severity", label="Severity", type="select", options=[(s, s.title()) for s in SEVERITIES], value=f["severity"]),
               dict(name="status", label="Status", type="select", options=[(s, s.title()) for s in STATUSES], value=f["status"]),
               dict(name="req", label="Action required", type="select", options=[("Y", "Yes"), ("N", "No")], value=f["req"]),
               dict(name="cat", label="Category contains", type="text", value=f["cat"])]
    return render_template("list.html", title="Inspection findings", active="findings", subtitle="Findings recorded during inspections, most severe first.",
                           tags=[("INSPECTION RECORDS", "tag-live")], filters=filters, cols=cols, rows=rows, pager_obj=pager, buttons=buttons, error=error,
                           notes=["Findings are recorded from an inspection page (Record finding). Red rows are open CRITICAL findings."])


def _own_finding(conn, fid):
    rows = db.fetch_all(_ONE, {"fid": fid}, conn=conn)
    if not rows:
        abort(404)
    return rows[0]


@modules_bp.route("/findings/<int:fid>")
@access(*OPS)
def finding_detail(fid):
    with db.app_connection(g.user["username"]) as conn:
        d = _own_finding(conn, fid)
        actions = db.fetch_all(_ACTIONS, {"fid": fid}, conn=conn)
    mine, role = d["inspector_user_id"] == g.user["user_id"], g.user["role_key"]
    kv = [("Inspection", f"#{d['inspection_id']} ({d['inspection_status'].replace('_', ' ').title()})", "text"), ("Establishment", d["establishment_id"], "text"),
          ("Category", d["finding_category"], "text"), ("Severity", d["severity"], "badge"), ("Corrective action required", d["requires_action"], "badge"),
          ("Status", d["finding_status"], "badge"), ("Description", d["finding_description"], "long"), ("Recorded", fmt_ts(d["created_at"]), "text")]
    buttons = [dict(label="View inspection", url=url_for("modules.inspection_detail", iid=d["inspection_id"]))]
    if can(role, "finding.write") and mine:
        buttons.insert(0, dict(label="Edit / change status", url=url_for("modules.finding_edit", fid=fid), style="btn-primary"))
    if can(role, "action.write") and mine:
        buttons.insert(1, dict(label="Add corrective action", url=url_for("modules.action_new", finding_id=fid)))
    if role in (ADMIN, SUPERVISOR):
        buttons.append(dict(label="Audit trail", url=url_for("modules.audit", table="INSPECTION_FINDINGS", record=fid)))
    for a in actions:
        a["_url"] = url_for("modules.action_detail", aid=a["action_id"])
        a["due_date"], a["completion_date"] = fmt_date(a["due_date"]), fmt_date(a["completion_date"])
    sections = [dict(title="Corrective actions", rows=actions, empty="No corrective action recorded for this finding.",
                     cols=[dict(key="action_id", label="Action", kind="link"), dict(key="description", label="Description", kind="long"),
                           dict(key="assigned_to", label="Responsible"), dict(key="due_date", label="Due"),
                           dict(key="action_status", label="Status", kind="badge"), dict(key="completion_date", label="Completed")])]
    return render_template("detail.html", title=f"Finding #{fid}", active="findings", kv=kv, sections=sections, buttons=buttons,
                           subtitle="Inspection finding.", back_url=url_for("modules.findings"))


def _fields(conn, form, d=None, with_status=False, inspection_id=None):
    d = d or {}
    cats = [r["finding_category"] for r in db.fetch_all(_CATEGORIES, conn=conn)]
    cat = F("finding_category", "Finding category", "text", form, value=d.get("finding_category"), help="Free text up to 100 characters; suggestions come from existing records.")
    cat["datalist"] = cats
    fields = []
    if inspection_id is None:
        fields.append(F("inspection_id", "Inspection number", "number", form, value=d.get("inspection_id")))
    fields += [cat, F("finding_description", "Description", "textarea", form, value=d.get("finding_description"), rows=4),
               F("severity", "Severity", "select", form, value=d.get("severity"), options=[(s, s.title()) for s in SEVERITIES]),
               F("requires_action", "Corrective action required?", "select", form, value=d.get("requires_action", "Y"), options=[("Y", "Yes"), ("N", "No")])]
    if with_status:
        fields.append(F("finding_status", "Status", "select", form, value=d.get("finding_status"), options=[(s, s.title()) for s in STATUSES],
                        help="RESOLVED/CLOSED requires every corrective action to be COMPLETED when action is required."))
    return fields


@modules_bp.route("/findings/new", methods=["GET", "POST"])
@access(INSPECTOR)
def finding_new():
    iid_arg = request.values.get("inspection_id", "")
    iid_fixed = int(iid_arg) if re.fullmatch(r"\d{1,12}", iid_arg or "") else None
    form = None
    with db.app_connection(g.user["username"]) as conn:
        if request.method == "POST":
            form = Form(request.form)
            iid = iid_fixed or form.integer("inspection_id", "Inspection number")
            cat = form.text("finding_category", "Category", max_len=100)
            descr = form.text("finding_description", "Description", max_len=1000)
            sev = form.choice("severity", "Severity", SEVERITIES)
            req = form.choice("requires_action", "Corrective action required", ("Y", "N"))
            if iid:
                base = lookup.inspection_basic(conn, iid)
                if base is None:
                    form.errors["inspection_id"] = "No inspection with this number exists."
                elif base["inspector_user_id"] != g.user["user_id"]:
                    abort(403)
                elif base["inspection_status"] == "CANCELLED":
                    form.errors["inspection_id"] = "Findings cannot be recorded on a cancelled inspection."
            if iid_fixed and form.errors.get("inspection_id"):   # that field is hidden when the inspection is fixed, so show the reason
                flash(form.errors["inspection_id"], "danger")
            if form.ok:
                try:
                    new_id = db.insert_returning(conn, _INSERT, dict(iid=iid, cat=cat, descr=descr, sev=sev, req=req))
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Finding #{new_id} recorded.", "success")
                    return redirect(url_for("modules.finding_detail", fid=new_id))
            else:
                flash("Please correct the highlighted fields.", "danger")
        fields = _fields(conn, form, {"inspection_id": iid_fixed}, inspection_id=iid_fixed)
    return render_template("form.html", title="Record a finding", active="findings", fields=fields,
                           hidden={"inspection_id": iid_fixed} if iid_fixed else None,
                           context_kv=[("Inspection", f"#{iid_fixed}")] if iid_fixed else None,
                           subtitle="New findings start as OPEN.", submit_label="Record finding",
                           cancel_url=url_for("modules.inspection_detail", iid=iid_fixed) if iid_fixed else url_for("modules.findings"))


@modules_bp.route("/findings/<int:fid>/edit", methods=["GET", "POST"])
@access(INSPECTOR)
def finding_edit(fid):
    form = None
    with db.app_connection(g.user["username"]) as conn:
        d = _own_finding(conn, fid)
        if d["inspector_user_id"] != g.user["user_id"]:
            abort(403)
        if request.method == "POST":
            form = Form(request.form)
            cat = form.text("finding_category", "Category", max_len=100)
            descr = form.text("finding_description", "Description", max_len=1000)
            sev = form.choice("severity", "Severity", SEVERITIES)
            req = form.choice("requires_action", "Corrective action required", ("Y", "N"))
            status = form.choice("finding_status", "Status", STATUSES)
            if form.ok and status in ("RESOLVED", "CLOSED") and req == "Y":
                st = db.fetch_all(_ACTION_STATE, {"fid": fid}, conn=conn)[0]
                if n(st["total_n"]) == 0 or n(st["open_n"]) > 0:
                    form.errors["finding_status"] = "A finding that requires action can only be resolved/closed when it has corrective actions and all are COMPLETED."
            if form.ok:
                try:
                    db.execute(conn, _UPDATE, dict(cat=cat, descr=descr, sev=sev, req=req, status=status, fid=fid))
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Finding #{fid} updated.", "success")
                    return redirect(url_for("modules.finding_detail", fid=fid))
            else:
                flash("Please correct the highlighted fields.", "danger")
        fields = _fields(conn, form, d, with_status=True, inspection_id=d["inspection_id"])
    return render_template("form.html", title=f"Edit finding #{fid}", active="findings", fields=fields,
                           context_kv=[("Inspection", f"#{d['inspection_id']}")], subtitle="Changes are recorded by the Oracle audit trigger.",
                           submit_label="Save changes", cancel_url=url_for("modules.finding_detail", fid=fid))
