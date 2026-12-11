"""Offline tests for Stage 1 (no Oracle needed). Run:  python -m unittest discover -s tests -v

IMPORTANT: these use an in-memory FAKE database layer. They prove the application logic
(hashing, login, roles, CSRF, caching, rendering, SQL safety guard). They do NOT prove that the
SQL runs in Oracle - that is what `python selftest.py` checks on your computer.
"""
import copy
import os
import sys
import types
import unittest
from contextlib import contextmanager
from unittest import mock

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
os.environ.update(APP_ENV="development", SECRET_KEY="unit-test-secret-not-for-real-use")
for k in ("ORACLE_USER", "ORACLE_PASSWORD"):
    os.environ[k] = "CHANGE_ME"  # placeholders win over any real .env, so tests never connect to Oracle
os.environ["ORACLE_DSN"] = "localhost:1521/XEPDB1"
try:
    import oracledb  # noqa: F401
except ImportError:  # lets the tests run on a machine without the driver
    stub = types.ModuleType("oracledb")

    class _Err(Exception):
        pass
    stub.Error = _Err
    stub.create_pool = lambda **k: (_ for _ in ()).throw(_Err("stub"))
    sys.modules["oracledb"] = stub

import db  # noqa: E402
from app import create_app  # noqa: E402
from auth import passwords, routes as auth_routes  # noqa: E402
from auth.roles import normalize_role_name, role_key  # noqa: E402
from auth.throttle import Throttle  # noqa: E402
from dashboard import service, view  # noqa: E402
from dashboard.queries import QUERIES  # noqa: E402

PW = "Correct-Horse-1"
HASH = passwords.hash_password(PW)


def _users():
    mk = lambda i, n, role, active="Y", h=HASH: dict(user_id=i, username=n, full_name=n.replace("_", " ").title(),
                                                      is_active=active, role_name=role, password_hash=h)
    return {1: mk(1, "admin_demo", "ADMINISTRATOR"), 2: mk(2, "inspector_demo", "FIRE SAFETY INSPECTOR"),
            3: mk(3, "supervisor_demo", "INSPECTION SUPERVISOR"), 4: mk(4, "analyst_demo", "DATA ANALYST"),
            5: mk(5, "inactive_user", "DATA ANALYST", active="N"), 6: mk(6, "nopass_user", "DATA ANALYST", h=None)}


V1_TEXT = ("Critical findings: 0; High findings: 1; Medium findings: 0; Low findings: 0; Failed checklist items: 1; "
           "Actions required: 1; Corrective actions not completed: 1; Score capped at 100 where applicable.")

# TEST FIXTURE ONLY - invented to exercise the code, never shown as real data.
DASH = {
    "census_total": [{"total": 190288}],
    "census_province": [{"code": "5", "n": 100000, "distinct_n": 2}, {"code": "1", "n": 90288, "distinct_n": 2}],
    "census_district": [{"code": "53", "n": 9000, "distinct_n": 30}, {"code": "11", "n": 8000, "distinct_n": 30}],
    "census_size": [{"code": "1", "n": 180000, "distinct_n": 4}, {"code": "(blank)", "n": 10288, "distinct_n": 4}],
    "census_activity": [{"code": "7", "n": 120000, "distinct_n": 40}],
    "insp_status": [{"status": "COMPLETED", "n": 2, "synthetic_n": 1}, {"status": "IN_PROGRESS", "n": 1, "synthetic_n": 0}],
    "actions": [{"total_n": 2, "outstanding_n": 2, "overdue_n": 1, "outstanding_synth_n": 1, "inconsistent_n": 0}],
    "findings": [{"total_n": 3, "open_n": 2, "open_critical_n": 0, "open_critical_synth_n": 0, "open_high_n": 1}],
    "risk_latest": [{"risk_level": "HIGH", "n": 1, "synthetic_n": 1}],
    "risk_rows": [{"total_n": 2, "demo_method_n": 1}],
    "recent_inspections": [{"inspection_id": 1, "establishment_id": 162812, "province_code": "5", "district_code": "53",
                            "inspection_type": "ROUTINE", "scheduled_date": None, "inspection_date": None,
                            "inspection_status": "IN_PROGRESS", "overall_result": None, "is_synthetic": 1}],
    "outstanding_actions": [
        {"action_id": 1, "description": "Clear exit", "assigned_to": "Mr X", "due_date": None, "action_status": "PENDING",
         "severity": "HIGH", "inspection_id": 1, "is_overdue": 1, "days_past_due": 5, "is_synthetic": 1},
        {"action_id": 2, "description": "Extinguisher", "assigned_to": None, "due_date": None, "action_status": "PENDING",
         "severity": "LOW", "inspection_id": 1, "is_overdue": 0, "days_past_due": 0, "is_synthetic": 0}],
    "risk_top": [{"inspection_id": 1, "risk_score": 75, "risk_level": "HIGH", "assessment_method": "RULE_BASED_V1",
                  "risk_explanation": V1_TEXT, "assessed_at": None, "is_synthetic": 1}],
    "attention": [{"unapproved_n": 1, "unassessed_n": 0, "no_action_n": 0, "late_planned_n": 0, "unverified_n": 0}],
}
REV = {sql: name for name, sql in QUERIES.items()}


