"""B2. Inspection schedules (INSPECTION_SCHEDULES, no Oracle trigger -> audited by the application)."""
import re

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth.roles import ADMIN, INSPECTOR, SUPERVISOR
from core import audit, lookup, notify
from core.forms import Form, today
from core.paging import Pager, page_from
from core.perms import can
from modules.bp import modules_bp
from modules.common import F, access, args_clean, fmt_date, fmt_ts, n, to_date, touch

OPS = (ADMIN, INSPECTOR, SUPERVISOR)
STATUSES = ("SCHEDULED", "COMPLETED", "CANCELLED")

_FROM = """
FROM inspection_schedules s
JOIN inspectors nn ON nn.inspector_id = s.inspector_id
JOIN app_users u ON u.user_id = nn.user_id
JOIN app_users cu ON cu.user_id = s.created_by
LEFT JOIN establishments x ON x.establishment_id = s.establishment_id
LEFT JOIN establishments_clean e ON e.source_record_id = x.source_record_id"""
_COUNT = "SELECT COUNT(*) AS total_n" + _FROM
_LIST = """
SELECT s.schedule_id, s.establishment_id, e.district_code, s.scheduled_date, s.schedule_status,
       u.full_name AS inspector_name, SUBSTR(s.schedule_reason, 1, 80) AS reason, cu.full_name AS created_by_name""" + _FROM
_DETAIL = """
SELECT s.schedule_id, s.establishment_id, s.inspector_id, s.scheduled_date, s.schedule_reason, s.schedule_status, s.created_at,
       u.full_name AS inspector_name, nn.user_id AS inspector_user_id, cu.full_name AS created_by_name, e.district_code
""" + _FROM + " WHERE s.schedule_id = :sid"
_INSERT = """
INSERT INTO inspection_schedules (establishment_id, inspector_id, scheduled_date, schedule_reason, schedule_status, created_by, created_at)
VALUES (:eid, :nid, :sdate, :reason, 'SCHEDULED', :usr_id, SYSTIMESTAMP)
RETURNING schedule_id INTO :new_id"""
_CANCEL = "UPDATE inspection_schedules SET schedule_status = 'CANCELLED' WHERE schedule_id = :sid AND schedule_status = 'SCHEDULED'"
_INSPECTOR_USER = "SELECT n.user_id FROM inspectors n WHERE n.inspector_id = :nid"

CATALOG = {"sched_count": _COUNT + " WHERE s.schedule_status = :status AND s.inspector_id = :inspector",
           "sched_list": _LIST + " ORDER BY s.scheduled_date DESC, s.schedule_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY",
           "sched_detail": _DETAIL, "sched_insert": _INSERT, "sched_cancel": _CANCEL, "sched_inspector_user": _INSPECTOR_USER}


@modules_bp.route("/inspections/schedules")
@access(*OPS)
def schedules():
    f = args_clean(("status", "inspector"), 30)
    where, binds = [], {}
    if f["status"] in STATUSES:
        where.append("s.schedule_status = :status"); binds["status"] = f["status"]
    if re.fullmatch(r"\d{1,12}", f["inspector"] or ""):
        where.append("s.inspector_id = :inspector"); binds["inspector"] = int(f["inspector"])
    w = (" WHERE " + " AND ".join(where)) if where else ""
    with db.app_connection(g.user["username"]) as conn:
        insp = [(r["inspector_id"], r["full_name"]) for r in lookup.active_inspectors(conn)]
        pager = Pager(n(db.fetch_all(_COUNT + w, binds, conn=conn)[0]["total_n"]), page_from(request.args))
        rows = db.fetch_all(_LIST + w + " ORDER BY s.scheduled_date DESC, s.schedule_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY",
                            dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    for r in rows:
        d = to_date(r["scheduled_date"])
        late = r["schedule_status"] == "SCHEDULED" and d is not None and d < today()
        r["_class"] = "row-overdue" if late else ""
        r["_url"] = url_for("modules.schedule_detail", sid=r["schedule_id"])
        r["scheduled_date"] = fmt_date(r["scheduled_date"])
    buttons = [dict(label="Inspections", url=url_for("modules.inspections"))]
    if can(g.user["role_key"], "schedule.manage"):
        buttons.insert(0, dict(label="Schedule an inspection", url=url_for("modules.schedule_new"), style="btn-primary"))
    cols = [dict(key="schedule_id", label="Schedule", kind="link"), dict(key="establishment_id", label="Establishment"),
            dict(key="district_code", label="District code"), dict(key="scheduled_date", label="Scheduled"),
            dict(key="schedule_status", label="Status", kind="badge"), dict(key="inspector_name", label="Assigned inspector"),
            dict(key="reason", label="Reason", kind="long"), dict(key="created_by_name", label="Created by")]
    filters = [dict(name="status", label="Status", type="select", options=[(s, s.title()) for s in STATUSES], value=f["status"]),
               dict(name="inspector", label="Inspector", type="select", options=insp, value=f["inspector"])]
    return render_template("list.html", title="Inspection schedules", active="inspections", filters=filters, cols=cols, rows=rows,
                           pager_obj=pager, buttons=buttons, subtitle="Planned inspections and their assigned inspectors. Red rows are overdue and still SCHEDULED.")


@modules_bp.route("/inspections/schedules/<int:sid>")
@access(*OPS)
def schedule_detail(sid):
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_DETAIL, {"sid": sid}, conn=conn)
    if not rows:
        abort(404)
    d, role = rows[0], g.user["role_key"]
    kv = [("Establishment", d["establishment_id"], "text"), ("District code", d["district_code"], "text"),
          ("Scheduled date", fmt_date(d["scheduled_date"]), "text"), ("Assigned inspector", d["inspector_name"], "text"),
          ("Status", d["schedule_status"], "badge"), ("Reason", d["schedule_reason"], "long"),
          ("Created by", d["created_by_name"], "text"), ("Created", fmt_ts(d["created_at"]), "text")]
    buttons = []
    if d["schedule_status"] == "SCHEDULED":
        if role == INSPECTOR and d["inspector_user_id"] == g.user["user_id"]:
            buttons.append(dict(label="Start inspection from this schedule", url=url_for("modules.inspection_new", schedule_id=sid), style="btn-primary"))
        if can(role, "schedule.manage"):
            buttons.append(dict(label="Cancel schedule", url=url_for("modules.schedule_cancel", sid=sid), post=True, style="btn-outline-danger",
                                confirm="Cancel this schedule?"))
    return render_template("detail.html", title=f"Schedule #{sid}", active="inspections", kv=kv, buttons=buttons,
                           subtitle="Inspection schedule.", back_url=url_for("modules.schedules"))


