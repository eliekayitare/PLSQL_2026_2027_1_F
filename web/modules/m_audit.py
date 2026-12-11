"""L. Audit history - read-only view of AUDIT_HISTORY.
Rows written by the Oracle triggers (INSPECTIONS, INSPECTION_FINDINGS, CORRECTIVE_ACTIONS) are shown as they are.
Rows whose description starts with '[app]' were written by the application for tables that have no trigger."""
import re

from flask import abort, g, render_template, request, url_for

import db
from auth.roles import ADMIN, SUPERVISOR
from core.forms import parse_date_arg
from core.paging import Pager, page_from
from modules.bp import modules_bp
from modules.common import access, args_clean, fmt_ts, like_term, n

_FROM = "FROM audit_history a LEFT JOIN app_users u ON u.user_id = a.user_id"
_COUNT = "SELECT COUNT(*) AS total_n " + _FROM
_LIST = """
SELECT a.audit_id, a.action_date, u.username, u.full_name, a.action_type, a.table_name, a.record_id, a.action_description,
       SUBSTR(a.old_value, 1, 120) AS old_short, SUBSTR(a.new_value, 1, 120) AS new_short """ + _FROM
_ORDER = " ORDER BY a.action_date DESC, a.audit_id DESC OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY"
_ONE = """
SELECT a.audit_id, a.action_date, u.username, u.full_name, a.action_type, a.table_name, a.record_id, a.action_description,
       a.old_value, a.new_value """ + _FROM + " WHERE a.audit_id = :aid"
_TABLES = "SELECT DISTINCT table_name FROM audit_history ORDER BY 1"
ACTIONS = ("INSERT", "UPDATE", "DELETE", "APPROVE")

CATALOG = {"audit_count": _COUNT + " WHERE a.table_name = :tname AND a.action_type = :atype AND a.record_id = :record AND a.user_id = :usr_id "
                                   "AND a.action_date >= :dfrom AND a.action_date < :dto + 1 AND (UPPER(a.old_value) LIKE '%' || UPPER(:text) || '%')",
           "audit_list": _LIST + _ORDER, "audit_one": _ONE, "audit_tables": _TABLES,
           "audit_users": "SELECT DISTINCT u.user_id, u.username FROM audit_history a JOIN app_users u ON u.user_id = a.user_id ORDER BY 2"}


@modules_bp.route("/audit")
@access(ADMIN, SUPERVISOR)
def audit():
    f = args_clean(("table", "action", "record", "user", "dfrom", "dto", "text"), 60)
    where, binds = [], {}
    if f["table"]:
        where.append("a.table_name = :tname"); binds["tname"] = f["table"].upper()
    if f["action"] in ACTIONS:
        where.append("a.action_type = :atype"); binds["atype"] = f["action"]
    if re.fullmatch(r"\d{1,12}", f["record"] or ""):
        where.append("a.record_id = :record"); binds["record"] = int(f["record"])
    if re.fullmatch(r"\d{1,12}", f["user"] or ""):
        where.append("a.user_id = :usr_id"); binds["usr_id"] = int(f["user"])
    d1, d2 = parse_date_arg(f["dfrom"]), parse_date_arg(f["dto"])
    if d1:
        where.append("a.action_date >= :dfrom"); binds["dfrom"] = d1
    if d2:
        where.append("a.action_date < :dto + 1"); binds["dto"] = d2
    if f["text"]:
        where.append("(UPPER(a.old_value) LIKE '%' || UPPER(:text1) || '%' OR UPPER(a.new_value) LIKE '%' || UPPER(:text2) || '%' "
                     "OR UPPER(a.action_description) LIKE '%' || UPPER(:text3) || '%')")
        binds.update(text1=like_term(f["text"]), text2=like_term(f["text"]), text3=like_term(f["text"]))
    w = (" WHERE " + " AND ".join(where)) if where else ""
    with db.app_connection(g.user["username"]) as conn:
        tables = [r["table_name"] for r in db.fetch_all(_TABLES, conn=conn)]
        users = [(r["user_id"], r["username"]) for r in db.fetch_all(CATALOG["audit_users"], conn=conn)]
        pager = Pager(n(db.fetch_all(_COUNT + w, binds, conn=conn)[0]["total_n"]), page_from(request.args))
        rows = db.fetch_all(_LIST + w + _ORDER, dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    for r in rows:
        r["_url"] = url_for("modules.audit_detail", aid=r["audit_id"])
        r["action_date"] = fmt_ts(r["action_date"])
        r["who"] = r["username"] or "Unknown (no application user set)"
        r["source"] = "application" if (r["action_description"] or "").startswith("[app]") else "Oracle trigger"
    cols = [dict(key="audit_id", label="Audit no.", kind="link"), dict(key="action_date", label="When"), dict(key="who", label="User"),
            dict(key="action_type", label="Action", kind="badge"), dict(key="table_name", label="Table"), dict(key="record_id", label="Record"),
            dict(key="old_short", label="Previous value", kind="long"), dict(key="new_short", label="New value", kind="long"), dict(key="source", label="Logged by")]
    filters = [dict(name="table", label="Table", type="select", value=f["table"].upper(), options=[(t, t) for t in tables]),
               dict(name="action", label="Action", type="select", value=f["action"], options=[(a, a.title()) for a in ACTIONS]),
               dict(name="user", label="User", type="select", value=f["user"], options=users),
               dict(name="record", label="Record no.", type="text", value=f["record"]),
               dict(name="dfrom", label="From date", type="date", value=f["dfrom"]), dict(name="dto", label="To date", type="date", value=f["dto"]),
               dict(name="text", label="Text in values", type="text", value=f["text"])]
    return render_template("list.html", title="Audit history", active="audit", subtitle="Who changed what, and when (read-only).",
                           tags=[("AUDIT_HISTORY", "tag-live")], filters=filters, cols=cols, rows=rows, pager_obj=pager,
                           notes=["Changes to inspections, findings and corrective actions are recorded by Oracle triggers. Schedules, checklist items, follow-ups, "
                                  "risk assessments, approvals and user changes are recorded by the application. A user shown as Unknown means no application user "
                                  "was set on the database session (for example, changes made directly in SQL Developer)."])


@modules_bp.route("/audit/<int:aid>")
@access(ADMIN, SUPERVISOR)
def audit_detail(aid):
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_ONE, {"aid": aid}, conn=conn)
    if not rows:
        abort(404)
    d = rows[0]
    kv = [("Audit no.", d["audit_id"], "text"), ("When", fmt_ts(d["action_date"]), "text"),
          ("User", f"{d['full_name']} ({d['username']})" if d["username"] else "Unknown (no application user set)", "text"),
          ("Action", d["action_type"], "badge"), ("Table", d["table_name"], "text"), ("Record", d["record_id"], "text"),
          ("Description", d["action_description"], "long"), ("Previous value", d["old_value"], "long"), ("New value", d["new_value"], "long")]
    return render_template("detail.html", title=f"Audit entry #{aid}", active="audit", kv=kv, subtitle="Audit record (read-only).",
                           back_url=url_for("modules.audit"))
