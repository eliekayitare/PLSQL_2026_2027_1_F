"""Application-level audit rows for tables that have NO Oracle audit trigger
(schedules, checklist, follow-ups, risk assessments, approvals, users, inspector registration).
INSPECTIONS, INSPECTION_FINDINGS and CORRECTIVE_ACTIONS are audited by the existing Oracle triggers, so
the application never duplicates those. Rows written here are marked '[app]' in the description."""
import db

_SQL = """
INSERT INTO audit_history (audit_id, user_id, action_type, table_name, record_id, old_value, new_value,
                           action_description, action_date)
VALUES (audit_history_seq.NEXTVAL, :usr_id, :atype, :tname, :rid, :old_v, :new_v, :descr, SYSTIMESTAMP)"""


def log(conn, user, action_type, table_name, record_id, new_value=None, old_value=None, description=None):
    db.execute(conn, _SQL, {
        "usr_id": user["user_id"], "atype": action_type, "tname": table_name,
        "rid": record_id, "old_v": (old_value or None) and old_value[:2000],
        "new_v": (new_value or None) and new_value[:2000],
        "descr": ("[app] " + (description or f"{action_type} on {table_name}"))[:1000],
    })


CATALOG = {"audit_insert": _SQL}
