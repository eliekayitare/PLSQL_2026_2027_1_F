"""Admin data, read through the SIGNED-IN user's connection (Phase 11).

Never cached: the V_APP_* admin views return rows only when the role of the
user signed in on THIS session holds the right action (ROLE_PERMISSIONS),
and an admin must see a change at once. The audit trail is read through
TIS_AUDIT_PKG.audit_trail, which checks VIEW_AUDIT_LOG itself.
"""

from __future__ import annotations

import oracledb
import pandas as pd

from database.calls import BusinessError, business_error
from webapp.squad_data import _rows

S = "tactical_admin"
AUDITED_TABLES = ["BUSINESS_RULES", "APP_USERS", "ROLE_PERMISSIONS", "INJURIES", "FITNESS_ASSESSMENTS",
                  "SCOUT_REPORTS", "LINEUPS", "LINEUP_PLAYERS", "SUSPENSIONS", "ALERTS", "PLAYERS"]


def business_rules(conn) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT rule_code, rule_value, min_value, max_value, unit, description, is_active, updated_by, updated_at
        FROM   {S}.v_app_business_rules ORDER BY rule_code""")


def users(conn) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT user_id, username, full_name, role_code, team_name, status, failed_attempts, locked_until,
               last_login_at, password_changed_at, created_at
        FROM   {S}.v_app_users ORDER BY role_code, username""")


def login_history(conn, limit: int = 200) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT attempted_at, username_attempted, full_name, role_code, success, failure_reason
        FROM   {S}.v_app_login_history ORDER BY login_id DESC FETCH FIRST :n ROWS ONLY""", n=limit)


def etl_runs(conn) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT run_id, source, status, started_at, finished_at, rows_read, rows_loaded, rows_rejected,
               balanced, triggered_by, error_message
        FROM   {S}.v_app_etl_runs ORDER BY run_id DESC""")


def reject_summary(conn) -> pd.DataFrame:
    """Rejected rows per run and reason (the table itself holds tens of thousands)."""
    return _rows(conn, f"""
        SELECT run_id, source, reason_code, MIN(reason_text) AS example_reason, COUNT(*) AS rows_rejected
        FROM   {S}.v_app_rejected_records
        GROUP  BY run_id, source, reason_code ORDER BY run_id DESC, rows_rejected DESC""")


def rejected_rows(conn, run_id: int, reason_code: str, limit: int = 100) -> pd.DataFrame:
    return _rows(conn, f"""
        SELECT source_file, source_line, target_table, reason_text, raw_record_start
        FROM   {S}.v_app_rejected_records WHERE run_id = :r AND reason_code = :c
        ORDER  BY source_file, source_line FETCH FIRST :n ROWS ONLY""", r=run_id, c=reason_code, n=limit)


def audit_trail(conn, table: str | None, rows: int) -> pd.DataFrame:
    """Latest audit entries (TIS_AUDIT_PKG checks VIEW_AUDIT_LOG). Raises BusinessError if refused."""
    with conn.cursor() as cur:
        try:
            rc = cur.callfunc(f"{S}.tis_audit_pkg.audit_trail", oracledb.DB_TYPE_CURSOR, [table, rows])
        except oracledb.DatabaseError as exc:
            refused = business_error(exc)
            if refused:
                raise refused from None
            raise
        cols = [d[0].lower() for d in rc.description]
        data = [[v.read() if isinstance(v, oracledb.LOB) else v for v in r] for r in rc.fetchall()]
    return pd.DataFrame(data, columns=cols)


__all__ = ["BusinessError", "AUDITED_TABLES", "business_rules", "users", "login_history", "etl_runs",
           "reject_summary", "rejected_rows", "audit_trail"]