class FakeConn:
    def __init__(self, owner):
        self.owner = owner

    def commit(self):
        self.owner.commits += 1

    def rollback(self):
        self.owner.rollbacks += 1


class Base(unittest.TestCase):
    """In-memory stand-in for the database layer. Rules: self.when(sql_or_fragment, rows_or_callable)."""

    def when(self, matcher, rows):
        self.rules.insert(0, (matcher, rows))

    def setUp(self):
        self.users = _users()
        self.dash = copy.deepcopy(DASH)
        self.queries_run, self.identities, self.rules = [], [], []
        self.reads, self.writes, self.commits, self.rollbacks, self.next_id = [], [], 0, 0, 100
        self.write_rowcount = 1
        self.write_error = None

        def fake_fetch_all(sql, params=None, conn=None):
            if "FROM app_users u" in sql and "app_user_credentials" in sql and "WHERE UPPER(u.username)" in sql.replace("\n", " ").replace("  ", " ") or (
                    "FROM app_users u" in sql and "password_hash" in sql):
                hit = [u for u in self.users.values() if u["username"].upper() == params["username"].upper()]
                return [dict(h) for h in hit]
            if "FROM app_users u" in sql and params and "user_id" in params and "JOIN app_roles" in sql and "app_user_credentials" not in sql:
                u = self.users.get(params["user_id"])
                return [{k: v for k, v in u.items() if k != "password_hash"}] if u else []
            if sql in REV:
                self.queries_run.append(REV[sql])
                return copy.deepcopy(self.dash[REV[sql]])
            self.reads.append((sql, params))
            for matcher, rows in self.rules:
                if matcher in sql:
                    return copy.deepcopy(rows(params) if callable(rows) else rows)
            return [{"total_n": 0}] if "total_n" in sql else []

        @contextmanager
        def fake_app_connection(username):
            self.identities.append(username)
            yield FakeConn(self)

        def fake_execute(conn, sql, params=None):
            db.assert_write_allowed(sql)
            if self.write_error:
                raise db.WriteError(self.write_error)
            self.writes.append(("execute", sql, dict(params or {})))
            return self.write_rowcount

        def fake_insert(conn, sql, params, new_id_name="new_id"):
            db.assert_write_allowed(sql)
            if self.write_error:
                raise db.WriteError(self.write_error)
            self.next_id += 1
            self.writes.append(("insert", sql, dict(params)))
            return self.next_id

        def fake_call_risk(conn, iid):
            self.writes.append(("call_risk", "CALCULATE_INSPECTION_RISK", {"iid": iid}))
            if self.write_error:
                raise db.WriteError(self.write_error)
            return 75.0, "HIGH"

        for name, repl in (("fetch_all", fake_fetch_all), ("app_connection", fake_app_connection), ("execute", fake_execute),
                           ("insert_returning", fake_insert), ("call_risk", fake_call_risk)):
            p = mock.patch.object(db, name, repl)
            p.start()
            self.addCleanup(p.stop)
        from core import cache as core_cache
        core_cache.clear()
        service.clear_cache()
        auth_routes.reset_throttle()
        self.app = create_app({"TESTING": True})
        self.client = self.app.test_client()

    def token(self, client=None):
        c = client or self.client
        c.get("/login")
        with c.session_transaction() as s:
            return s["_csrf"]

    def login(self, username, password=PW, client=None):
        c = client or self.client
        return c.post("/login", data={"username": username, "password": password, "_csrf": self.token(c)})


