"""Oracle PL/SQL and read-only view service layer used by Flask blueprints."""

from __future__ import annotations

from typing import Any

import oracledb

from python.app.auth import hash_password, verify_password
from python.assistant.service import ask_aquatrack
from python.db import get_app_connection, map_oracle_error


class AquaTrackError(Exception):
    """User-safe error mapped from Oracle PL/SQL ORA-20xxx exceptions."""


def _rows_to_dicts(cur: oracledb.Cursor) -> list[dict[str, Any]]:
    cols = [d[0].lower() for d in cur.description]
    return [dict(zip(cols, row)) for row in cur.fetchall()]


class OracleService:
    """Encapsulates all view reads and PL/SQL package calls via AQUATRACK_APP."""

    def authenticate_user(self, email: str, password: str) -> dict[str, Any]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                p_user_id = cur.var(int)
                p_role_code = cur.var(str, 30)
                p_district_id = cur.var(int)
                p_district_name = cur.var(str, 80)
                p_full_name = cur.var(str, 120)
                p_pwd_hash = cur.var(str, 255)
                p_is_active = cur.var(str, 10)
                p_data_origin = cur.var(str, 20)
                try:
                    cur.callproc(
                        "aquatrack.pkg_security.get_login_account",
                        [
                            email.strip(),
                            p_user_id,
                            p_role_code,
                            p_district_id,
                            p_district_name,
                            p_full_name,
                            p_pwd_hash,
                            p_is_active,
                            p_data_origin,
                        ],
                    )
                except oracledb.DatabaseError as exc:
                    raise AquaTrackError(map_oracle_error(exc)) from exc

        stored_hash = p_pwd_hash.getvalue() or ""
        if not verify_password(stored_hash, password):
            raise AquaTrackError("Invalid email or password.")
        is_active = (p_is_active.getvalue() or "N").strip().upper()
        if is_active != "Y":
            raise AquaTrackError("Your account is inactive. Contact an administrator.")

        return {
            "user_id": int(p_user_id.getvalue()),
            "role_code": (p_role_code.getvalue() or "").strip(),
            "district_id": p_district_id.getvalue(),
            "district_name": (p_district_name.getvalue() or "").strip() or None,
            "full_name": (p_full_name.getvalue() or "").strip(),
            "data_origin": (p_data_origin.getvalue() or "").strip(),
        }

    def get_dashboard_data(self) -> dict[str, Any]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    """
                    SELECT COUNT(*) AS total_points,
                           COUNT(CASE WHEN imported_status = 'NON_FUNCTIONAL' THEN 1 END) AS nf_count,
                           COUNT(CASE WHEN imported_status <> 'UNKNOWN' THEN 1 END) AS known_count,
                           COUNT(CASE WHEN imported_status = 'FUNCTIONAL' THEN 1 END) AS func_count,
                           COUNT(CASE WHEN imported_status = 'PARTIAL' THEN 1 END) AS partial_count,
                           COUNT(CASE WHEN imported_status = 'UNKNOWN' THEN 1 END) AS unknown_count
                      FROM aquatrack.v_water_points_all
                    """
                )
                summary = _rows_to_dicts(cur)[0]

                cur.execute("SELECT COUNT(*) FROM aquatrack.v_ai_open_requests")
                open_requests = int(cur.fetchone()[0])

                cur.execute("SELECT COUNT(*) FROM aquatrack.v_ai_alerts WHERE is_resolved = 'N'")
                unresolved_alerts = int(cur.fetchone()[0])

                cur.execute(
                    """
                    SELECT district_name, total_points, non_functional_count, non_functional_rate_pct
                      FROM aquatrack.v_ai_district_summary
                     WHERE total_points > 0
                     ORDER BY total_points DESC, district_name
                     FETCH FIRST 10 ROWS ONLY
                    """
                )
                top_districts = _rows_to_dicts(cur)

                cur.execute(
                    """
                    SELECT point_id, source_code, point_name, district_name,
                           water_source_type, install_year, model_name, risk_score, data_origin
                      FROM aquatrack.v_ai_predictions
                     ORDER BY risk_score DESC, point_id
                     FETCH FIRST 10 ROWS ONLY
                    """
                )
                top_risk_points = _rows_to_dicts(cur)

                cur.execute(
                    """
                    SELECT table_name, data_origin, record_count
                      FROM aquatrack.v_records_by_origin
                     ORDER BY table_name, data_origin
                    """
                )
                origin_counts = _rows_to_dicts(cur)

                cur.execute(
                    """
                    SELECT verified_row_count, finished_at, download_date
                      FROM aquatrack.v_app_load_runs
                     WHERE status = 'COMPLETED'
                     ORDER BY load_run_id DESC
                     FETCH FIRST 1 ROW ONLY
                    """
                )
                refresh_rows = _rows_to_dicts(cur)

        known = summary["known_count"] or 0
        nf_rate = round((summary["nf_count"] or 0) * 100.0 / known, 2) if known else 0.0
        verified_row_count = int(refresh_rows[0]["verified_row_count"]) if refresh_rows else 0
        last_refresh = None
        if refresh_rows and refresh_rows[0].get("finished_at") is not None:
            fin = refresh_rows[0]["finished_at"]
            last_refresh = fin.strftime("%Y-%m-%d %H:%M") if hasattr(fin, "strftime") else str(fin)

        return {
            "total_points": summary["total_points"] or 0,
            "verified_row_count": verified_row_count,
            "last_refresh": last_refresh,
            "non_functional_rate_pct": nf_rate,
            "open_requests": open_requests,
            "unresolved_alerts": unresolved_alerts,
            "status_counts": {
                "FUNCTIONAL": summary["func_count"] or 0,
                "PARTIAL": summary["partial_count"] or 0,
                "NON_FUNCTIONAL": summary["nf_count"] or 0,
                "UNKNOWN": summary["unknown_count"] or 0,
            },
            "top_districts": top_districts,
            "top_risk_points": top_risk_points,
            "origin_counts": origin_counts,
        }

    def list_filter_options(self) -> dict[str, list[dict[str, Any]]]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT district_id, district_name, province_name FROM aquatrack.v_app_districts ORDER BY district_name")
                districts = _rows_to_dicts(cur)
                cur.execute("SELECT type_id, type_code, label FROM aquatrack.v_app_source_types ORDER BY label")
                source_types = _rows_to_dicts(cur)
                cur.execute("SELECT status_id, code, label FROM aquatrack.v_app_statuses ORDER BY status_id")
                statuses = _rows_to_dicts(cur)
        return {"districts": districts, "source_types": source_types, "statuses": statuses}

    def list_points(
        self,
        q: str = "",
        district: str = "",
        source_type: str = "",
        status: str = "",
        origin: str = "",
        page: int = 1,
        per_page: int = 50,
    ) -> dict[str, Any]:
        clauses: list[str] = ["1 = 1"]
        params: dict[str, Any] = {}
        if q.strip():
            clauses.append("(UPPER(source_code) LIKE :q OR UPPER(NVL(point_name, '')) LIKE :q)")
            params["q"] = f"%{q.strip().upper()}%"
        if district.strip():
            clauses.append("district_name = :district")
            params["district"] = district.strip()
        if source_type.strip():
            clauses.append("source_type_code = :source_type")
            params["source_type"] = source_type.strip()
        if status.strip():
            clauses.append("effective_status = :status")
            params["status"] = status.strip()
        if origin.strip():
            clauses.append("data_origin = :origin")
            params["origin"] = origin.strip()

        where_sql = " AND ".join(clauses)
        offset = max(page - 1, 0) * per_page

        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(f"SELECT COUNT(*) FROM aquatrack.v_water_points_all WHERE {where_sql}", params)
                total = int(cur.fetchone()[0])

                paged_params = {**params, "offset_rows": offset, "limit_rows": per_page}
                cur.execute(
                    f"""
                    SELECT point_id, source_code, point_name, district_name, province_name,
                           source_type_label, imported_status, reported_status, effective_status,
                           install_year, data_origin
                      FROM aquatrack.v_water_points_all
                     WHERE {where_sql}
                     ORDER BY point_id DESC
                    OFFSET :offset_rows ROWS FETCH NEXT :limit_rows ROWS ONLY
                    """,
                    paged_params,
                )
                rows = _rows_to_dicts(cur)

        total_pages = max((total + per_page - 1) // per_page, 1)
        return {"rows": rows, "total": total, "page": page, "total_pages": total_pages}

    def get_repair_priority(
        self,
        district: str = "",
        source_type: str = "",
        page: int = 1,
        per_page: int = 50,
        paginate: bool = True,
    ) -> dict[str, Any]:
        """Rank water points by open maintenance requests, non-functional status, and risk score."""
        clauses: list[str] = ["1 = 1"]
        params: dict[str, Any] = {}
        if district.strip():
            clauses.append("wp.district_name = :district")
            params["district"] = district.strip()
        if source_type.strip():
            clauses.append("wp.source_type_code = :source_type")
            params["source_type"] = source_type.strip()

        where_sql = " AND ".join(clauses)
        order_sql = """
            CASE WHEN req.request_id IS NOT NULL THEN 1 ELSE 0 END DESC,
            CASE wp.effective_status
                 WHEN 'NON_FUNCTIONAL' THEN 3
                 WHEN 'PARTIAL' THEN 2
                 WHEN 'UNKNOWN' THEN 1
                 ELSE 0
            END DESC,
            NVL(req.days_open, 0) DESC,
            NVL(pr.risk_score, 0) DESC,
            wp.point_id ASC
        """

        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    f"""
                    SELECT COUNT(*) AS total_cnt,
                           COUNT(CASE WHEN req.request_id IS NOT NULL THEN 1 END) AS open_req_cnt,
                           COUNT(CASE WHEN wp.effective_status = 'NON_FUNCTIONAL' THEN 1 END) AS nf_cnt
                      FROM aquatrack.v_water_points_all wp
                      LEFT JOIN aquatrack.v_ai_open_requests req ON req.point_id = wp.point_id
                     WHERE {where_sql}
                    """,
                    params,
                )
                cnt_row = cur.fetchone()
                total = int(cnt_row[0])
                open_req_cnt = int(cnt_row[1])
                nf_cnt = int(cnt_row[2])

                select_sql = f"""
                    SELECT wp.point_id, wp.source_code, wp.point_name, wp.district_name,
                           wp.province_name, wp.source_type_code, wp.source_type_label,
                           wp.effective_status, wp.install_year, wp.latitude, wp.longitude,
                           wp.data_origin, req.request_id, req.status AS open_request_status,
                           req.days_open, pr.risk_score
                      FROM aquatrack.v_water_points_all wp
                      LEFT JOIN aquatrack.v_ai_open_requests req ON req.point_id = wp.point_id
                      LEFT JOIN aquatrack.v_ai_predictions pr ON pr.point_id = wp.point_id
                     WHERE {where_sql}
                     ORDER BY {order_sql}
                """
                if paginate:
                    offset = max(page - 1, 0) * per_page
                    paged_params = {**params, "offset_rows": offset, "limit_rows": per_page}
                    cur.execute(
                        select_sql + "\nOFFSET :offset_rows ROWS FETCH NEXT :limit_rows ROWS ONLY",
                        paged_params,
                    )
                else:
                    cur.execute(select_sql, params)
                rows = _rows_to_dicts(cur)

        for r in rows:
            if r.get("risk_score") is not None:
                r["risk_score"] = float(r["risk_score"])
            if r.get("days_open") is not None:
                r["days_open"] = float(r["days_open"])
            if r.get("latitude") is not None:
                r["latitude"] = float(r["latitude"])
            if r.get("longitude") is not None:
                r["longitude"] = float(r["longitude"])

        total_pages = max((total + per_page - 1) // per_page, 1) if paginate else 1
        return {
            "rows": rows,
            "total": total,
            "open_request_points": open_req_cnt,
            "non_functional_points": nf_cnt,
            "page": page,
            "per_page": per_page,
            "total_pages": total_pages,
        }

    def get_map_points(
        self,
        district: str = "",
        source_type: str = "",
        status: str = "",
    ) -> list[dict[str, Any]]:
        """Return water point coordinates and status metadata for map visualization."""
        clauses: list[str] = ["latitude IS NOT NULL", "longitude IS NOT NULL"]
        params: dict[str, Any] = {}
        if district.strip():
            clauses.append("district_name = :district")
            params["district"] = district.strip()
        if source_type.strip():
            clauses.append("source_type_code = :source_type")
            params["source_type"] = source_type.strip()
        if status.strip():
            clauses.append("effective_status = :status")
            params["status"] = status.strip()

        where_sql = " AND ".join(clauses)
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    f"""
                    SELECT point_id, source_code, point_name, district_name, province_name,
                           source_type_label, effective_status, install_year,
                           latitude, longitude, data_origin
                      FROM aquatrack.v_water_points_all
                     WHERE {where_sql}
                     ORDER BY point_id
                    """,
                    params,
                )
                rows = _rows_to_dicts(cur)

        for r in rows:
            r["latitude"] = float(r["latitude"])
            r["longitude"] = float(r["longitude"])
        return rows

    def get_point_detail(self, point_id: int) -> dict[str, Any] | None:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT * FROM aquatrack.v_water_points_all WHERE point_id = :pid", {"pid": point_id})
                pts = _rows_to_dicts(cur)
                if not pts:
                    return None
                point = pts[0]

                cur.execute(
                    "SELECT model_name, run_id, risk_score, created_at FROM aquatrack.v_ai_predictions WHERE point_id = :pid",
                    {"pid": point_id},
                )
                preds = _rows_to_dicts(cur)

                cur.execute(
                    "SELECT * FROM aquatrack.v_app_requests WHERE point_id = :pid ORDER BY opened_at DESC",
                    {"pid": point_id},
                )
                requests_list = _rows_to_dicts(cur)

                cur.execute(
                    "SELECT * FROM aquatrack.v_app_alerts WHERE point_id = :pid ORDER BY created_at DESC",
                    {"pid": point_id},
                )
                alerts = _rows_to_dicts(cur)

                cur.execute(
                    """
                    SELECT audit_id, action, old_value, new_value, app_user_name, db_user, changed_at
                      FROM aquatrack.v_app_audit_log
                     WHERE table_name = 'WATER_POINT' AND record_id = :pid
                     ORDER BY changed_at DESC, audit_id DESC
                    """,
                    {"pid": point_id},
                )
                audits = _rows_to_dicts(cur)

        return {
            "point": point,
            "prediction": preds[0] if preds else None,
            "requests": requests_list,
            "alerts": alerts,
            "audits": audits,
        }

    def register_point(
        self,
        user_id: int,
        district_id: int,
        type_id: int,
        point_name: str,
        install_year: int,
        latitude: float,
        longitude: float,
    ) -> int:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                p_out = cur.var(int)
                try:
                    cur.callproc(
                        "aquatrack.pkg_points.register_point",
                        [
                            user_id,
                            district_id,
                            type_id,
                            point_name,
                            install_year,
                            latitude,
                            longitude,
                            "APP_SUBMISSION",
                            p_out,
                        ],
                    )
                    conn.commit()
                    return int(p_out.getvalue())
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def set_reported_status(self, admin_id: int, point_id: int, status_code: str, reason: str) -> None:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                try:
                    cur.callproc(
                        "aquatrack.pkg_points.set_reported_status",
                        [admin_id, point_id, status_code, reason],
                    )
                    conn.commit()
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def list_points_for_request_form(
        self,
        district_id: int | None = None,
        selected_point_id: int | None = None,
    ) -> list[dict[str, Any]]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                if district_id is not None:
                    cur.execute(
                        """
                        SELECT point_id, source_code, point_name, district_id, district_name, effective_status, data_origin
                          FROM (
                              SELECT point_id, source_code, point_name, district_id, district_name, effective_status, data_origin,
                                     1 AS grp,
                                     CASE WHEN point_id = :sel_pid THEN 0 WHEN data_origin <> 'WPDX_IMPORT' THEN 1 ELSE 2 END AS prio
                                FROM aquatrack.v_water_points_all
                               WHERE district_id = :did OR point_id = :sel_pid
                               ORDER BY prio, point_id DESC
                               FETCH FIRST 150 ROWS ONLY
                          )
                        UNION ALL
                        SELECT point_id, source_code, point_name, district_id, district_name, effective_status, data_origin
                          FROM (
                              SELECT point_id, source_code, point_name, district_id, district_name, effective_status, data_origin
                                FROM aquatrack.v_water_points_all
                               WHERE district_id <> :did AND point_id <> :sel_pid
                               ORDER BY district_name, point_id DESC
                               FETCH FIRST 50 ROWS ONLY
                          )
                        """,
                        {"did": district_id, "sel_pid": selected_point_id or -1},
                    )
                else:
                    cur.execute(
                        """
                        SELECT point_id, source_code, point_name, district_id, district_name, effective_status, data_origin
                          FROM aquatrack.v_water_points_all
                         ORDER BY CASE WHEN point_id = :sel_pid THEN 0 WHEN data_origin <> 'WPDX_IMPORT' THEN 1 ELSE 2 END,
                                  district_name, point_id DESC
                         FETCH FIRST 200 ROWS ONLY
                        """,
                        {"sel_pid": selected_point_id or -1},
                    )
                return _rows_to_dicts(cur)

    def open_request(self, user_id: int, point_id: int, description: str) -> int:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                p_out = cur.var(int)
                try:
                    cur.callproc(
                        "aquatrack.pkg_requests.open_request",
                        [user_id, point_id, description, "APP_SUBMISSION", p_out],
                    )
                    conn.commit()
                    return int(p_out.getvalue())
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def list_requests_board(self, role_code: str, district_id: int | None) -> dict[str, Any]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                if role_code == "ADMIN":
                    cur.execute("SELECT * FROM aquatrack.v_app_requests ORDER BY opened_at DESC FETCH FIRST 100 ROWS ONLY")
                elif role_code == "TECHNICIAN" and district_id is not None:
                    cur.execute(
                        "SELECT * FROM aquatrack.v_app_requests WHERE district_id = :did ORDER BY opened_at DESC",
                        {"did": district_id},
                    )
                else:
                    cur.execute(
                        "SELECT * FROM aquatrack.v_app_requests WHERE district_id = :did ORDER BY opened_at DESC",
                        {"did": district_id or -1},
                    )
                requests_rows = _rows_to_dicts(cur)

                cur.execute(
                    """
                    SELECT user_id, full_name, district_id, district_name
                      FROM aquatrack.v_app_users
                     WHERE role_code = 'TECHNICIAN' AND is_active = 'Y'
                     ORDER BY full_name
                    """
                )
                technicians = _rows_to_dicts(cur)
        return {"requests": requests_rows, "technicians": technicians}

    def assign_technician(self, actor_id: int, request_id: int, technician_id: int) -> None:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                try:
                    cur.callproc("aquatrack.pkg_requests.assign_technician", [actor_id, request_id, technician_id])
                    conn.commit()
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def close_request(self, technician_id: int, request_id: int, closing_note: str) -> None:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                try:
                    cur.callproc("aquatrack.pkg_requests.close_request", [technician_id, request_id, closing_note])
                    conn.commit()
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def resolve_alert(self, user_id: int, alert_id: int) -> None:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                try:
                    cur.callproc("aquatrack.pkg_requests.resolve_alert", [user_id, alert_id])
                    conn.commit()
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def list_users(self) -> list[dict[str, Any]]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT * FROM aquatrack.v_app_users ORDER BY user_id")
                return _rows_to_dicts(cur)

    def create_user(
        self,
        admin_id: int,
        role_code: str,
        district_id: int | None,
        full_name: str,
        email: str,
        plain_password: str,
    ) -> int:
        if len(plain_password or "") < 8:
            raise AquaTrackError("Password must be at least 8 characters.")
        if not (full_name or "").strip() or not (email or "").strip():
            raise AquaTrackError("Full name and email address are required.")
        pwd_hash = hash_password(plain_password)
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                p_out = cur.var(int)
                try:
                    cur.callproc(
                        "aquatrack.pkg_security.create_user",
                        [
                            admin_id,
                            role_code.strip().upper(),
                            district_id,
                            full_name.strip(),
                            email.strip().lower(),
                            pwd_hash,
                            "APP_SUBMISSION",
                            p_out,
                        ],
                    )
                    conn.commit()
                    return int(p_out.getvalue())
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    if "ORA-00001" in str(exc):
                        raise AquaTrackError("An account with that email address already exists.") from exc
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def set_user_active(self, admin_id: int, target_user_id: int, is_active: str) -> None:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                try:
                    cur.callproc("aquatrack.pkg_security.set_user_active", [admin_id, target_user_id, is_active])
                    conn.commit()
                except oracledb.DatabaseError as exc:
                    conn.rollback()
                    raise AquaTrackError(map_oracle_error(exc)) from exc

    def list_audit_log(self, table_name: str = "", app_user: str = "") -> list[dict[str, Any]]:
        clauses = ["1 = 1"]
        params: dict[str, Any] = {}
        if table_name.strip():
            clauses.append("table_name = :tbl")
            params["tbl"] = table_name.strip().upper()
        if app_user.strip():
            clauses.append("UPPER(NVL(app_user_name, db_user)) LIKE :usr")
            params["usr"] = f"%{app_user.strip().upper()}%"

        where_sql = " AND ".join(clauses)
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute(
                    f"""
                    SELECT * FROM aquatrack.v_app_audit_log
                     WHERE {where_sql}
                     ORDER BY changed_at DESC, audit_id DESC
                     FETCH FIRST 150 ROWS ONLY
                    """,
                    params,
                )
                return _rows_to_dicts(cur)

    def get_load_report(self, reason_filter: str = "") -> dict[str, Any]:
        with get_app_connection() as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT * FROM aquatrack.v_app_load_runs ORDER BY load_run_id DESC")
                runs = _rows_to_dicts(cur)

                cur.execute(
                    """
                    SELECT reason_code, COUNT(*) AS cnt
                      FROM aquatrack.v_app_rejected_rows
                     GROUP BY reason_code
                     ORDER BY cnt DESC
                    """
                )
                reason_counts = _rows_to_dicts(cur)

                params: dict[str, Any] = {}
                where_sql = ""
                if reason_filter.strip():
                    where_sql = "WHERE reason_code = :rc"
                    params["rc"] = reason_filter.strip().upper()
                cur.execute(
                    f"""
                    SELECT * FROM aquatrack.v_app_rejected_rows
                    {where_sql}
                     ORDER BY reject_id DESC
                     FETCH FIRST 100 ROWS ONLY
                    """,
                    params,
                )
                rejected_rows = _rows_to_dicts(cur)
        return {"runs": runs, "reason_counts": reason_counts, "rejected_rows": rejected_rows}

    def ask_question(self, raw_question: str, session_id: str) -> dict[str, Any]:
        return ask_aquatrack(raw_question=raw_question, session_id=session_id)
