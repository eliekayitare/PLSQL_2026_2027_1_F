"""Offline tests for the Stage 2 modules (fake database layer; see tests/test_stage1.py::Base).
They prove the application logic: validation, role enforcement, CSRF, bind variables, transactions, rendering.
They do NOT prove the SQL runs on Oracle - `python selftest.py` (and `--write-test`) does that on your computer."""
import os
import sys
import unittest
from datetime import date, datetime, timedelta

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from tests.test_stage1 import PW, Base  # noqa: E402
import db  # noqa: E402
from auth import passwords  # noqa: E402
from core import lookup, notify  # noqa: E402
from modules import m_actions, m_analytics, m_ask, m_audit, m_findings, m_followups, m_inspections, m_risk, m_users  # noqa: E402

USER = {"admin": "admin_demo", "inspector": "inspector_demo", "supervisor": "supervisor_demo", "analyst": "analyst_demo"}
TODAY = date.today()


class Stage2(Base):
    def client_as(self, role):
        c = self.app.test_client()
        self.assertEqual(self.login(USER[role], client=c).status_code, 302)
        c.get("/")  # a page render creates this session's CSRF token
        with c.session_transaction() as s:
            c.tok = s["_csrf"]
        return c

    def post(self, c, url, data=None, csrf=True):
        d = dict(data or {})
        if csrf:
            d["_csrf"] = c.tok
        return c.post(url, data=d)

    # common fixtures
    def me_inspector(self):
        self.when(lookup.INSPECTOR_FOR_USER, [{"inspector_id": 7, "employee_number": "E7", "inspector_status": "ACTIVE"}])

    def establishment_exists(self):
        self.when(lookup.ESTABLISHMENT_BY_ID, [{"establishment_id": 162812, "source_record_id": 164310}])

    def inspection(self, status="IN_PROGRESS", owner=2, result=None, approved=None):
        row = {"inspection_id": 5, "establishment_id": 162812, "inspector_id": 7, "inspection_status": status, "overall_result": result,
               "inspection_date": None, "approved_by": approved, "inspector_user_id": owner}
        self.when(lookup.INSPECTION_BASIC, [row])
        detail = dict(row, inspection_type="ROUTINE", scheduled_date=datetime(2026, 12, 1), report_notes=None, created_at=datetime(2026, 12, 1, 9, 0),
                      approved_at=None, inspector_name="Inspector Demo", approver_name=None, province_code="5", district_code="53",
                      economic_activity_code="7")
        self.when(m_inspections._DETAIL, [detail])
        return row

    def writes_of(self, kind=None, contains=None):
        return [w for w in self.writes if (kind is None or w[0] == kind) and (contains is None or contains in w[1])]


# ------------------------------------------------------------------------------------------ A. Establishments
class EstablishmentTests(Stage2):
    def test_filters_are_bound_not_pasted_into_sql(self):
        c = self.client_as("analyst")
        evil = "5' OR '1'='1"
        r = c.get("/establishments", query_string={"province": evil, "district": "53", "activity": "7", "size": "2", "q": "162812"})
        self.assertEqual(r.status_code, 200)
        sql, params = [x for x in self.reads if "OFFSET :off" in x[0]][-1]
        self.assertEqual(params["province"], evil)
        self.assertNotIn(evil, sql)
        self.assertEqual((params["district"], params["activity"], params["size_code"], params["q_id1"]), ("53", "7", "2", 162812))

    def test_pagination_offsets_and_links(self):
        self.when("AS total_n", [{"total_n": 120}])
        self.when("OFFSET :off", [{"establishment_id": 1, "source_record_id": 2, "province_code": "5", "district_code": "53",
                                   "economic_activity_code": "7", "working_status_code": "1", "size2": " 3 "}])
        c = self.client_as("analyst")
        html = c.get("/establishments?page=3").data.decode()
        params = [x for x in self.reads if "OFFSET :off" in x[0]][-1][1]
        self.assertEqual((params["off"], params["lim"]), (50, 25))
        self.assertIn("Showing 51", html)
        self.assertIn("page=4", html)
        self.assertIn("2017 CENSUS DATA", html)

    def test_text_search_is_rejected_politely(self):
        c = self.client_as("analyst")
        html = c.get("/establishments?q=kigali").data.decode()
        self.assertIn("Search accepts an establishment ID", html)
        self.assertFalse([x for x in self.reads if "OFFSET :off" in x[0]])

    def test_detail_404_and_render(self):
        c = self.client_as("inspector")
        self.assertEqual(c.get("/establishments/1").status_code, 404)
        from modules import m_establishments as me
        self.when(me._DETAIL, [{"establishment_id": 1, "source_record_id": 2, "province_code": "5", "district_code": "53", "village_type_code": "1",
                                "working_place_code": "1", "working_status_code": "1", "manager_sex_code": "1", "manager_age": "35", "start_month": "1",
                                "start_year": "2010", "economic_activity_code": "7", "institutional_sector_code": "1", "legal_status_code": "1",
                                "establishment_type_code": "1", "size2": "3", "total_workers": "4"}])
        html = c.get("/establishments/1").data.decode()
        self.assertIn("Create inspection", html)       # inspector may create
        self.assertNotIn("Schedule inspection", html)  # only supervisor/admin schedule