class PasswordTests(unittest.TestCase):
    def test_hash_fits_column_and_verifies(self):
        self.assertLessEqual(len(HASH), 255)
        self.assertTrue(passwords.verify_password(HASH, PW))
        self.assertFalse(passwords.verify_password(HASH, "wrong"))
        self.assertFalse(passwords.verify_password("not-a-hash", PW))
        self.assertNotIn(PW, HASH)

    def test_hashes_are_salted(self):
        self.assertNotEqual(passwords.hash_password(PW), passwords.hash_password(PW))

    def test_policy(self):
        self.assertIsNotNone(passwords.policy_error("short"))
        self.assertIsNotNone(passwords.policy_error("admin_demo", "ADMIN_DEMO"))
        self.assertIsNone(passwords.policy_error(PW, "admin_demo"))


class RoleTests(unittest.TestCase):
    def test_database_role_names_normalise(self):
        self.assertEqual(role_key("ADMINISTRATOR"), "admin")
        self.assertEqual(role_key("FIRE SAFETY INSPECTOR"), "inspector")
        self.assertEqual(role_key("  inspection   supervisor "), "supervisor")
        self.assertEqual(role_key("Data Analyst"), "analyst")
        self.assertIsNone(role_key("JANITOR"))
        self.assertEqual(normalize_role_name(None), "")


class ThrottleTests(unittest.TestCase):
    def test_lockout_and_expiry(self):
        now = [0]
        t = Throttle(3, 100, clock=lambda: now[0])
        for _ in range(3):
            self.assertEqual(t.retry_after("k"), 0)
            t.record_failure("k")
        self.assertGreater(t.retry_after("k"), 0)
        now[0] = 101
        self.assertEqual(t.retry_after("k"), 0)


class SqlGuardTests(unittest.TestCase):
    def test_every_dashboard_query_is_read_only_and_valid_for_guard(self):
        for name, sql in QUERIES.items():
            db.assert_read_only(sql)

    def test_guard_blocks_writes(self):
        for bad in ("DELETE FROM inspections", "SELECT 1 FROM dual; DROP TABLE x", "UPDATE x SET a=1",
                    "BEGIN null; END;", "INSERT INTO x VALUES (1)", "WITH a AS (SELECT 1 FROM dual) DELETE FROM x"):
            with self.assertRaises(ValueError, msg=bad):
                db.assert_read_only(bad)

    def test_no_user_input_in_dashboard_sql(self):
        for sql in QUERIES.values():
            self.assertNotIn(":", sql.replace("::", ""), "dashboard queries must not need bind values")


class ViewLogicTests(unittest.TestCase):
    def test_risk_breakdown_reproduces_stored_score(self):
        b = view.risk_breakdown(V1_TEXT, 75)
        self.assertEqual(b["raw_total"], 75)
        self.assertTrue(b["matches_stored"])
        self.assertEqual({p["label"]: p["points"] for p in b["parts"]},
                         {"High findings": 40, "Failed checklist items": 20, "Actions required": 10,
                          "Corrective actions not completed": 5})

    def test_risk_breakdown_cap_and_mismatch_and_demo(self):
        text = V1_TEXT.replace("Critical findings: 0", "Critical findings: 3")
        b = view.risk_breakdown(text, 100)
        self.assertEqual((b["raw_total"], b["capped"], b["matches_stored"]), (225, 100, True))
        self.assertFalse(view.risk_breakdown(V1_TEXT, 60)["matches_stored"])
        self.assertIsNone(view.risk_breakdown("Illustrative assessment based on a high-severity finding.", 75))
        self.assertIsNone(view.risk_breakdown(None, 10))

    def test_urgency(self):
        s, why, tone = view.action_urgency("HIGH", 5, "Mr X")
        self.assertEqual(s, 30 + 10)
        self.assertIn("5 day(s) overdue", why)
        s2, _, _ = view.action_urgency("CRITICAL", 100, "")
        self.assertEqual(s2, 40 + 40 + 10)  # overdue points capped at 20 days
        self.assertEqual(view.action_urgency("LOW", 0, "x")[0], 5)

    def test_insights_ordering_and_ok_state(self):
        items = view.build_insights({"unapproved_n": 2, "unassessed_n": 0, "no_action_n": 0, "late_planned_n": 0, "unverified_n": 0},
                                    {"overdue_n": 1, "inconsistent_n": 0}, {"open_critical_n": 0, "open_high_n": 1}, 1)
        self.assertEqual([i["level"] for i in items], ["critical", "high", "high", "medium"])
        ok = view.build_insights({k: 0 for k in ("unapproved_n", "unassessed_n", "no_action_n", "late_planned_n", "unverified_n")},
                                 {"overdue_n": 0, "inconsistent_n": 0}, {"open_critical_n": 0, "open_high_n": 0}, 0)
        self.assertEqual(ok[0]["level"], "ok")

    def test_failed_sections_are_unavailable_not_zero(self):
        raw = copy.deepcopy(DASH)
        del raw["actions"]
        v = view.build_view(raw, {"actions": "failed"}, 190288)
        k = {x["label"]: x["value"] for x in v["inspection"]["kpis"]}
        self.assertIsNone(k["Outstanding actions"])
        self.assertEqual(v["census"]["total"], 190288)
        self.assertTrue(v["census"]["matches_brief"])

    def test_other_bucket_uses_known_total(self):
        v = view.build_view(copy.deepcopy(DASH), {}, 190288)
        d = v["census"]["district"]
        self.assertEqual(sum(d["data"]), 190288)
        self.assertIn("Other", d["labels"][-1])


