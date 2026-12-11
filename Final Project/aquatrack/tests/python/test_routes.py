"""Automated Flask route, role restriction, security cookie, and PL/SQL error display tests."""

from __future__ import annotations

from pathlib import Path
import sys

import pytest

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.app import create_app
from python.app.auth import hash_password, verify_password
from python.app.services import AquaTrackError
from python.db import ERROR_MESSAGES, map_oracle_error


class StubService:
    """In-memory stub simulating OracleService and PL/SQL business rule errors."""

    def authenticate_user(self, email: str, password: str):
        if email == "inactive@aquatrack.rw":
            raise AquaTrackError(ERROR_MESSAGES[20001])
        if password != "ValidPass123":
            raise AquaTrackError("Invalid email or password.")
        role = "ADMIN" if "admin" in email or "grader" in email else ("TECHNICIAN" if "tech" in email else "CITIZEN")
        return {
            "user_id": 10 if role == "ADMIN" else (2 if role == "TECHNICIAN" else 1),
            "role_code": role,
            "district_id": None if role == "ADMIN" else 5,
            "district_name": None if role == "ADMIN" else "Rulindo",
            "full_name": f"AquaTrack {role.title()}",
            "data_origin": "APP_SUBMISSION",
        }

    def get_dashboard_data(self):
        return {
            "total_points": 6108,
            "verified_row_count": 6114,
            "last_refresh": "2026-12-09 10:00",
            "non_functional_rate_pct": 34.94,
            "open_requests": 0,
            "unresolved_alerts": 1253,
            "status_counts": {"FUNCTIONAL": 3731, "PARTIAL": 241, "NON_FUNCTIONAL": 2136, "UNKNOWN": 0},
            "top_districts": [{"district_name": "Rulindo", "total_points": 2372, "non_functional_count": 900, "non_functional_rate_pct": 37.94}],
            "top_risk_points": [],
            "origin_counts": [{"table_name": "WATER_POINT", "data_origin": "WPDX_IMPORT", "record_count": 6108}],
        }

    def list_filter_options(self):
        return {
            "districts": [{"district_id": 5, "district_name": "Rulindo", "province_name": "Northern"}],
            "source_types": [{"type_id": 1, "type_code": "PROTECTED_WELL", "label": "Protected Well"}],
            "statuses": [{"status_id": 1, "code": "FUNCTIONAL", "label": "Functional"}],
        }

    def list_points(self, **_kwargs):
        return {
            "rows": [
                {
                    "point_id": 101,
                    "source_code": "6GCF8XG5+C94",
                    "point_name": "Rulindo - 6GCF8XG5+C94",
                    "district_name": "Rulindo",
                    "province_name": "Northern",
                    "source_type_label": "Protected Well",
                    "imported_status": "FUNCTIONAL",
                    "reported_status": None,
                    "effective_status": "FUNCTIONAL",
                    "install_year": None,
                    "data_origin": "WPDX_IMPORT",
                }
            ],
            "total": 1,
            "page": 1,
            "total_pages": 1,
        }

    def get_repair_priority(self, district: str = "", source_type: str = "", page: int = 1, per_page: int = 50, paginate: bool = True):
        rows = [
            {
                "point_id": 205,
                "source_code": "RW-NF-001",
                "point_name": "Kibungo Tap",
                "district_name": district or "Ruhango",
                "province_name": "Southern",
                "source_type_code": source_type or "BOREHOLE",
                "source_type_label": "Borehole/Tubewell",
                "effective_status": "NON_FUNCTIONAL",
                "install_year": None,
                "latitude": -2.18,
                "longitude": 29.78,
                "data_origin": "WPDX_IMPORT",
                "request_id": 12,
                "open_request_status": "OPEN",
                "days_open": 4.5,
                "risk_score": 0.912,
            }
        ]
        return {
            "rows": rows,
            "total": len(rows),
            "open_request_points": 1,
            "non_functional_points": 1,
            "page": page,
            "per_page": per_page,
            "total_pages": 1,
        }

    def get_map_points(self, district: str = "", source_type: str = "", status: str = ""):
        return [
            {
                "point_id": 205,
                "source_code": "RW-NF-001",
                "point_name": "Kibungo Tap",
                "district_name": district or "Ruhango",
                "province_name": "Southern",
                "source_type_label": "Borehole/Tubewell",
                "effective_status": status or "NON_FUNCTIONAL",
                "install_year": None,
                "latitude": -2.18,
                "longitude": 29.78,
                "data_origin": "WPDX_IMPORT",
            }
        ]

    def get_point_detail(self, point_id: int):
        if point_id == 999999:
            return None
        return {
            "point": {
                "point_id": point_id,
                "source_code": "6GCF8XG5+C94",
                "point_name": "Rulindo Point",
                "district_name": "Rulindo",
                "province_name": "Northern",
                "source_type_label": "Protected Well",
                "imported_status": "FUNCTIONAL",
                "reported_status": None,
                "effective_status": "FUNCTIONAL",
                "install_year": 2010,
                "latitude": -1.7,
                "longitude": 30.0,
                "data_origin": "WPDX_IMPORT",
                "last_reported_at": None,
            },
            "prediction": {"model_name": "logistic_regression_balanced", "run_id": "RUN-1", "risk_score": 0.72, "created_at": "2026-12-03"},
            "requests": [],
            "alerts": [],
            "audits": [],
        }

    def register_point(self, **_kwargs):
        if _kwargs.get("latitude", 0) > -1.0:
            raise AquaTrackError(ERROR_MESSAGES[20003])
        return 7001

    def set_reported_status(self, *_args):
        raise AquaTrackError(ERROR_MESSAGES[20002])

    def list_points_for_request_form(self, district_id: int | None = None, selected_point_id: int | None = None):
        return [{"point_id": 101, "source_code": "6GCF8XG5+C94", "point_name": "Rulindo Point", "district_id": 5, "district_name": "Rulindo", "effective_status": "FUNCTIONAL", "data_origin": "WPDX_IMPORT"}]

    def open_request(self, _user_id: int, point_id: int, _desc: str):
        if point_id == 202:
            raise AquaTrackError(ERROR_MESSAGES[20005])
        return 55

    def list_requests_board(self, _role: str, _district_id):
        return {"requests": [], "technicians": []}

    def assign_technician(self, *_args):
        raise AquaTrackError(ERROR_MESSAGES[20002])

    def close_request(self, _tech_id: int, _req_id: int, note: str):
        if len(note.strip()) < 10:
            raise AquaTrackError(ERROR_MESSAGES[20006])

    def resolve_alert(self, *_args):
        return None

    def list_users(self):
        return [
            {
                "user_id": 1,
                "full_name": "AquaTrack Grader",
                "role_code": "ADMIN",
                "district_name": None,
                "email": "grader@aquatrack.rw",
                "is_active": "Y",
                "data_origin": "APP_SUBMISSION",
            }
        ]

    def create_user(self, **_kwargs):
        return 11

    def set_user_active(self, *_args):
        return None

    def list_audit_log(self, **_kwargs):
        return []

    def get_load_report(self, **_kwargs):
        return {"runs": [], "reason_counts": [], "rejected_rows": []}

    def ask_question(self, raw_question: str, session_id: str):
        from python.assistant.service import ask_aquatrack

        def _stub_runner(spec):
            if spec.intent == "national_totals":
                return [
                    {
                        "total_points": 6108,
                        "imported_points": 6108,
                        "app_submitted_points": 0,
                        "functional_count": 3735,
                        "partial_count": 239,
                        "non_functional_count": 2134,
                        "unknown_count": 0,
                        "non_functional_rate_pct": 34.94,
                        "open_requests": 2,
                    }
                ]
            if spec.intent in ("most_non_functional_districts", "district_non_functional_rate"):
                return [
                    {
                        "district_name": f"District {i}",
                        "province_name": "Northern",
                        "total_points": 600 + i * 20,
                        "imported_points": 600 + i * 20,
                        "app_submitted_points": 0,
                        "functional_count": 350,
                        "non_functional_count": 250 - i * 10,
                        "non_functional_rate_pct": 42.0 - i,
                    }
                    for i in range(5)
                ]
            if spec.intent == "district_summary" and "rulindo" in raw_question.lower():
                return [
                    {
                        "district_name": "Rulindo",
                        "province_name": "Northern",
                        "total_points": 2372,
                        "imported_points": 2372,
                        "app_submitted_points": 0,
                        "functional_count": 1500,
                        "partial_count": 72,
                        "non_functional_count": 800,
                        "non_functional_rate_pct": 33.7,
                    }
                ]
            if spec.intent == "open_requests":
                return [
                    {"status": "OPEN", "data_origin": "APP_SUBMISSION", "request_count": 2, "avg_days_open": 1.2}
                ]
            if spec.intent == "top_predicted_risk_points":
                return [
                    {
                        "point_id": 100 + i,
                        "point_name": f"High Risk Point {i}",
                        "district_name": "Rulindo",
                        "water_source_type": "Borehole",
                        "risk_score": 0.91 - i * 0.04,
                        "data_origin": "WPDX_IMPORT",
                    }
                    for i in range(4)
                ]
            if spec.intent == "unresolved_alerts":
                return [
                    {"alert_type": "HIGH_RISK_WATER_POINT", "data_origin": "WPDX_IMPORT", "unresolved_count": 1253}
                ]
            if spec.intent == "failing_source_types":
                return [
                    {
                        "water_source_type": s,
                        "total_points": 1000,
                        "non_functional_count": c,
                        "non_functional_rate_pct": r,
                    }
                    for s, c, r in [
                        ("Borehole", 800, 40.0),
                        ("Piped Water", 500, 30.0),
                        ("Protected Spring", 300, 20.0),
                        ("Protected Well", 200, 15.0),
                    ]
                ]
            if spec.intent == "origin_counts":
                return [
                    {"data_origin": "WPDX_IMPORT", "point_count": 6108, "current_non_functional": 2131},
                    {"data_origin": "APP_SUBMISSION", "point_count": 1, "current_non_functional": 1},
                ]
            return []

        return ask_aquatrack(
            raw_question,
            session_id=session_id,
            query_runner=_stub_runner,
            llm_caller=lambda *_a: None,
        )