# ------------------------------------------------------------------------------------------ B. Inspections
class InspectionTests(Stage2):
    FORM = {"establishment_id": "162812", "inspection_type": "ROUTINE", "scheduled_date": TODAY.isoformat(), "report_notes": "n"}

    def test_create_success_uses_signed_in_inspector_not_form_value(self):
        self.me_inspector(); self.establishment_exists()
        c = self.client_as("inspector")
        r = self.post(c, "/inspections/new", dict(self.FORM, inspector_id="999"))
        self.assertEqual(r.status_code, 302)
        self.assertTrue(r.headers["Location"].endswith("/inspections/101"))
        w = self.writes_of("insert", "INSERT INTO inspections")[0][2]
        self.assertEqual((w["eid"], w["nid"], w["itype"]), (162812, 7, "ROUTINE"))
        self.assertEqual(self.commits, 1)

    def test_validation_blocks_the_write(self):
        self.me_inspector(); self.establishment_exists()
        c = self.client_as("inspector")
        r = self.post(c, "/inspections/new", {"establishment_id": "abc", "inspection_type": "", "scheduled_date": "31/12/2026"})
        html = r.data.decode()
        self.assertEqual(r.status_code, 200)
        for msg in ("Establishment ID must be a whole number", "Inspection type is required", "valid date"):
            self.assertIn(msg, html)
        self.assertFalse(self.writes)

    def test_unknown_establishment_rejected(self):
        self.me_inspector()
        c = self.client_as("inspector")
        html = self.post(c, "/inspections/new", self.FORM).data.decode()
        self.assertIn("No establishment with this ID exists", html)
        self.assertFalse(self.writes)

    def test_unregistered_inspector_cannot_create(self):
        c = self.client_as("inspector")
        r = self.post(c, "/inspections/new", self.FORM)
        self.assertEqual(r.status_code, 302)
        self.assertFalse(self.writes)

    def test_only_inspectors_create_and_csrf_required(self):
        self.me_inspector(); self.establishment_exists()
        for role in ("admin", "supervisor", "analyst"):
            self.assertEqual(self.post(self.client_as(role), "/inspections/new", self.FORM).status_code, 403, role)
        self.assertEqual(self.post(self.client_as("inspector"), "/inspections/new", self.FORM, csrf=False).status_code, 400)
        self.assertFalse(self.writes)

    def test_status_transitions(self):
        self.inspection("PLANNED")
        c = self.client_as("inspector")
        r = self.post(c, "/inspections/5/status", {"new_status": "IN_PROGRESS", "inspection_date": TODAY.isoformat()})
        self.assertEqual(r.status_code, 302)
        w = self.writes_of("execute", "UPDATE inspections")[0][2]
        self.assertEqual((w["new_status"], w["old_status"], w["iid"]), ("IN_PROGRESS", "PLANNED", 5))
        self.writes.clear()
        html = self.post(c, "/inspections/5/status", {"new_status": "COMPLETED", "inspection_date": TODAY.isoformat()}).data.decode()
        self.assertIn("choose one of IN_PROGRESS, CANCELLED", html)   # PLANNED cannot jump to COMPLETED
        self.assertFalse(self.writes)

    def test_completion_needs_result_and_notifies_supervisors(self):
        self.inspection("IN_PROGRESS")
        self.when(notify.ROLE_USERS, [{"user_id": 3}])
        c = self.client_as("inspector")
        html = self.post(c, "/inspections/5/status", {"new_status": "COMPLETED", "inspection_date": TODAY.isoformat()}).data.decode()
        self.assertIn("Overall result is required", html)
        self.assertFalse(self.writes)
        r = self.post(c, "/inspections/5/status", {"new_status": "COMPLETED", "overall_result": "NON_COMPLIANT", "inspection_date": TODAY.isoformat()})
        self.assertEqual(r.status_code, 302)
        self.assertTrue(self.writes_of("execute", "UPDATE inspections"))
        self.assertEqual(self.writes_of("execute", "INSERT INTO inspection_notifications")[0][2]["usr_id"], 3)

    def test_future_inspection_date_rejected(self):
        self.inspection("PLANNED")
        c = self.client_as("inspector")
        html = self.post(c, "/inspections/5/status", {"new_status": "IN_PROGRESS", "inspection_date": (TODAY + timedelta(days=3)).isoformat()}).data.decode()
        self.assertIn("cannot be after", html)

    def test_concurrent_change_is_detected(self):
        self.inspection("PLANNED")
        self.write_rowcount = 0
        c = self.client_as("inspector")
        r = self.post(c, "/inspections/5/status", {"new_status": "IN_PROGRESS", "inspection_date": TODAY.isoformat()})
        self.assertIn("changed by someone else", r.data.decode())
        self.assertEqual(self.commits, 0)

    def test_cannot_touch_another_inspectors_inspection(self):
        self.inspection("PLANNED", owner=99)
        c = self.client_as("inspector")
        self.assertEqual(c.get("/inspections/5/status").status_code, 403)
        self.assertEqual(self.post(c, "/inspections/5/status", {"new_status": "CANCELLED"}).status_code, 403)
        self.assertEqual(c.get("/inspections/5/checklist/new").status_code, 403)
        self.assertFalse(self.writes)

    def test_approval_supervisor_only_and_audited(self):
        self.inspection("COMPLETED", result="COMPLIANT")
        r = self.post(self.client_as("supervisor"), "/inspections/5/approve")
        self.assertEqual(r.status_code, 302)
        self.assertTrue(self.writes_of("execute", "UPDATE inspections"))
        audit = self.writes_of("execute", "INSERT INTO audit_history")[0][2]
        self.assertEqual((audit["atype"], audit["tname"], audit["rid"]), ("APPROVE", "INSPECTIONS", 5))
        self.assertEqual(self.commits, 1)
        for role in ("inspector", "admin", "analyst"):
            self.assertEqual(self.post(self.client_as(role), "/inspections/5/approve").status_code, 403, role)

    def test_approval_refused_when_not_eligible(self):
        self.inspection("IN_PROGRESS")
        self.write_rowcount = 0
        r = self.client_as("supervisor")
        resp = r.post("/inspections/5/approve", data={"_csrf": r.tok}, follow_redirects=True)
        self.assertIn("Only a completed, not-yet-approved inspection can be approved", resp.data.decode())
        self.assertEqual(self.commits, 0)
        self.assertFalse(self.writes_of("execute", "INSERT INTO audit_history"))

    def test_checklist_item_logged_by_app(self):
        self.inspection("IN_PROGRESS")
        c = self.client_as("inspector")
        r = self.post(c, "/inspections/5/checklist/new", {"item_category": "Exits", "item_description": "Exit clear", "inspection_result": "FAIL"})
        self.assertEqual(r.status_code, 302)
        self.assertTrue(self.writes_of("insert", "INSERT INTO inspection_checklist_items"))
        self.assertEqual(self.writes_of("execute", "INSERT INTO audit_history")[0][2]["tname"], "INSPECTION_CHECKLIST_ITEMS")
        bad = self.post(c, "/inspections/5/checklist/new", {"item_category": "Exits", "item_description": "x", "inspection_result": "MAYBE"}).data.decode()
        self.assertIn("choose one of PASS, FAIL, NOT_APPLICABLE", bad)

    def test_list_filters_bound(self):
        c = self.client_as("supervisor")
        c.get("/inspections", query_string={"status": "PLANNED", "itype": "x'; DROP TABLE inspections;--", "dfrom": "2026-01-01", "inspector": "7"})
        sql, params = [x for x in self.reads if "OFFSET :off" in x[0] and "FROM inspections i" in x[0]][-1]
        self.assertNotIn("DROP", sql)
        self.assertEqual((params["status"], params["inspector"], params["dfrom"]), ("PLANNED", 7, date(2026, 1, 1)))

    def test_detail_buttons_follow_role_and_state(self):
        self.inspection("COMPLETED", result="COMPLIANT")
        html = self.client_as("supervisor").get("/inspections/5").data.decode()
        self.assertIn("Approve inspection", html)
        self.assertNotIn("Update status", html)
        self.assertEqual(self.client_as("analyst").get("/inspections/5").status_code, 200)   # read-only, for risk context
        self.assertNotIn("Approve inspection", self.client_as("inspector").get("/inspections/5").data.decode())