class CodeChartTests(unittest.TestCase):
    def test_every_census_code_query_reports_distinct_n(self):
        for name in ("census_province", "census_district", "census_size", "census_activity"):
            self.assertIn("COUNT(*) OVER () AS distinct_n", QUERIES[name], name)

    def test_province_note_and_no_other_when_all_shown(self):
        v = view.build_view(copy.deepcopy(DASH), {}, 190288)
        p = v["census"]["province"]
        self.assertEqual(p["note"], "2 distinct codes")
        self.assertEqual(p["labels"], ["Province 5", "Province 1"])
        self.assertEqual(sum(p["data"]), 190288)

    def test_province_other_bucket_when_more_codes_than_shown(self):
        rows = [{"code": str(i), "n": 100, "distinct_n": 12} for i in range(12)]  # 12 codes, chart shows 10
        c = view._code_chart(rows, "Province", 1200, 10)
        self.assertEqual(c["note"], "12 distinct codes")
        self.assertEqual(c["labels"][-1], "Other (2 codes)")
        self.assertEqual((c["data"][-1], sum(c["data"])), (200, 1200))

    def test_missing_distinct_n_never_claims_zero_codes(self):
        c = view._code_chart([{"code": "5", "n": 10}], "Province", 10, 10)
        self.assertEqual(c["note"], "")
        self.assertEqual(c["labels"], ["Province 5"])


class CacheTests(unittest.TestCase):
    def test_ttl_force_and_throttle(self):
        service.clear_cache()
        t, calls = [1000.0], []
        loader = lambda u, e: calls.append(u) or {"errors": {}}
        g = lambda **kw: service.get_dashboard("u", 300, 10, 1, clock=lambda: t[0], loader=loader, **kw)
        _, m = g(); self.assertFalse(m["from_cache"]); self.assertEqual(len(calls), 1)
        t[0] += 100; _, m = g(); self.assertTrue(m["from_cache"]); self.assertEqual(len(calls), 1)
        _, m = g(force=True); self.assertFalse(m["from_cache"]); self.assertEqual(len(calls), 2)
        t[0] += 3; _, m = g(force=True); self.assertTrue(m["throttled"]); self.assertEqual(len(calls), 2)
        t[0] += 301; _, m = g(); self.assertFalse(m["from_cache"]); self.assertEqual(len(calls), 3)

    def test_failed_load_retries_sooner(self):
        service.clear_cache()
        t, calls = [0.0], []
        loader = lambda u, e: calls.append(1) or {"errors": {"_connection": "down"}}
        g = lambda: service.get_dashboard("u", 300, 10, 1, clock=lambda: t[0], loader=loader)
        g(); t[0] += 31; g()
        self.assertEqual(len(calls), 2)