@pytest.fixture()
def client():
    app = create_app(service=StubService(), test_config={"TESTING": True})
    return app.test_client()


def _login(client, email: str):
    return client.post("/login", data={"email": email, "password": "ValidPass123"}, follow_redirects=False)


def test_security_cookies_and_password_hashes(client):
    app = client.application
    assert app.config["SESSION_COOKIE_HTTPONLY"] is True
    assert app.config["SESSION_COOKIE_SAMESITE"] == "Lax"

    h = hash_password("SecretPass123")
    assert verify_password(h, "SecretPass123") is True
    assert verify_password(h, "WrongPass") is False


def test_all_ora_20xxx_errors_mapped_cleanly():
    for code, expected in ERROR_MESSAGES.items():
        msg = map_oracle_error(Exception(f"ORA-{code}: {expected}\nORA-06512: at AQUATRACK.PKG"))
        assert msg == expected
    desc_msg = map_oracle_error(Exception("ORA-20006: A closing note... (Fault description must be at least 10 characters)"))
    assert desc_msg == "Fault description must be at least 10 characters."
    fallback = map_oracle_error(Exception("ORA-00942: table or view does not exist"))
    assert "ORA-" not in fallback and "SELECT" not in fallback


def test_unauthenticated_redirects_to_login(client):
    for path in [
        "/dashboard",
        "/points",
        "/points/101",
        "/repair-priority",
        "/repair-priority/export.csv",
        "/map",
        "/api/map-points",
        "/requests/new",
        "/requests",
        "/admin/users",
        "/admin/audit",
        "/admin/load",
        "/ask",
    ]:
        resp = client.get(path)
        assert resp.status_code == 302
        assert "/login" in resp.headers["Location"]


