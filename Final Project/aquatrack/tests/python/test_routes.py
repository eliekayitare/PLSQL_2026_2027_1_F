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

    def list_demo_accounts(self):
        return [
            {
                "user_id": 1,
                "full_name": "Demo Citizen (Rulindo)",
                "role_code": "CITIZEN",
                "district_name": "Rulindo",
                "email": "citizen.demo@aquatrack.test",
                "is_active": "Y",
                "data_origin": "TEST_DATA",
            }
        ]

    def authenticate_user(self, email: str, password: str):
        if email == "inactive@aquatrack.test":
            raise AquaTrackError(ERROR_MESSAGES[20001])
        if password != "ValidPass123":
            raise AquaTrackError("Invalid email or password.")
        role = "ADMIN" if "admin" in email else ("TECHNICIAN" if "tech" in email else "CITIZEN")
        return {
            "user_id": 10 if role == "ADMIN" else (2 if role == "TECHNICIAN" else 1),
            "role_code": role,
            "district_id": None if role == "ADMIN" else 5,
            "district_name": None if role == "ADMIN" else "Rulindo",
            "full_name": f"Test {role}",
            "data_origin": "TEST_DATA",
        }

    def get_dashboard_data(self):
        return {
            "total_points": 6108,
            "non_functional_rate_pct": 34.94,
            "open_requests": 1,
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
                    "install_year": 2010,
                    "data_origin": "WPDX_IMPORT",
                }
            ],
            "total": 1,
            "page": 1,
            "total_pages": 1,
        }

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
        return self.list_demo_accounts()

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
                        "test_points": 0,
                        "functional_count": 3736,
                        "partial_count": 241,
                        "non_functional_count": 2131,
                        "non_functional_rate_pct": 34.89,
                    }
                ]
            if spec.view_name == "v_ai_district_summary":
                return [
                    {
                        "district_name": "Rulindo",
                        "province_name": "Northern Province",
                        "total_points": 2372,
                        "imported_points": 2372,
                        "app_submitted_points": 0,
                        "test_points": 0,
                        "functional_count": 1500,
                        "non_functional_count": 800,
                        "non_functional_pct": 33.7,
                    }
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
    fallback = map_oracle_error(Exception("ORA-00942: table or view does not exist"))
    assert "ORA-" not in fallback and "SELECT" not in fallback


def test_unauthenticated_redirects_to_login(client):
    for path in ["/dashboard", "/points", "/points/101", "/requests/new", "/requests", "/admin/users", "/admin/audit", "/admin/load", "/ask"]:
        resp = client.get(path)
        assert resp.status_code == 302
        assert "/login" in resp.headers["Location"]


def test_login_errors_and_success(client):
    assert client.get("/login").status_code == 200
    bad = client.post("/login", data={"email": "citizen.demo@aquatrack.test", "password": "wrong"})
    assert bad.status_code == 401
    assert b"Invalid email or password." in bad.data

    inactive = client.post("/login", data={"email": "inactive@aquatrack.test", "password": "ValidPass123"})
    assert inactive.status_code == 401
    assert b"Your account is inactive." in inactive.data

    ok = _login(client, "citizen.demo@aquatrack.test")
    assert ok.status_code == 302


def test_role_restrictions_and_all_pages(client):
    _login(client, "citizen.demo@aquatrack.test")
    assert client.get("/dashboard").status_code == 200
    assert client.get("/points").status_code == 200
    assert client.get("/points/101").status_code == 200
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

    # Admin accesses all admin routes
    _login(client, "admin.demo@aquatrack.test")
    assert client.get("/admin/users").status_code == 200
    assert client.get("/admin/audit").status_code == 200
    assert client.get("/admin/load").status_code == 200

    # Ask INTITI page shows greeting, persists chat history, enforces input rules, and resets on New chat
    ask_page = client.get("/ask")
    assert ask_page.status_code == 200
    assert b"Ask INTITI" in ask_page.data
    assert b"Hello, I&#39;m INTITI, your AI assistant here at AquaTrack. What do you need help with today?" in ask_page.data

    greet_resp = client.post("/ask", data={"question": "Hello"})
    assert greet_resp.status_code == 200
    assert b"INTITI" in greet_resp.data
    assert b"Hello" in greet_resp.data

    cap_resp = client.post("/ask", data={"question": "what can you do?"})
    assert cap_resp.status_code == 200
    assert b"Rwanda water points" in cap_resp.data

    nf_resp = client.post("/ask", data={"question": "How many water points are non-functional?"})
    assert nf_resp.status_code == 200
    assert b"v_ai_district_summary" in nf_resp.data
    assert b"2131" in nf_resp.data

    ask_resp = client.post("/ask", data={"question": "Show Rulindo summary"})
    assert ask_resp.status_code == 200
    assert b"v_ai_district_summary" in ask_resp.data
    assert b"WPDX_IMPORT" in ask_resp.data
    # Earlier turns remain in the session thread
    assert b"what can you do?" in ask_resp.data

    for unsafe in ("DROP TABLE users", "what is my password?"):
        ref_resp = client.post("/ask", data={"question": unsafe})
        assert ref_resp.status_code == 200
        assert b"REFUSED" in ref_resp.data

    empty_resp = client.post("/ask", data={"question": "   "})
    assert empty_resp.status_code == 200
    assert b"alert-danger" in empty_resp.data

    long_resp = client.post("/ask", data={"question": "x" * 301})
    assert long_resp.status_code == 200
    assert b"300" in long_resp.data and b"alert-danger" in long_resp.data

    reset_resp = client.post("/ask", data={"action": "new_chat"})
    assert reset_resp.status_code == 200
    assert b"Hello, I&#39;m INTITI, your AI assistant here at AquaTrack. What do you need help with today?" in reset_resp.data
    assert b"Show Rulindo summary" not in reset_resp.data