class LoginTests(Base):
    def test_success_each_role(self):
        for name in ("admin_demo", "inspector_demo", "supervisor_demo", "analyst_demo"):
            c = self.app.test_client()
            r = self.login(name, client=c)
            self.assertEqual(r.status_code, 302, name)
            self.assertEqual(c.get("/").status_code, 200, name)

    def test_failures_are_generic(self):
        for name, pw in (("admin_demo", "bad-password"), ("ghost", PW), ("inactive_user", PW), ("nopass_user", PW)):
            r = self.login(name, pw)
            self.assertEqual(r.status_code, 401, name)
            self.assertIn(b"Invalid username or password", r.data)

    def test_lockout_after_repeated_failures(self):
        for _ in range(5):
            self.login("admin_demo", "bad-password")
        self.assertEqual(self.login("admin_demo", PW).status_code, 429)

    def test_csrf_required_on_login_and_logout(self):
        self.client.get("/login")
        self.assertEqual(self.client.post("/login", data={"username": "admin_demo", "password": PW}).status_code, 400)
        self.login("admin_demo")
        self.client.get("/")  # a page render creates the new session's token
        self.assertEqual(self.client.post("/logout").status_code, 400)
        self.assertEqual(self.client.post("/logout", data={"_csrf": "forged"}).status_code, 400)
        fresh = self.app.test_client()  # no session at all, no token sent: must not match "empty == empty"
        self.assertEqual(fresh.post("/logout").status_code, 400)
        self.assertEqual(fresh.post("/dashboard/refresh").status_code, 400)

    def test_open_redirect_blocked(self):
        c = self.app.test_client()
        r = c.post("/login?next=//evil.example", data={"username": "admin_demo", "password": PW, "_csrf": self.token(c)})
        self.assertEqual(r.headers["Location"], "/")

    def test_logout_clears_session(self):
        self.login("admin_demo")
        self.client.get("/")
        with self.client.session_transaction() as s:
            tok = s["_csrf"]
        self.assertEqual(self.client.post("/logout", data={"_csrf": tok}).status_code, 302)
        self.assertEqual(self.client.get("/").status_code, 302)

    def test_session_revalidated_each_request(self):
        self.login("inspector_demo")
        self.assertEqual(self.client.get("/inspections").status_code, 200)
        self.users[2]["role_name"] = "DATA ANALYST"
        self.assertEqual(self.client.get("/inspections").status_code, 302)  # role changed -> signed out
        self.login("inspector_demo")
        self.users[2]["is_active"] = "N"
        self.assertEqual(self.client.get("/").status_code, 302)  # deactivated -> signed out

    def test_database_down_shows_message_not_traceback(self):
        with mock.patch.object(db, "fetch_all", side_effect=db.DatabaseUnavailable("Cannot reach Oracle.")):
            r = self.login("admin_demo")
        self.assertEqual(r.status_code, 503)
        self.assertIn(b"Cannot reach Oracle", r.data)


class RbacTests(Base):
    MATRIX = {  # approved permission matrix
        "admin": {"establishments", "inspections", "findings", "actions", "followup", "risk", "analytics", "prediction",
                  "ask", "notifications", "users", "audit"},
        "inspector": {"establishments", "inspections", "findings", "actions", "followup", "notifications"},
        "supervisor": {"establishments", "inspections", "findings", "actions", "followup", "risk", "analytics",
                       "notifications", "audit"},
        "analyst": {"establishments", "risk", "analytics", "prediction", "ask", "notifications"},
    }
    USER = {"admin": "admin_demo", "inspector": "inspector_demo", "supervisor": "supervisor_demo", "analyst": "analyst_demo"}

    def test_matrix_enforced_server_side(self):
        every = self.MATRIX["admin"]
        for role, allowed in self.MATRIX.items():
            c = self.app.test_client()
            self.login(self.USER[role], client=c)
            for slug in every:
                want = 200 if slug in allowed else 403
                self.assertEqual(c.get("/" + slug).status_code, want, f"{role} /{slug}")

    def test_unauthenticated_redirected(self):
        for path in ("/", "/inspections", "/users", "/admin/db-status"):
            r = self.client.get(path)
            self.assertEqual(r.status_code, 302)
            self.assertIn("/login", r.headers["Location"])

    def test_db_status_admin_only(self):
        c = self.app.test_client(); self.login("analyst_demo", client=c)
        self.assertEqual(c.get("/admin/db-status").status_code, 403)

    def test_only_analyst_nav_has_prediction_and_ask_without_admin(self):
        c = self.app.test_client(); self.login("inspector_demo", client=c)
        html = c.get("/").data.decode()
        self.assertNotIn("Prediction Centre", html)
        self.assertNotIn("User Management", html)