@modules_bp.route("/inspections/schedules/new", methods=["GET", "POST"])
@access(*[r for r in (SUPERVISOR, ADMIN)])
def schedule_new():
    form = None
    with db.app_connection(g.user["username"]) as conn:
        insp = [(r["inspector_id"], f"{r['full_name']} ({r['employee_number']})") for r in lookup.active_inspectors(conn)]
        if request.method == "POST":
            form = Form(request.form)
            eid = form.integer("establishment_id", "Establishment ID")
            nid = form.integer("inspector_id", "Inspector")
            sdate = form.date("scheduled_date", "Scheduled date", min_date=today())
            reason = form.text("schedule_reason", "Reason", required=False, max_len=500)
            if eid and lookup.establishment(conn, eid) is None:
                form.errors["establishment_id"] = "No establishment with this ID exists."
            if nid and nid not in [i[0] for i in insp]:
                form.errors["inspector_id"] = "Choose an active inspector."
            if form.ok:
                try:
                    new_id = db.insert_returning(conn, _INSERT, dict(eid=eid, nid=nid, sdate=sdate, reason=reason, usr_id=g.user["user_id"]))
                    audit.log(conn, g.user, "INSERT", "INSPECTION_SCHEDULES", new_id,
                              new_value=f"ESTABLISHMENT_ID={eid}; INSPECTOR_ID={nid}; DATE={sdate}; STATUS=SCHEDULED")
                    for r in db.fetch_all(_INSPECTOR_USER, {"nid": nid}, conn=conn):
                        notify.send(conn, r["user_id"], "INSPECTION_SCHEDULED",
                                    f"You were assigned an inspection of establishment {eid} on {sdate}.")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"Inspection scheduled (schedule #{new_id}); the inspector was notified.", "success")
                    return redirect(url_for("modules.schedule_detail", sid=new_id))
            else:
                flash("Please correct the highlighted fields.", "danger")
    pre = request.args.get("establishment_id", "")
    fields = [F("establishment_id", "Establishment ID", "number", form, value=pre if pre.isdigit() else None),
              F("inspector_id", "Assign to inspector", "select", form, options=insp),
              F("scheduled_date", "Scheduled date", "date", form, value=today()),
              F("schedule_reason", "Reason (optional)", "textarea", form, required=False)]
    return render_template("form.html", title="Schedule an inspection", active="inspections", fields=fields,
                           subtitle="The assigned inspector receives a notification.", submit_label="Schedule",
                           cancel_url=url_for("modules.schedules"))


@modules_bp.route("/inspections/schedules/<int:sid>/cancel", methods=["POST"])
@access(SUPERVISOR, ADMIN)
def schedule_cancel(sid):
    try:
        with db.app_connection(g.user["username"]) as conn:
            rows = db.fetch_all(_DETAIL, {"sid": sid}, conn=conn)
            if not rows:
                abort(404)
            if not db.execute(conn, _CANCEL, {"sid": sid}):
                raise db.WriteError("Only a SCHEDULED inspection can be cancelled.")
            audit.log(conn, g.user, "UPDATE", "INSPECTION_SCHEDULES", sid, old_value="SCHEDULE_STATUS=SCHEDULED", new_value="SCHEDULE_STATUS=CANCELLED")
            notify.send(conn, rows[0]["inspector_user_id"], "INSPECTION_SCHEDULE_CANCELLED", f"Schedule #{sid} was cancelled.")
            conn.commit()
    except db.WriteError as exc:
        flash(exc.message, "danger")
    else:
        touch()
        flash(f"Schedule #{sid} cancelled.", "success")
    return redirect(url_for("modules.schedule_detail", sid=sid))