class ScheduleTests(Stage2):
    def test_supervisor_schedules_and_inspector_is_notified(self):
        self.establishment_exists()
        self.when(lookup.ACTIVE_INSPECTORS, [{"inspector_id": 7, "full_name": "Inspector Demo", "employee_number": "E7"}])
        from modules import m_schedules
        self.when(m_schedules._INSPECTOR_USER, [{"user_id": 2}])
        c = self.client_as("supervisor")
        r = self.post(c, "/inspections/schedules/new", {"establishment_id": "162812", "inspector_id": "7", "scheduled_date": TODAY.isoformat(), "schedule_reason": "annual"})
        self.assertEqual(r.status_code, 302)
        self.assertTrue(self.writes_of("insert", "INSERT INTO inspection_schedules"))
        self.assertEqual(self.writes_of("execute", "INSERT INTO inspection_notifications")[0][2]["usr_id"], 2)
        self.assertTrue(self.writes_of("execute", "INSERT INTO audit_history"))

    def test_past_date_and_inactive_inspector_rejected_and_roles(self):
        self.establishment_exists()
        self.when(lookup.ACTIVE_INSPECTORS, [{"inspector_id": 7, "full_name": "I", "employee_number": "E7"}])
        c = self.client_as("supervisor")
        html = self.post(c, "/inspections/schedules/new", {"establishment_id": "162812", "inspector_id": "8",
                         "scheduled_date": (TODAY - timedelta(days=2)).isoformat()}).data.decode()
        self.assertIn("cannot be before", html)
        self.assertIn("Choose an active inspector", html)
        self.assertFalse(self.writes)
        for role in ("inspector", "analyst"):
            self.assertEqual(self.client_as(role).get("/inspections/schedules/new").status_code, 403, role)


# ------------------------------------------------------------------------------------------ C. Findings
class FindingTests(Stage2):
    FORM = {"inspection_id": "5", "finding_category": "Exits", "finding_description": "Blocked exit", "severity": "HIGH", "requires_action": "Y"}

    def test_record_finding(self):
        self.inspection("IN_PROGRESS")
        r = self.post(self.client_as("inspector"), "/findings/new", self.FORM)
        self.assertEqual(r.status_code, 302)
        w = self.writes_of("insert", "INSERT INTO inspection_findings")[0][2]
        self.assertEqual((w["iid"], w["sev"], w["req"]), (5, "HIGH", "Y"))
        self.assertIn("'OPEN'", self.writes_of("insert")[0][1])

    def test_validation_and_cancelled_inspection(self):
        self.inspection("IN_PROGRESS")
        c = self.client_as("inspector")
        html = self.post(c, "/findings/new", dict(self.FORM, severity="EXTREME", finding_description="")).data.decode()
        self.assertIn("choose one of LOW, MEDIUM, HIGH, CRITICAL", html)
        self.assertIn("Description is required", html)
        self.inspection("CANCELLED")
        self.assertIn("cancelled inspection", self.post(c, "/findings/new", self.FORM).data.decode())
        self.assertFalse(self.writes)

    def test_other_inspectors_inspection_is_forbidden_and_roles(self):
        self.inspection("IN_PROGRESS", owner=99)
        self.assertEqual(self.post(self.client_as("inspector"), "/findings/new", self.FORM).status_code, 403)
        for role in ("supervisor", "admin", "analyst"):
            self.assertEqual(self.post(self.client_as(role), "/findings/new", self.FORM).status_code, 403, role)

    def finding_row(self, req="Y", status="OPEN"):
        row = {"finding_id": 9, "inspection_id": 5, "finding_category": "Exits", "finding_description": "d", "severity": "HIGH",
               "requires_action": req, "finding_status": status, "created_at": datetime(2026, 12, 1), "inspection_status": "IN_PROGRESS",
               "establishment_id": 162812, "inspector_user_id": 2}
        self.when(m_findings._ONE, [row])

    def test_cannot_close_finding_with_open_actions(self):
        self.finding_row()
        self.when(m_findings._ACTION_STATE, [{"total_n": 2, "open_n": 1}])
        data = {"finding_category": "Exits", "finding_description": "d", "severity": "HIGH", "requires_action": "Y", "finding_status": "RESOLVED"}
        html = self.post(self.client_as("inspector"), "/findings/9/edit", data).data.decode()
        self.assertIn("all are COMPLETED", html)
        self.assertFalse(self.writes)
        self.when(m_findings._ACTION_STATE, [{"total_n": 2, "open_n": 0}])
        self.assertEqual(self.post(self.client_as("inspector"), "/findings/9/edit", data).status_code, 302)
        self.assertEqual(self.writes_of("execute", "UPDATE inspection_findings")[0][2]["status"], "RESOLVED")


