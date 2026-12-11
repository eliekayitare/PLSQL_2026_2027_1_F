"""Notification helpers (INSPECTION_NOTIFICATIONS has no Oracle trigger; the app writes and audits them)."""
import db

INSERT_NOTIFICATION = """
INSERT INTO inspection_notifications (user_id, notification_type, notification_message, related_inspection_id,
                                      related_action_id, notification_status, created_at)
VALUES (:usr_id, :ntype, :msg, :iid, :aid, 'UNREAD', SYSTIMESTAMP)"""

UNREAD_COUNT = """
SELECT COUNT(*) AS total_n FROM inspection_notifications WHERE user_id = :usr_id AND notification_status = 'UNREAD'"""

ROLE_USERS = """
SELECT u.user_id FROM app_users u JOIN app_roles r ON r.role_id = u.role_id
WHERE u.is_active = 'Y' AND UPPER(TRIM(r.role_name)) = :role_name"""


def send(conn, user_id, ntype, message, inspection_id=None, action_id=None):
    db.execute(conn, INSERT_NOTIFICATION, {"usr_id": user_id, "ntype": ntype, "msg": message[:1000],
                                           "iid": inspection_id, "aid": action_id})


def send_to_role(conn, role_name, ntype, message, inspection_id=None):
    for r in db.fetch_all(ROLE_USERS, {"role_name": role_name}, conn=conn):
        send(conn, r["user_id"], ntype, message, inspection_id=inspection_id)


def unread_count(user_id):
    try:
        rows = db.fetch_all(UNREAD_COUNT, {"usr_id": user_id})
        return int(rows[0]["total_n"]) if rows else 0
    except Exception:
        return None


CATALOG = {"notification_insert": INSERT_NOTIFICATION, "unread_count": UNREAD_COUNT, "role_users": ROLE_USERS}