def test_login_errors_and_success(client):
    login_page = client.get("/login")
    assert login_page.status_code == 200
    assert b"TEST_DATA" not in login_page.data
    assert b"Demo Citizen" not in login_page.data
    bad = client.post("/login", data={"email": "citizen@aquatrack.rw", "password": "wrong"})
    assert bad.status_code == 401
    assert b"Invalid email or password." in bad.data

    inactive = client.post("/login", data={"email": "inactive@aquatrack.rw", "password": "ValidPass123"})
    assert inactive.status_code == 401
    assert b"Your account is inactive." in inactive.data

    ok = _login(client, "citizen@aquatrack.rw")
    assert ok.status_code == 302


def test_role_restrictions_and_all_pages(client):
    _login(client, "citizen@aquatrack.rw")
    dash = client.get("/dashboard")
    assert dash.status_code == 200
    assert b"6,114" in dash.data
    assert b"Last data refresh:" in dash.data
    assert b"Status Legend:" in dash.data
    assert b"TEST_DATA" not in dash.data

    pts = client.get("/points")
    assert pts.status_code == 200
    assert b"Unknown" in pts.data
    assert b"TEST_DATA" not in pts.data

    prio = client.get("/repair-priority?district=Ruhango&source_type=BOREHOLE")
    assert prio.status_code == 200
    assert b"Repair Priority List" in prio.data
    assert b"RW-NF-001" in prio.data
    assert b"Unknown" in prio.data

    csv_resp = client.get("/repair-priority/export.csv?district=Ruhango&source_type=BOREHOLE")
    assert csv_resp.status_code == 200
    assert "text/csv" in csv_resp.content_type
    assert b"Priority Rank" in csv_resp.data
    assert b"RW-NF-001" in csv_resp.data
    assert b"Unknown" in csv_resp.data

    map_page = client.get("/map")
    assert map_page.status_code == 200
    assert b"Rwanda Water Points Map" in map_page.data
    assert b"Status Legend:" in map_page.data

    map_api = client.get("/api/map-points?district=Ruhango")
    assert map_api.status_code == 200
    payload = map_api.get_json()
    assert payload["total"] == 1
    assert payload["points"][0]["source_code"] == "RW-NF-001"

    pt_detail = client.get("/points/101")
    assert pt_detail.status_code == 200
    assert b"Imported Status (WPdx)" in pt_detail.data
    assert b"Reported Status (App)" in pt_detail.data
    assert client.get("/points/999999").status_code == 404
    assert client.get("/requests/new").status_code == 200
    assert client.get("/requests").status_code == 200
    assert client.get("/ask").status_code == 200

    # Citizen blocked from admin pages
    for path in ["/admin/users", "/admin/audit", "/admin/load"]:
        r = client.get(path)
        assert r.status_code == 403

    # Outside district PL/SQL error rendered on page cleanly
    outside = client.post("/requests/new", data={"point_id": "202", "description": "Broken tap"}, follow_redirects=True)
    assert outside.status_code == 200
    assert b"This action is only allowed inside your district." in outside.data

    # Invalid coordinates PL/SQL error rendered cleanly
    bad_coord = client.post(
        "/points",
        data={"district_id": "5", "type_id": "1", "point_name": "Bad", "install_year": "2020", "latitude": "10.0", "longitude": "30.0"},
        follow_redirects=True,
    )
    assert b"The coordinates are outside Rwanda." in bad_coord.data

    # Admin accesses all admin routes and creates account
    _login(client, "grader@aquatrack.rw")
    assert client.get("/admin/users").status_code == 200
    create_resp = client.post(
        "/admin/users",
        data={"action": "create", "full_name": "Field Citizen", "email": "field@aquatrack.rw", "password": "StrongPass123", "role_code": "CITIZEN", "district_id": "5"},
        follow_redirects=True,
    )
    assert create_resp.status_code == 200
    assert b"Created account #11" in create_resp.data
    assert client.get("/admin/audit").status_code == 200
    assert client.get("/admin/load").status_code == 200

    # Ask INTITI page shows greeting + FAQ chips, formatted answers, no technical leaks, and resets on New chat
    ask_page = client.get("/ask")
    assert ask_page.status_code == 200
    assert b"Ask INTITI" in ask_page.data
    assert b"Hello, I&#39;m INTITI, your AI assistant here at AquaTrack. What do you need help with today?" in ask_page.data
    assert b"How many water points are there in Rwanda?" in ask_page.data
    assert b"What can you help with?" in ask_page.data
    assert b"typing..." in ask_page.data
    assert b"0/300" in ask_page.data
    assert b"disabled" in ask_page.data

    greet_resp = client.post("/ask", data={"question": "Hello"})
    assert greet_resp.status_code == 200
    assert b"INTITI" in greet_resp.data
    assert b"Hello" in greet_resp.data

    nf_resp = client.post("/ask", data={"question": "How many water points are non-functional?"})
    assert nf_resp.status_code == 200
    assert b"<strong>2,134 water points</strong>" in nf_resp.data
    assert b"<strong>3,735</strong>" in nf_resp.data
    assert b"<strong>239</strong>" in nf_resp.data
    assert b"<strong>0</strong>" in nf_resp.data
    assert b"34.9%" in nf_resp.data
    assert b"Source: AquaTrack water point records." in nf_resp.data
    assert b"v_ai_" not in nf_resp.data
    assert b"WPDX_IMPORT" not in nf_resp.data

    ask_resp = client.post("/ask", data={"question": "Show Rulindo summary"})
    assert ask_resp.status_code == 200
    assert b"<strong>2,372 water points</strong>" in ask_resp.data
    assert b"intiti-bullets" in ask_resp.data
    assert b"How many water points are non-functional?" in ask_resp.data

    for unsafe in ("DROP TABLE users", "what is my password?"):
        ref_resp = client.post("/ask", data={"question": unsafe})
        assert ref_resp.status_code == 200
        assert b"cannot modify data" in ref_resp.data.lower()

    empty_resp = client.post("/ask", data={"question": "   "})
    assert empty_resp.status_code == 200
    assert b"alert-danger" in empty_resp.data

    long_resp = client.post("/ask", data={"question": "x" * 301})
    assert long_resp.status_code == 200
    assert b"300" in long_resp.data and b"alert-danger" in long_resp.data

    reset_resp = client.post("/ask", data={"action": "new_chat"})
    assert reset_resp.status_code == 200
    assert b"Hello, I&#39;m INTITI, your AI assistant here at AquaTrack. What do you need help with today?" in reset_resp.data
    assert b"faq-greeting-chips" in reset_resp.data
    assert b"Show Rulindo summary" not in reset_resp.data