# ------------------------------------------------------------------------------------------ D. Corrective actions
class ActionTests(Stage2):
    def owner_finding(self, owner=2):
        self.when(m_actions._FINDING_OWNER, [{"finding_id": 9, "inspection_id": 5, "severity": "HIGH", "finding_category": "Exits",
                                              "requires_action": "Y", "inspector_user_id": owner}])

    def test_create_validates_dates(self):
        self.owner_finding()
        c = self.client_as("inspector")
        data = {"finding_id": "9", "action_description": "Fix", "assigned_to": "Mr X", "assigned_date": TODAY.isoformat(),
                "due_date": (TODAY - timedelta(days=1)).isoformat()}
        self.assertIn("cannot be before", self.post(c, "/actions/new", data).data.decode())
        self.assertFalse(self.writes)
        data["due_date"] = (TODAY + timedelta(days=14)).isoformat()
        r = self.post(c, "/actions/new", data)
        self.assertEqual(r.status_code, 302)
        w = self.writes_of("insert", "INSERT INTO corrective_actions")[0]
        self.assertEqual((w[2]["fid"], w[2]["assignee"]), (9, "Mr X"))
        self.assertIn("'PENDING'", w[1])

    def test_not_your_finding_or_wrong_role(self):
        self.owner_finding(owner=99)
        data = {"finding_id": "9", "action_description": "Fix", "assigned_to": "x", "assigned_date": TODAY.isoformat(), "due_date": TODAY.isoformat()}
        self.assertEqual(self.post(self.client_as("inspector"), "/actions/new", data).status_code, 403)
        self.assertEqual(self.post(self.client_as("supervisor"), "/actions/new", data).status_code, 403)

    def action_row(self, status="PENDING", cdate=None):
        row = {"action_id": 3, "finding_id": 9, "action_description": "Fix", "assigned_to": "Mr X", "assigned_date": datetime.combine(TODAY - timedelta(days=10), datetime.min.time()),
               "due_date": datetime.combine(TODAY + timedelta(days=5), datetime.min.time()), "action_status": status, "completion_date": cdate,
               "verification_notes": None, "created_at": datetime(2026, 12, 1), "inspection_id": 5, "severity": "HIGH", "finding_category": "Exits",
               "inspector_user_id": 2}
        self.when(m_actions._ONE, [row])

    def test_completion_sets_date_and_rejects_stray_date(self):
        self.action_row()
        c = self.client_as("inspector")
        base = {"action_description": "Fix", "assigned_to": "Mr X", "due_date": (TODAY + timedelta(days=5)).isoformat(), "action_status": "COMPLETED"}
        self.assertEqual(self.post(c, "/actions/3/edit", base).status_code, 302)
        self.assertEqual(self.writes_of("execute", "UPDATE corrective_actions")[0][2]["cdate"], TODAY)
        self.writes.clear()
        html = self.post(c, "/actions/3/edit", dict(base, action_status="PENDING", completion_date=TODAY.isoformat())).data.decode()
        self.assertIn("Only a COMPLETED action has a completion date", html)
        self.assertFalse(self.writes)

    def test_overdue_rows_are_highlighted(self):
        self.when("AS days_overdue", [
            {"action_id": 3, "finding_id": 9, "inspection_id": 5, "severity": "HIGH", "description": "Fix", "assigned_to": "Mr X",
             "assigned_date": datetime(2026, 11, 1), "due_date": datetime(2026, 11, 20), "action_status": "PENDING", "completion_date": None, "days_overdue": 5}])
        html = self.client_as("supervisor").get("/actions").data.decode()
        self.assertIn("row-overdue", html)
        self.assertIn("OVERDUE (5 d)", html)

    def test_overdue_monitor_supervisor_and_admin_only(self):
        self.write_rowcount = 3
        for role in ("supervisor", "admin"):
            self.writes.clear()
            r = self.post(self.client_as(role), "/actions/monitor")
            self.assertEqual(r.status_code, 302, role)
            self.assertEqual(len(self.writes_of("execute")), 2)
        for role in ("inspector", "analyst"):
            self.assertEqual(self.post(self.client_as(role), "/actions/monitor").status_code, 403, role)


# ------------------------------------------------------------------------------------------ E. Follow-ups
class FollowupTests(Stage2):
    def setup_ctx(self, status="PENDING"):
        self.me_inspector()
        self.when(m_followups._ACTION_CTX, [{"action_id": 3, "action_status": status, "assigned_date": None, "inspection_id": 5}])

    def test_resolved_followup_can_complete_the_action(self):
        self.setup_ctx()
        data = {"action_id": "3", "follow_up_date": TODAY.isoformat(), "follow_up_result": "RESOLVED", "follow_up_notes": "ok", "complete_action": "1"}
        r = self.post(self.client_as("inspector"), "/followup/new", data)
        self.assertEqual(r.status_code, 302)
        self.assertEqual(self.writes_of("insert", "INSERT INTO follow_up_inspections")[0][2]["iid"], 5)
        self.assertTrue(self.writes_of("execute", "UPDATE corrective_actions"))
        self.assertEqual(self.writes_of("execute", "INSERT INTO audit_history")[0][2]["tname"], "FOLLOW_UP_INSPECTIONS")
        self.assertEqual(self.commits, 1)

    def test_unresolved_does_not_touch_the_action_and_validation(self):
        self.setup_ctx()
        c = self.client_as("inspector")
        self.post(c, "/followup/new", {"action_id": "3", "follow_up_date": TODAY.isoformat(), "follow_up_result": "UNRESOLVED", "complete_action": "1"})
        self.assertFalse(self.writes_of("execute", "UPDATE corrective_actions"))
        self.writes.clear()
        html = self.post(c, "/followup/new", {"action_id": "3", "follow_up_date": (TODAY + timedelta(days=2)).isoformat(), "follow_up_result": "OTHER"}).data.decode()
        self.assertIn("cannot be after", html)
        self.assertIn("choose one of RESOLVED, UNRESOLVED, PARTIALLY_RESOLVED", html)
        self.assertFalse(self.writes)

    def test_roles(self):
        self.setup_ctx()
        data = {"action_id": "3", "follow_up_date": TODAY.isoformat(), "follow_up_result": "RESOLVED"}
        for role in ("supervisor", "admin", "analyst"):
            self.assertEqual(self.post(self.client_as(role), "/followup/new", data).status_code, 403, role)


