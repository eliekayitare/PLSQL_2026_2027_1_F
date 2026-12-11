"""Small shared lookups used by several modules."""
import db

INSPECTOR_FOR_USER = """
SELECT n.inspector_id, n.employee_number, n.inspector_status
FROM inspectors n WHERE n.user_id = :usr_id"""

ACTIVE_INSPECTORS = """
SELECT n.inspector_id, u.full_name, n.employee_number
FROM inspectors n JOIN app_users u ON u.user_id = n.user_id
WHERE n.inspector_status = 'ACTIVE' AND u.is_active = 'Y'
ORDER BY u.full_name"""

ESTABLISHMENT_BY_ID = "SELECT x.establishment_id, x.source_record_id FROM establishments x WHERE x.establishment_id = :eid"

INSPECTION_BASIC = """
SELECT i.inspection_id, i.establishment_id, i.inspector_id, i.inspection_status, i.overall_result,
       i.inspection_date, i.approved_by, n.user_id AS inspector_user_id
FROM inspections i JOIN inspectors n ON n.inspector_id = i.inspector_id
WHERE i.inspection_id = :iid"""

CATALOG = {"inspector_for_user": INSPECTOR_FOR_USER, "active_inspectors": ACTIVE_INSPECTORS,
           "establishment_by_id": ESTABLISHMENT_BY_ID, "inspection_basic": INSPECTION_BASIC}


def my_inspector(conn, user):
    rows = db.fetch_all(INSPECTOR_FOR_USER, {"usr_id": user["user_id"]}, conn=conn)
    return rows[0] if rows and str(rows[0]["inspector_status"]).upper() == "ACTIVE" else None


def active_inspectors(conn):
    return db.fetch_all(ACTIVE_INSPECTORS, conn=conn)


def establishment(conn, eid):
    rows = db.fetch_all(ESTABLISHMENT_BY_ID, {"eid": eid}, conn=conn)
    return rows[0] if rows else None


def inspection_basic(conn, iid):
    rows = db.fetch_all(INSPECTION_BASIC, {"iid": iid}, conn=conn)
    return rows[0] if rows else None