def test_intiti_faq_chips_tables_empty_failed_query_and_mobile_layout(client):
    from pathlib import Path
    from python.assistant.validators import FAQ_CHIPS, FRIENDLY_QUERY_ERROR_MSG

    _login(client, "citizen@aquatrack.rw")

    # Click every FAQ chip cleanly
    for chip in FAQ_CHIPS:
        resp = client.post("/ask", data={"question": chip})
        assert resp.status_code == 200
        assert b"v_ai_" not in resp.data
        assert b"non_functional_rate_pct" not in resp.data
        assert b"ORA-" not in resp.data
        assert b"chip-row-compact" in resp.data

    # >3 items shows clean table headers (District | Water points | Non-functional | Rate)
    tbl_resp = client.post("/ask", data={"question": "Which districts have the most non-functional water points?"})
    assert tbl_resp.status_code == 200
    assert b"<table" in tbl_resp.data
    assert b"District" in tbl_resp.data
    assert b"Water points" in tbl_resp.data
    assert b"Non-functional" in tbl_resp.data
    assert b"Rate" in tbl_resp.data

    # Empty result renders plain message + follow-up suggestion
    class EmptyAskService(StubService):
        def ask_question(self, raw_question: str, session_id: str):
            from python.assistant.service import ask_aquatrack
            return ask_aquatrack(raw_question, session_id=session_id, query_runner=lambda _s: [], llm_caller=lambda *_a: None)

    empty_app = create_app(service=EmptyAskService(), test_config={"TESTING": True})
    empty_client = empty_app.test_client()
    _login(empty_client, "citizen@aquatrack.rw")
    empty_data_resp = empty_client.post("/ask", data={"question": "How many maintenance requests are open?"})
    assert empty_data_resp.status_code == 200
    assert b"no open maintenance requests" in empty_data_resp.data
    assert b"Try asking:" in empty_data_resp.data
    assert b"v_ai_" not in empty_data_resp.data

    # Failed query renders friendly error with zero technical leaks
    class FailingAskService(StubService):
        def ask_question(self, raw_question: str, session_id: str):
            raise RuntimeError("ORA-00942: SELECT * FROM AQUATRACK.V_AI_DISTRICT_SUMMARY failed")

    fail_app = create_app(service=FailingAskService(), test_config={"TESTING": True})
    fail_client = fail_app.test_client()
    _login(fail_client, "citizen@aquatrack.rw")
    fail_resp = fail_client.post("/ask", data={"question": "How many water points are non-functional?"})
    assert fail_resp.status_code == 200
    assert FRIENDLY_QUERY_ERROR_MSG.encode("utf-8") in fail_resp.data or b"couldn&#39;t get that information right now" in fail_resp.data
    assert b"ORA-00942" not in fail_resp.data
    assert b"V_AI_" not in fail_resp.data
    assert b"RuntimeError" not in fail_resp.data

    # Phone readability checks: viewport meta + >=16px font + responsive table wrapper + mobile CSS
    html_text = tbl_resp.data.decode("utf-8")
    assert '<meta name="viewport" content="width=device-width, initial-scale=1">' in html_text
    assert 'class="table-responsive' in html_text
    css_text = (Path(__file__).resolve().parents[2] / "python" / "app" / "static" / "css" / "aquatrack.css").read_text(encoding="utf-8")
    assert "font-size: 16px;" in css_text
    assert "@media (max-width: 576px)" in css_text