# ------------------------------------------------------------------------------------------ F. Risk
V1 = ("Critical findings: 0; High findings: 1; Medium findings: 0; Low findings: 0; Failed checklist items: 1; "
      "Actions required: 1; Corrective actions not completed: 1")


class RiskTests(Stage2):
    def insp(self, status="COMPLETED"):
        self.when(m_risk._INSPECTION, [{"inspection_id": 5, "establishment_id": 162812, "inspection_status": status, "inspection_type": "ROUTINE"}])

    def test_only_data_analyst_calculates_and_it_is_audited(self):
        self.insp()
        self.when(m_risk._NEWEST, [{"assessment_id": 55}])
        r = self.post(self.client_as("analyst"), "/risk/calculate/5")
        self.assertEqual(r.status_code, 302)
        self.assertEqual(self.writes_of("call_risk")[0][2]["iid"], 5)
        a = self.writes_of("execute", "INSERT INTO audit_history")[0][2]
        self.assertEqual((a["tname"], a["rid"]), ("RISK_ASSESSMENTS", 55))
        self.assertEqual(self.commits, 1)
        for role in ("admin", "supervisor", "inspector"):
            self.assertEqual(self.post(self.client_as(role), "/risk/calculate/5").status_code, 403, role)

    def test_repeat_calculation_needs_confirmation(self):
        self.insp()
        self.when(m_risk._HISTORY, [{"assessment_id": 1, "risk_score": 75, "risk_level": "HIGH", "assessment_method": "RULE_BASED_V1",
                                     "risk_explanation": V1, "assessed_at": datetime(2026, 12, 1), "assessed_by_name": "A"}])
        c = self.client_as("analyst")
        self.post(c, "/risk/calculate/5")
        self.assertFalse(self.writes_of("call_risk"))
        self.post(c, "/risk/calculate/5", {"confirm_repeat": "1"})
        self.assertTrue(self.writes_of("call_risk"))

    def test_oracle_error_is_shown_without_internals_and_cancelled_blocked(self):
        self.insp()
        self.write_error = "Access denied: requires DATA ANALYST"
        c = self.client_as("analyst")
        r = c.post("/risk/calculate/5", data={"_csrf": c.tok}, follow_redirects=True)
        self.assertIn("Access denied", r.data.decode())
        self.assertEqual(self.commits, 0)
        self.write_error = None
        self.insp("CANCELLED")
        r = c.post("/risk/calculate/5", data={"_csrf": c.tok}, follow_redirects=True)
        self.assertIn("cancelled inspection cannot be assessed", r.data.decode())

    def test_detail_shows_breakdown_and_labels_rule_based(self):
        self.insp()
        self.when(m_risk._HISTORY, [
            {"assessment_id": 2, "risk_score": 75, "risk_level": "HIGH", "assessment_method": "RULE_BASED_V1", "risk_explanation": V1,
             "assessed_at": datetime(2026, 12, 2), "assessed_by_name": "Analyst"},
            {"assessment_id": 1, "risk_score": 75, "risk_level": "HIGH", "assessment_method": "RULE_BASED_DEMO", "risk_explanation": "Illustrative",
             "assessed_at": datetime(2026, 12, 1), "assessed_by_name": None}])
        html = self.client_as("analyst").get("/risk/inspection/5").data.decode()
        for t in ("reproduces the stored score", "illustrative demo row", "not machine learning", "Calculate risk"):
            self.assertIn(t, html)
        self.assertNotIn("Calculate risk", self.client_as("supervisor").get("/risk/inspection/5").data.decode())

    def test_list_shows_method_note(self):
        html = self.client_as("admin").get("/risk").data.decode()
        self.assertIn("RULE-BASED SCORES", html)
        self.assertIn("It is not machine learning", html)


# ------------------------------------------------------------------------------------------ G/H. Analytics + Prediction
class AnalyticsTests(Stage2):
    def test_page_separates_census_from_inspection_data(self):
        self.when(m_analytics.QUERIES["find_severity"], [{"k": "HIGH", "n": 2}, {"k": "LOW", "n": 1}])
        self.when(m_analytics.QUERIES["act_status"], [{"k": "OVERDUE (calculated)", "n": 2}, {"k": "COMPLETED", "n": 1}])
        self.when(m_analytics.QUERIES["totals"], [{"insp_n": 3, "insp_synth_n": 1, "find_n": 3, "act_n": 3, "risk_n": 2, "fu_n": 1}])
        html = self.client_as("analyst").get("/analytics").data.decode()
        for t in ("2017 CENSUS DATA", "INSPECTION RECORDS", "Findings by severity", "Corrective-action status", "Corrective actions: 2 of 3 are overdue",
                  "not machine learning", "Refresh now"):
            self.assertIn(t, html)

    def test_refresh_needs_csrf_and_inspector_cannot_view(self):
        c = self.client_as("analyst")
        self.assertEqual(self.post(c, "/analytics/refresh", csrf=False).status_code, 400)
        self.assertEqual(self.client_as("inspector").get("/analytics").status_code, 403)

    def test_csv_export_neutralises_formulas_and_whitelists_names(self):
        self.when(m_analytics.EXPORTS["actions"], [{"action_id": 1, "assigned_to": "=HYPERLINK(\"http://x\")", "due_date": datetime(2026, 12, 1)}])
        c = self.client_as("supervisor")
        r = c.get("/analytics/export/actions.csv")
        self.assertEqual(r.status_code, 200)
        self.assertIn("text/csv", r.headers["Content-Type"])
        self.assertIn("'=HYPERLINK", r.data.decode())
        self.assertEqual(c.get("/analytics/export/users.csv").status_code, 404)
        self.assertEqual(c.get("/analytics/export/..%2Fetc.csv").status_code, 404)


