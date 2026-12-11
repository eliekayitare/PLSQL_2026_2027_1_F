"""A. Establishments - read-only browsing of the 2017 census data (ESTABLISHMENTS_CLEAN).
ESTABLISHMENTS.ESTABLISHMENT_ID is the key used by inspections (foreign key), so it is the ID shown and linked.
Registration of new establishments is intentionally NOT implemented (it would require writing to CENSUS_STAGING)."""
import re

from flask import abort, flash, g, render_template, request, url_for

import db
from auth.roles import ALL_ROLES
from core import cache
from core.paging import Pager, page_from
from core.perms import can
from modules.bp import modules_bp
from modules.common import access, args_clean, n

_FROM_FULL = """
FROM establishments x
JOIN establishments_clean e ON e.source_record_id = x.source_record_id
LEFT JOIN census_staging s ON s.source_record_id = x.source_record_id"""
_COUNT_SIMPLE = "SELECT COUNT(*) AS total_n FROM establishments_clean e"
_COUNT_FULL = "SELECT COUNT(*) AS total_n" + _FROM_FULL
_LIST = """
SELECT x.establishment_id, e.source_record_id, e.province_code, e.district_code, e.economic_activity_code,
       e.working_status_code, s.size2""" + _FROM_FULL

_OPT = {
    "province": "SELECT NVL(TRIM(province_code), '(blank)') AS code, COUNT(*) AS cnt FROM establishments_clean "
                "GROUP BY NVL(TRIM(province_code), '(blank)') ORDER BY 1",
    "district": "SELECT NVL(TRIM(district_code), '(blank)') AS code, COUNT(*) AS cnt FROM establishments_clean "
                "GROUP BY NVL(TRIM(district_code), '(blank)') ORDER BY 1",
    "size": "SELECT NVL(TRIM(s.size2), '(blank)') AS code, COUNT(*) AS cnt FROM establishments_clean e "
            "LEFT JOIN census_staging s ON s.source_record_id = e.source_record_id "
            "GROUP BY NVL(TRIM(s.size2), '(blank)') ORDER BY 1",
}

_DETAIL = """
SELECT x.establishment_id, e.source_record_id, e.province_code, e.district_code, e.village_type_code,
       e.working_place_code, e.working_status_code, e.manager_sex_code, e.manager_age, e.start_month, e.start_year,
       e.economic_activity_code, e.institutional_sector_code, e.legal_status_code, e.establishment_type_code,
       s.size2, s.total_workers""" + _FROM_FULL + " WHERE x.establishment_id = :eid"

_RELATED = """
SELECT i.inspection_id, i.inspection_type, i.scheduled_date, i.inspection_status, i.overall_result,
       (SELECT r.risk_level FROM risk_assessments r WHERE r.inspection_id = i.inspection_id
         ORDER BY r.assessed_at DESC NULLS LAST, r.assessment_id DESC FETCH FIRST 1 ROWS ONLY) AS latest_risk
FROM inspections i WHERE i.establishment_id = :eid ORDER BY i.scheduled_date DESC, i.inspection_id DESC"""

CATALOG = {"est_count_simple": _COUNT_SIMPLE, "est_count_full": _COUNT_FULL, "est_detail": _DETAIL, "est_related": _RELATED,
           **{f"est_opt_{k}": v for k, v in _OPT.items()}}


def _code_sort(rows):
    return sorted(rows, key=lambda r: (len(str(r["code"])), str(r["code"])))


def _options(conn):
    def load():
        return {k: [(r["code"], f"{r['code']} ({n(r['cnt']):,})") for r in _code_sort(db.fetch_all(sql, conn=conn))]
                for k, sql in _OPT.items()}
    return cache.get_or_load("est_options", 3600, load)[0]


def build_query(f):
    """Returns (count_sql, list_sql, binds, error). Every user value is a bind variable."""
    where, binds, need_full, error = [], {}, False, None
    if f["q"]:
        if re.fullmatch(r"\d{1,12}", f["q"]):
            where.append("(x.establishment_id = :q_id1 OR e.source_record_id = :q_id2)")
            binds["q_id1"] = binds["q_id2"] = int(f["q"])
            need_full = True
        else:
            error = "Search accepts an establishment ID or a census record number (the census holds codes only, no names)."
    if f["province"]:
        where.append("NVL(TRIM(e.province_code), '(blank)') = :province"); binds["province"] = f["province"]
    if f["district"]:
        where.append("NVL(TRIM(e.district_code), '(blank)') = :district"); binds["district"] = f["district"]
    if f["activity"]:
        where.append("NVL(TRIM(e.economic_activity_code), '(blank)') = :activity"); binds["activity"] = f["activity"]
    if f["size"]:
        where.append("NVL(TRIM(s.size2), '(blank)') = :size_code"); binds["size_code"] = f["size"]; need_full = True
    w = (" WHERE " + " AND ".join(where)) if where else ""
    count_sql = (_COUNT_FULL if need_full else _COUNT_SIMPLE) + w
    return count_sql, _LIST + w + " ORDER BY x.establishment_id OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY", binds, error