class DashboardPageTests(Base):
    def page(self, name="admin_demo"):
        c = self.app.test_client(); self.login(name, client=c)
        return c, c.get("/")

    def test_renders_live_figures_and_labels(self):
        _, r = self.page()
        html = r.data.decode()
        self.assertEqual(r.status_code, 200)
        for text in ("190,288", "matches the 190,288", "2017 CENSUS DATA", "SYNTHETIC / DEMO RECORDS", "Refresh now",
                     "Management attention", "RULE-BASED", "reproduces the stored score", "ranked by urgency",
                     "Actual stored assessments, not machine-learning predictions"):
            self.assertIn(text, html, text)
        self.assertIn("1 of 3 inspection record(s) are flagged", html)
        self.assertEqual(self.identities[-1], "admin_demo")  # Oracle identity set for the request

    def test_all_queries_run_once_then_cache(self):
        c, _ = self.page()
        n = len(self.queries_run)
        self.assertEqual(n, len(QUERIES))
        c.get("/")
        self.assertEqual(len(self.queries_run), n)  # served from cache

    def test_refresh_requires_csrf_and_is_rate_limited(self):
        c, _ = self.page()
        self.assertEqual(c.post("/dashboard/refresh").status_code, 400)
        with c.session_transaction() as s:
            tok = s["_csrf"]
        n = len(self.queries_run)
        r = c.post("/dashboard/refresh", data={"_csrf": tok}, follow_redirects=True)
        self.assertIn(b"wait", r.data)  # inside the 10 s window right after first load
        self.assertEqual(len(self.queries_run), n)

    def test_failed_query_shows_unavailable_not_fake_zero(self):
        orig = db.fetch_all

        def flaky(sql, params=None, conn=None):
            if REV.get(sql) == "actions":
                raise RuntimeError("boom")
            return orig(sql, params, conn)
        with mock.patch.object(db, "fetch_all", flaky):
            _, r = self.page()
        html = r.data.decode()
        self.assertEqual(r.status_code, 200)
        self.assertIn("unavailable", html)
        self.assertNotIn("boom", html)

    def test_oracle_down_dashboard(self):
        c = self.app.test_client(); self.login("admin_demo", client=c)
        service.clear_cache()

        @contextmanager
        def down(username):
            raise db.DatabaseUnavailable("Cannot reach Oracle.")
            yield
        with mock.patch.object(db, "app_connection", down):
            r = c.get("/")
        self.assertEqual(r.status_code, 200)
        self.assertIn(b"Oracle is not available", r.data)
        self.assertNotIn(b"190,288", r.data.replace(b"matches", b""))

    def test_security_headers(self):
        _, r = self.page()
        self.assertEqual(r.headers["X-Frame-Options"], "DENY")
        self.assertEqual(r.headers["X-Content-Type-Options"], "nosniff")


class SetPasswordTests(unittest.TestCase):
    """set_password.py with a fake connection: only a hash is ever sent to the database."""

    class Cur:
        def __init__(self, log): self.log = log
        def __enter__(self): return self
        def __exit__(self, *a): return False
        def execute(self, sql, params): self.log.append((sql, params))

    class Conn:
        def __init__(self): self.log, self.commits = [], 0
        def cursor(self): return SetPasswordTests.Cur(self.log)
        def commit(self): self.commits += 1

    def run_set(self, typed, user_rows):
        import set_password
        conn, answers = self.Conn(), iter(typed)
        with mock.patch.object(set_password.db, "fetch_all", return_value=user_rows), \
             mock.patch.object(set_password.getpass, "getpass", lambda prompt="": next(answers)), \
             mock.patch("builtins.print"):
            return set_password.set_one(conn, "admin_demo"), conn

    ROW = [{"user_id": 1, "username": "admin_demo", "is_active": "Y", "role_name": "ADMINISTRATOR"}]

    def test_stores_only_a_hash(self):
        ok, conn = self.run_set([PW, PW], self.ROW)
        self.assertTrue(ok)
        sql, params = conn.log[0]
        self.assertIn("MERGE INTO app_user_credentials", sql)
        self.assertEqual(set(params), {"usr_id", "h"})
        self.assertTrue(passwords.verify_password(params["h"], PW))
        self.assertNotIn(PW, str(params))
        self.assertEqual(conn.commits, 1)

    def test_rejects_mismatch_weak_blank_and_unknown_user(self):
        for typed, rows in (([PW, "other-password-1"], self.ROW), (["short"], self.ROW), ([""], self.ROW), ([PW, PW], [])):
            ok, conn = self.run_set(typed, rows)
            self.assertFalse(ok)
            self.assertEqual(conn.log, [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