class PredictionTests(Stage2):
    def test_honest_about_ml_and_data_readiness(self):
        html = self.client_as("analyst").get("/prediction").data.decode()
        self.assertIn("No machine-learning model is trained or used", html)
        self.assertIn("NOT justified yet", html)
        self.assertIn("Not met", html)
        self.assertNotIn("accuracy", html.lower())

    def test_simulator(self):
        c = self.client_as("analyst")
        html = c.get("/prediction?sim=1&high=1&failed=1&required=1&pending=1").data.decode()
        self.assertIn("Simulated score: 75 / 100 - HIGH", html)
        self.assertIn("Simulated score: 100 / 100 - CRITICAL", c.get("/prediction?sim=1&critical=5").data.decode())
        bad = c.get("/prediction?sim=1&high=abc").data.decode()
        self.assertIn("must be a whole number", bad)
        self.assertNotIn("Simulated score", bad)

    def test_roles(self):
        for role, code in (("admin", 200), ("analyst", 200), ("supervisor", 403), ("inspector", 403)):
            self.assertEqual(self.client_as(role).get("/prediction").status_code, code, role)


# ------------------------------------------------------------------------------------------ I. Ask the System
class AskTests(Stage2):
    BRIEF = {"How many establishments are registered?": "est_total",
             "Which districts have the highest establishment counts?": "est_districts",
             "How many inspections are in progress?": "insp_status",
             "Which corrective actions are outstanding?": "actions_outstanding",
             "What is the latest risk assessment?": "risk_latest",
             "Which findings require management attention?": "findings_attention",
             "Which corrective actions are overdue?": "actions_overdue",
             "Which inspections have high or critical risk?": "risk_high"}

    def test_questions_from_the_brief_map_to_the_right_query(self):
        for q, want in self.BRIEF.items():
            intent, _ = m_ask.match(q, "analyst")
            self.assertIsNotNone(intent, q)
            self.assertEqual(intent["id"], want, q)

    def test_every_example_is_understood_by_its_own_role(self):
        for it in m_ask.INTENTS:
            for role in it["roles"]:
                got, _ = m_ask.match(it["example"], role)
                self.assertEqual(got["id"] if got else None, it["id"], f"{role}: {it['example']}")

    def test_unsupported_question_is_declined_honestly(self):
        html = self.client_as("analyst").get("/ask", query_string={"q": "What will the weather be like tomorrow?"}).data.decode()
        self.assertIn("I can't answer that from the available data", html)

    def test_status_word_is_extracted(self):
        _, p = m_ask.match("How many inspections are in progress?", "analyst")
        self.assertEqual(p, {"status": "IN_PROGRESS"})

    def test_user_text_never_reaches_sql(self):
        c = self.client_as("analyst")
        c.get("/ask", query_string={"q": "show inspection 1; DROP TABLE inspections; --"})
        sql, params = self.reads[-1]
        intent = next(i for i in m_ask.INTENTS if i["id"] == "inspection_lookup")
        self.assertEqual(sql, intent["sql"])
        self.assertEqual(params, {"num": 1})
        self.assertNotIn("DROP", sql)

    def test_role_restricted_intents_and_every_sql_is_read_only(self):
        a, _ = m_ask.match("What changes were made recently?", "analyst")
        self.assertTrue(a is None or a["id"] != "audit_recent")
        b, _ = m_ask.match("What changes were made recently?", "admin")
        self.assertEqual(b["id"], "audit_recent")
        for it in m_ask.INTENTS:
            db.assert_read_only(it["sql"])
            self.assertNotIn("{", it["sql"])
        for role in ("inspector", "supervisor"):
            self.assertEqual(self.client_as(role).get("/ask").status_code, 403, role)

    def test_answer_text_and_table_render(self):
        self.when("FROM corrective_actions a JOIN inspection_findings f ON f.finding_id = a.finding_id WHERE a.action_status <> 'COMPLETED'",
                  [{"action_id": 3, "description": "Fix", "assigned_to": "Mr X", "due_date": datetime(2026, 12, 20), "status": "PENDING", "severity": "HIGH"}])
        html = self.client_as("analyst").get("/ask", query_string={"q": "Which corrective actions are outstanding?"}).data.decode()
        self.assertIn("1 outstanding corrective action(s) shown", html)
        self.assertIn("Mr X", html)
        self.assertIn("Show the exact fixed query", html)


# ------------------------------------------------------------------------------------------ J. Notifications
class NotificationTests(Stage2):
    def test_only_own_notifications_are_queried(self):
        self.client_as("inspector").get("/notifications?status=UNREAD")
        sql, params = [x for x in self.reads if "FROM inspection_notifications t" in x[0] and "OFFSET" in x[0]][-1]
        self.assertEqual((params["usr_id"], params["status"]), (2, "UNREAD"))

    def test_mark_read_scoped_to_user_and_csrf(self):
        c = self.client_as("inspector")
        self.assertEqual(self.post(c, "/notifications/read", {"notification_id": "9"}, csrf=False).status_code, 400)
        self.assertEqual(self.post(c, "/notifications/read", {"notification_id": "9"}).status_code, 302)
        w = self.writes_of("execute", "UPDATE inspection_notifications")[0][2]
        self.assertEqual((w["nid"], w["usr_id"]), (9, 2))
        self.writes.clear()
        self.post(c, "/notifications/read", {"notification_id": "all"})
        self.assertEqual(self.writes_of("execute")[0][2], {"usr_id": 2})
        self.writes.clear()
        self.post(c, "/notifications/read", {"notification_id": "9 OR 1=1"})
        self.assertFalse(self.writes)

    def test_every_role_can_open(self):
        for role in USER:
            self.assertEqual(self.client_as(role).get("/notifications").status_code, 200, role)


