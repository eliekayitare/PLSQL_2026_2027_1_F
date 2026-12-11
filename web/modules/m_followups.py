"""E. Follow-up inspections (FOLLOW_UP_INSPECTIONS, no Oracle trigger -> audited by the application)."""
import re

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth.roles import ADMIN, INSPECTOR, SUPERVISOR
from core import audit, lookup
from core.forms import Form, today
from core.paging import Pager, page_from
from core.perms import can
from modules.bp import modules_bp
from modules.common import F, access, args_clean, fmt_date, n, touch

OPS = (ADMIN, INSPECTOR, SUPERVISOR)
RESULTS = ("RESOLVED", "UNRESOLVED", "PARTIALLY_RESOLVED")

_FROM = """
FROM follow_up_inspections fu
JOIN corrective_actions a ON a.action_id = fu.action_id
JOIN inspectors nn ON nn.inspector_id = fu.inspector_id
JOIN app_users u ON u.user_id = nn.user_id"""
_COUNT = "SELECT COUNT(*) AS total_n" + _FROM
_LIST = """
SELECT fu.follow_up_id, fu.inspection_id, fu.action_id, fu.follow_up_date, fu.follow_up_result, u.full_name AS inspector_name,
       a.action_status, SUBSTR(fu.follow_up_notes, 1, 110) AS notes""" + _FROM
_PENDING = """
SELECT a.action_id, SUBSTR(a.action_description, 1, 70) AS description, a.action_status, f.inspection_id
FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id
WHERE NOT EXISTS (SELECT 1 FROM follow_up_inspections u WHERE u.action_id = a.action_id AND u.follow_up_result = 'RESOLVED')
ORDER BY a.action_id DESC FETCH FIRST 200 ROWS ONLY"""
_ACTION_CTX = """
SELECT a.action_id, a.action_status, a.assigned_date, f.inspection_id
FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id WHERE a.action_id = :aid"""
_INSERT = """
INSERT INTO follow_up_inspections (inspection_id, action_id, inspector_id, follow_up_date, follow_up_result, follow_up_notes, created_at)
VALUES (:iid, :aid, :nid, :fdate, :result, :notes, SYSTIMESTAMP)
RETURNING follow_up_id INTO :new_id"""
_COMPLETE = """
UPDATE corrective_actions SET action_status = 'COMPLETED', completion_date = :cdate, verification_notes = NVL(:vnotes, verification_notes)
WHERE action_id = :aid AND action_status <> 'COMPLETED'"""
_ONE = _LIST.replace("SUBSTR(fu.follow_up_notes, 1, 110) AS notes", "fu.follow_up_notes AS notes") + " WHERE fu.follow_up_id = :fuid"

CATALOG = {"fu_count": _COUNT + " WHERE fu.follow_up_result = :result AND (fu.inspection_id = :q1 OR fu.action_id = :q2)",
           "fu_list": _LIST + " ORDER BY fu.follow_up_date DESC, fu.follow_up_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY",
           "fu_pending": _PENDING, "fu_action_ctx": _ACTION_CTX, "fu_insert": _INSERT, "fu_complete": _COMPLETE, "fu_one": _ONE}