@modules_bp.route("/establishments")
@access(*ALL_ROLES)
def establishments():
    f = args_clean(("q", "province", "district", "activity", "size"), 40)
    count_sql, list_sql, binds, error = build_query(f)
    rows, pager, opts = [], None, {"province": [], "district": [], "size": []}
    with db.app_connection(g.user["username"]) as conn:
        opts = _options(conn)
        if not error:
            total = n(db.fetch_all(count_sql, binds, conn=conn)[0]["total_n"])
            pager = Pager(total, page_from(request.args))
            rows = db.fetch_all(list_sql, dict(binds, off=pager.offset, lim=pager.per_page), conn=conn)
    for r in rows:
        r["_url"] = url_for("modules.establishment_detail", eid=r["establishment_id"])
        r["size2"] = (r["size2"] or "").strip() or None
    cols = [dict(key="establishment_id", label="Establishment ID", kind="link"),
            dict(key="province_code", label="Province code"), dict(key="district_code", label="District code"),
            dict(key="economic_activity_code", label="Activity code"), dict(key="size2", label="Size code (SIZE2)"),
            dict(key="working_status_code", label="Working status code")]
    filters = [dict(name="q", label="Search (establishment or census record no.)", type="text", value=f["q"], placeholder="e.g. 162812"),
               dict(name="province", label="Province code", type="select", options=opts["province"], value=f["province"]),
               dict(name="district", label="District code", type="select", options=opts["district"], value=f["district"]),
               dict(name="activity", label="Economic activity code", type="text", value=f["activity"], placeholder="exact code"),
               dict(name="size", label="Size code (SIZE2)", type="select", options=opts["size"], value=f["size"])]
    return render_template("list.html", title="Establishments", active="establishments",
                           subtitle="Registered commercial establishments from the Rwanda Establishment Census 2017 (ESTABLISHMENTS_CLEAN).",
                           tags=[("2017 CENSUS DATA", "tag-census")],
                           notes=["The census stores coded values only. Code descriptions are not in the database, so codes are shown as codes. "
                                  "Establishments have no name or address in the census data."],
                           filters=filters, cols=cols, rows=rows, pager_obj=pager, error=error)


@modules_bp.route("/establishments/<int:eid>")
@access(*ALL_ROLES)
def establishment_detail(eid):
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_DETAIL, {"eid": eid}, conn=conn)
        if not rows:
            abort(404)
        related = db.fetch_all(_RELATED, {"eid": eid}, conn=conn)
    d = rows[0]
    labels = [("Establishment ID", "establishment_id"), ("Census record ID", "source_record_id"), ("Province code", "province_code"),
              ("District code", "district_code"), ("Village type code", "village_type_code"), ("Working place code", "working_place_code"),
              ("Working status code", "working_status_code"), ("Manager sex code", "manager_sex_code"), ("Manager age", "manager_age"),
              ("Start month", "start_month"), ("Start year", "start_year"), ("Economic activity code", "economic_activity_code"),
              ("Institutional sector code", "institutional_sector_code"), ("Legal status code", "legal_status_code"),
              ("Establishment type code", "establishment_type_code"), ("Size code (SIZE2)", "size2"), ("Total workers (census)", "total_workers")]
    kv = [(lab, (str(d[k]).strip() if d.get(k) is not None else None), "text") for lab, k in labels]
    for r in related:
        r["_url"] = url_for("modules.inspection_detail", iid=r["inspection_id"])
    role = g.user["role_key"]
    buttons = []
    if can(role, "inspection.write"):
        buttons.append(dict(label="Create inspection", url=url_for("modules.inspection_new", establishment_id=eid), style="btn-primary"))
    if can(role, "schedule.manage"):
        buttons.append(dict(label="Schedule inspection", url=url_for("modules.schedule_new", establishment_id=eid), style="btn-primary"))
    sections = [dict(title="Inspections of this establishment", notes=["Inspection records (not census data)."],
                     cols=[dict(key="inspection_id", label="Inspection", kind="link"), dict(key="inspection_type", label="Type"),
                           dict(key="scheduled_date", label="Scheduled"), dict(key="inspection_status", label="Status", kind="badge"),
                           dict(key="overall_result", label="Result", kind="badge"), dict(key="latest_risk", label="Latest risk", kind="badge")],
                     rows=related, empty="No inspections recorded for this establishment.")]
    return render_template("detail.html", title=f"Establishment #{eid}", active="establishments", kv=kv, sections=sections,
                           subtitle="2017 census record (codes only; code descriptions are not stored in the database).",
                           badges=[("2017 CENSUS", "prog")], buttons=buttons, back_url=url_for("modules.establishments"))