# ------------------------------------------------------------------------------------------ K. Users
class UserTests(Stage2):
    def user_row(self, uid=5, role="INSPECTION SUPERVISOR", active="Y", inspector_id=None):
        row = {"user_id": uid, "username": "target", "full_name": "T", "email": None, "role_name": role, "is_active": active, "created_at": datetime(2026, 1, 1),
               "has_password": "Yes", "password_changed": None, "inspector_id": inspector_id, "employee_number": None, "password_hash": "SECRET-HASH"}
        self.when(m_users._ONE, [row]); self.when(m_users._LIST, [row])

    def test_admin_only_and_no_hash_ever_shown(self):
        self.user_row()
        for role in ("inspector", "supervisor", "analyst"):
            self.assertEqual(self.client_as(role).get("/users").status_code, 403, role)
        c = self.client_as("admin")
        for url in ("/users", "/users/5"):
            self.assertNotIn("SECRET-HASH", c.get(url).data.decode())
        for sql in (m_users.CATALOG["usr_list"], m_users.CATALOG["usr_one"]):
            self.assertNotIn("password_hash", sql.lower())

    def test_create_user_hashes_password_and_audits(self):
        self.when(m_users._ROLES, [{"role_id": 4, "role_name": "DATA ANALYST"}])
        c = self.client_as("admin")
        data = {"username": "new.analyst", "full_name": "New A", "email": "a@x.rw", "role_id": "4", "password": "Str0ng-Passw0rd", "password2": "Str0ng-Passw0rd"}
        r = self.post(c, "/users/new", data)
        self.assertEqual(r.status_code, 302)
        cred = self.writes_of("execute", "INSERT INTO app_user_credentials")[0][2]
        self.assertTrue(passwords.verify_password(cred["h"], "Str0ng-Passw0rd"))
        self.assertNotIn("Str0ng-Passw0rd", str(self.writes))
        self.assertEqual(self.writes_of("execute", "INSERT INTO audit_history")[0][2]["tname"], "APP_USERS")
        self.assertEqual(self.commits, 1)

    def test_create_user_validation(self):
        self.when(m_users._ROLES, [{"role_id": 4, "role_name": "DATA ANALYST"}])
        c = self.client_as("admin")
        html = self.post(c, "/users/new", {"username": "bad name!", "full_name": "x", "email": "nope", "role_id": "99", "password": "short", "password2": "x"}).data.decode()
        for t in ("letters, digits", "valid email", "valid role"):
            self.assertIn(t, html)
        self.assertFalse(self.writes)

    def test_cannot_deactivate_self_or_last_admin_or_change_own_role(self):
        c = self.client_as("admin")
        self.user_row(uid=1, role="ADMINISTRATOR")
        r = c.post("/users/1/active", data={"_csrf": c.tok, "active": "N"}, follow_redirects=True)
        self.assertIn("cannot change your own account status", r.data.decode())
        self.user_row(uid=5, role="ADMINISTRATOR")
        self.when(m_users._ADMIN_COUNT, [{"total_n": 0}])
        r = c.post("/users/5/active", data={"_csrf": c.tok, "active": "N"}, follow_redirects=True)
        self.assertIn("last active administrator", r.data.decode())
        self.assertFalse(self.writes)
        self.when(m_users._ROLES, [{"role_id": 1, "role_name": "ADMINISTRATOR"}])
        self.user_row(uid=1, role="ADMINISTRATOR")
        html = self.post(c, "/users/1/role", {"role_id": "1"}).data.decode()
        self.assertIn("cannot change your own role", html)

    def test_deactivate_other_user_is_audited(self):
        self.user_row()
        c = self.client_as("admin")
        self.assertEqual(self.post(c, "/users/5/active", {"active": "N"}).status_code, 302)
        self.assertEqual(self.writes_of("execute", "UPDATE app_users")[0][2], {"flag": "N", "usr_id": 5})
        self.assertEqual(self.writes_of("execute", "INSERT INTO audit_history")[0][2]["tname"], "APP_USERS")

    def test_password_reset_falls_back_to_insert(self):
        self.user_row()
        self.write_rowcount = 0     # no credential row yet
        c = self.client_as("admin")
        r = self.post(c, "/users/5/password", {"password": "An0ther-Good-One", "password2": "An0ther-Good-One"})
        self.assertEqual(r.status_code, 302)
        self.assertTrue(self.writes_of("execute", "UPDATE app_user_credentials"))
        self.assertTrue(self.writes_of("execute", "INSERT INTO app_user_credentials"))
        self.assertNotIn("An0ther-Good-One", str(self.writes))

    def test_register_inspector_only_for_inspector_role(self):
        self.user_row(role="INSPECTION SUPERVISOR")
        c = self.client_as("admin")
        self.assertEqual(self.post(c, "/users/5/inspector", {"employee_number": "E1"}).status_code, 302)
        self.assertFalse(self.writes)
        self.user_row(role="FIRE SAFETY INSPECTOR")
        self.assertEqual(self.post(c, "/users/5/inspector", {"employee_number": "E1", "specialization": "Electrical"}).status_code, 302)
        self.assertTrue(self.writes_of("insert", "INSERT INTO inspectors"))