@modules_bp.route("/followup")
@access(*OPS)
def followup():
    f = args_clean(("q", "result"), 30)
    where, binds, error = [], {}, None
    if f["q"]:
        if re.fullmatch(r"\d{1,12}", f["q"]):
            where.append("(fu.inspection_id = :q1 OR fu.action_id = :q2)"); binds.update(q1=int(f["q"]), q2=int(f["q"]))
        else:
            error = "Search accepts an inspection or action number."
    if f["result"] in RESULTS:
        where.append("fu.follow_up_result = :result"); binds["result"] = f["result"]
    w = (" WHERE " + " AND ".join(where)) if where else ""
    rows, pager = [], None
    if not error:
        with db.app_connection(g.user["username"]) as conn:
            pager = Pager(n(db.fetch_all(_COUNT + w, binds, conn=conn)[0]["total_n"]), page_from(request.args))
            rows = db.fetch_all(_LIST + w + " ORDER BY fu.follow_up_date DESC, fu.follow_up_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY",
                                dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    for r in rows:
        r["_url"] = url_for("modules.followup_detail", fuid=r["follow_up_id"])
        r["follow_up_date"] = fmt_date(r["follow_up_date"])
    buttons = []
    if can(g.user["role_key"], "followup.write"):
        buttons.append(dict(label="Record follow-up", url=url_for("modules.followup_new"), style="btn-primary"))
    cols = [dict(key="follow_up_id", label="Follow-up", kind="link"), dict(key="inspection_id", label="Inspection"), dict(key="action_id", label="Action"),
            dict(key="follow_up_date", label="Date"), dict(key="follow_up_result", label="Result", kind="badge"),
            dict(key="action_status", label="Action status now", kind="badge"), dict(key="inspector_name", label="Inspector"),
            dict(key="notes", label="Notes", kind="long")]
    filters = [dict(name="q", label="Inspection / action no.", type="text", value=f["q"]),
               dict(name="result", label="Result", type="select", value=f["result"], options=[(r, r.replace("_", " ").title()) for r in RESULTS])]
    return render_template("list.html", title="Follow-up inspections", active="followup", subtitle="Verification visits that confirm corrective actions were carried out.",
                           tags=[("INSPECTION RECORDS", "tag-live")], filters=filters, cols=cols, rows=rows, pager_obj=pager, buttons=buttons, error=error)


@modules_bp.route("/followup/<int:fuid>")
@access(*OPS)
def followup_detail(fuid):
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_ONE, {"fuid": fuid}, conn=conn)
    if not rows:
        abort(404)
    d = rows[0]
    kv = [("Inspection", f"#{d['inspection_id']}", "text"), ("Corrective action", f"#{d['action_id']} (now {d['action_status']})", "text"),
          ("Follow-up date", fmt_date(d["follow_up_date"]), "text"), ("Result", d["follow_up_result"], "badge"),
          ("Inspector", d["inspector_name"], "text"), ("Notes", d["notes"], "long")]
    buttons = [dict(label="View action", url=url_for("modules.action_detail", aid=d["action_id"])),
               dict(label="View inspection", url=url_for("modules.inspection_detail", iid=d["inspection_id"]))]
    return render_template("detail.html", title=f"Follow-up #{fuid}", active="followup", kv=kv, buttons=buttons,
                           subtitle="Follow-up inspection.", back_url=url_for("modules.followup"))


@modules_bp.route("/followup/new", methods=["GET", "POST"])
@access(INSPECTOR)
def followup_new():
    form = None
    with db.app_connection(g.user["username"]) as conn:
        me = lookup.my_inspector(conn, g.user)
        if me is None:
            flash("Your account is not registered as an active inspector. Ask an administrator to register you.", "warning")
            return redirect(url_for("modules.followup"))
        pending = db.fetch_all(_PENDING, conn=conn)
        options = [(r["action_id"], f"#{r['action_id']} - {r['description']} [{r['action_status']}] (inspection {r['inspection_id']})") for r in pending]
        if request.method == "POST":
            form = Form(request.form)
            aid = form.integer("action_id", "Corrective action")
            fdate = form.date("follow_up_date", "Follow-up date", max_date=today())
            result = form.choice("follow_up_result", "Result", RESULTS)
            notes = form.text("follow_up_notes", "Notes", required=False, max_len=1000)
            complete = form.flag("complete_action")
            ctx = None
            if aid:
                rows = db.fetch_all(_ACTION_CTX, {"aid": aid}, conn=conn)
                if not rows:
                    form.errors["action_id"] = "No corrective action with this number exists."
                else:
                    ctx = rows[0]
            if form.ok and ctx:
                try:
                    new_id = db.insert_returning(conn, _INSERT, dict(iid=ctx["inspection_id"], aid=aid, nid=me["inspector_id"], fdate=fdate, result=result, notes=notes))
                    audit.log(conn, g.user, "INSERT", "FOLLOW_UP_INSPECTIONS", new_id, new_value=f"ACTION_ID={aid}; RESULT={result}; DATE={fdate}")
                    msg = f"Follow-up #{new_id} recorded."
                    if result == "RESOLVED" and complete and ctx["action_status"] != "COMPLETED":
                        db.execute(conn, _COMPLETE, dict(cdate=fdate, vnotes=notes, aid=aid))
                        msg += f" Action #{aid} was marked COMPLETED."
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(msg, "success")
                    return redirect(url_for("modules.followup_detail", fuid=new_id))
            elif not form.ok:
                flash("Please correct the highlighted fields.", "danger")
    pre = request.args.get("action_id", "")
    fields = [F("action_id", "Corrective action to verify", "select", form, options=options, value=pre if pre.isdigit() else None,
                help="Lists actions that have not yet been verified as RESOLVED."),
              F("follow_up_date", "Follow-up date", "date", form, value=today()),
              F("follow_up_result", "Result", "select", form, options=[(r, r.replace("_", " ").title()) for r in RESULTS]),
              F("follow_up_notes", "Notes (optional)", "textarea", form, required=False),
              F("complete_action", "If RESOLVED, also mark the action COMPLETED", "checkbox", form, value="1", required=False)]
    return render_template("form.html", title="Record follow-up inspection", active="followup", fields=fields,
                           subtitle="You are recorded as the inspector.", submit_label="Record follow-up", cancel_url=url_for("modules.followup"))