# ------------------------------------------------------------------------------------------ L. Audit
class AuditTests(Stage2):
    def test_roles(self):
        for role, code in (("admin", 200), ("supervisor", 200), ("analyst", 403), ("inspector", 403)):
            self.assertEqual(self.client_as(role).get("/audit").status_code, code, role)

    def test_filters_bound_and_rows_rendered(self):
        self.when(m_audit._LIST, [
            {"audit_id": 7, "action_date": datetime(2026, 12, 1, 10, 30), "username": None, "full_name": None, "action_type": "UPDATE", "table_name": "INSPECTIONS",
             "record_id": 5, "action_description": "Status changed", "old_short": "STATUS=PLANNED", "new_short": "STATUS=IN_PROGRESS"},
            {"audit_id": 8, "action_date": datetime(2026, 12, 1, 11, 0), "username": "supervisor_demo", "full_name": "S", "action_type": "APPROVE",
             "table_name": "INSPECTIONS", "record_id": 5, "action_description": "[app] Inspection 5 approved", "old_short": None, "new_short": None}])
        c = self.client_as("admin")
        html = c.get("/audit", query_string={"table": "inspections", "action": "UPDATE", "record": "5", "text": "x'; DROP TABLE a;--", "dfrom": "2026-12-01"}).data.decode()
        sql, params = [x for x in self.reads if "OFFSET :off" in x[0] and "audit_history" in x[0]][-1]
        self.assertEqual((params["tname"], params["atype"], params["record"]), ("INSPECTIONS", "UPDATE", 5))
        self.assertNotIn("DROP", sql)
        for t in ("Unknown (no application user set)", "Oracle trigger", "application", "STATUS=IN_PROGRESS"):
            self.assertIn(t, html)

    def test_detail(self):
        c = self.client_as("supervisor")
        self.assertEqual(c.get("/audit/999").status_code, 404)
        self.when(m_audit._ONE, [{"audit_id": 7, "action_date": datetime(2026, 12, 1), "username": "inspector_demo", "full_name": "I", "action_type": "UPDATE",
                                  "table_name": "INSPECTIONS", "record_id": 5, "action_description": "d", "old_value": "A=1", "new_value": "A=2"}])
        html = c.get("/audit/7").data.decode()
        self.assertIn("A=1", html)
        self.assertIn("A=2", html)


# ------------------------------------------------------------------------------------------ cross-cutting
class DashboardStillWorks(Stage2):
    def test_dashboard_and_nav_for_every_role(self):
        for role in USER:
            c = self.client_as(role)
            html = c.get("/").data.decode()
            self.assertIn("Management attention", html)
            self.assertIn("190,288", html)

    def test_dashboard_cache_cleared_after_writes(self):
        self.inspection("PLANNED")
        c = self.client_as("inspector")
        c.get("/")
        n1 = len(self.queries_run)
        self.post(c, "/inspections/5/status", {"new_status": "IN_PROGRESS", "inspection_date": TODAY.isoformat()})
        c.get("/")
        self.assertEqual(len(self.queries_run), 2 * n1)   # reloaded from "Oracle" after the change


class WriteLayerTests(unittest.TestCase):
    def test_write_guard(self):
        db.assert_write_allowed("UPDATE t SET a = :a WHERE id = :i")
        db.assert_write_allowed("INSERT INTO t (a) VALUES (:a) RETURNING id INTO :new_id")
        for bad in ("DELETE FROM t", "DROP TABLE t", "UPDATE t SET a = 1; DELETE FROM t", "MERGE INTO t USING x ON (1=1)", "SELECT * FROM t",
                    "INSERT INTO t VALUES (1); COMMIT", "TRUNCATE TABLE t", "UPDATE t SET a = 1 WHERE EXECUTE = 1"):
            with self.assertRaises(ValueError, msg=bad):
                db.assert_write_allowed(bad)

    def test_friendly_errors_never_leak_internals(self):
        f = db.friendly_write_error
        self.assertIn("due date cannot be earlier", f(Exception("ORA-02290: check constraint (LECTURER.CHK_ACTION_DATES) violated")))
        self.assertIn("linked record does not exist", f(Exception("ORA-02291: integrity constraint (LECTURER.FK_X) violated - parent key not found")))
        self.assertIn("Access denied", f(Exception("ORA-20003: Access denied: requires DATA ANALYST\nORA-06512: at LECTURER.REQUIRE_APP_ROLE")))
        self.assertIn("already exists", f(Exception("ORA-00001: unique constraint (LECTURER.SYS_C0012) violated")))
        generic = f(Exception("ORA-99999: secret internal stack LECTURER.SOMETABLE"))
        self.assertNotIn("SOMETABLE", generic)


class SqlCatalogTests(unittest.TestCase):
    """Static checks over every SQL statement the application can run (no database needed)."""

    def test_every_statement_is_guarded_and_uses_real_columns(self):
        from tests import catalog, sqlcheck
        stmts = catalog.all_statements()
        self.assertGreater(len(stmts), 100)
        for name, sql in stmts.items():
            (db.assert_write_allowed if catalog.is_write(sql) else db.assert_read_only)(sql)
            self.assertEqual(sqlcheck.check(sql), [], name)
            self.assertNotRegex(sql, r"\{[a-z_]+\}", name)   # no leftover f-string placeholders
            self.assertNotIn("%s", sql, name)
            if catalog.is_write(sql) and "RETURNING" in sql.upper():
                self.assertIn("INTO :new_id", sql, name)

    def test_no_bind_variable_is_an_oracle_reserved_word(self):
        """Names such as :level or :uid can raise ORA-01745 on Oracle, so they must not be used as bind names."""
        import re
        from tests import catalog
        reserved = {"level", "uid", "user", "size", "date", "number", "mode", "session", "start", "share", "row", "rows", "resource", "comment", "file",
                    "public", "option", "order", "group", "table", "select", "where", "from", "into", "values", "set", "index", "check", "default",
                    "access", "audit", "char", "column", "current", "decimal", "float", "integer", "long", "lock", "raw", "rowid", "rownum", "sysdate",
                    "trigger", "union", "unique", "validate", "varchar", "varchar2", "view", "with", "null", "like", "of", "on", "to", "as", "by", "for"}
        for name, sql in catalog.all_statements().items():
            for b in re.findall(r":([A-Za-z_][A-Za-z0-9_]*)", re.sub(r"'[^']*'", "''", sql)):
                self.assertNotIn(b.lower(), reserved, f"{name}: :{b}")

    def test_checker_catches_a_typo(self):
        from tests import sqlcheck
        self.assertTrue(sqlcheck.check("SELECT i.inspection_idd FROM inspections i"))
        self.assertTrue(sqlcheck.check("INSERT INTO corrective_actions (finding_id, nonsense) VALUES (:a, :b)"))


if __name__ == "__main__":
    unittest.main(verbosity=2)
