"""Navigation + module registry with the APPROVED role matrix.

Admin: all modules. Inspector: inspections, findings, corrective actions (+ follow-ups).
Supervisor: review/approve (read access to operational records, risk, analytics, audit).
Analyst: analytics, risk, prediction, Ask the System.
All twelve modules are implemented (Stage 2)."""
from auth.roles import ADMIN, ALL_ROLES, ANALYST, INSPECTOR, SUPERVISOR

_OPS = (ADMIN, INSPECTOR, SUPERVISOR)

MODULES = [
    dict(slug="establishments", label="Establishments", icon="▤", roles=ALL_ROLES, built=True,
         tables=["ESTABLISHMENTS_CLEAN", "CENSUS_STAGING"],
         desc="Browse and search the 2017 census establishments. (New-establishment registration is deliberately postponed.)"),
    dict(slug="inspections", label="Inspections", icon="✓", roles=_OPS, built=True,
         tables=["INSPECTIONS", "INSPECTORS", "INSPECTION_SCHEDULES"],
         desc="Scheduling, inspector assignment, inspection history, status updates and supervisor approval."),
    dict(slug="findings", label="Inspection Findings", icon="!", roles=_OPS, built=True,
         tables=["INSPECTION_FINDINGS", "INSPECTION_CHECKLIST_ITEMS", "INSPECTION_EVIDENCE"],
         desc="Finding category, severity, status and corrective-action requirement."),
    dict(slug="actions", label="Corrective Actions", icon="⚒", roles=_OPS, built=True,
         tables=["CORRECTIVE_ACTIONS"],
         desc="Assigned and due dates, responsible person, status, overdue tracking."),
    dict(slug="followup", label="Follow-up Inspections", icon="↻", roles=_OPS, built=True,
         tables=["FOLLOW_UP_INSPECTIONS"], desc="Verification of corrective actions."),
    dict(slug="risk", label="Risk Assessments", icon="▲", roles=(ADMIN, SUPERVISOR, ANALYST), built=True,
         tables=["RISK_ASSESSMENTS"],
         desc="Rule-based assessments (calculation by Data Analysts only, via CALCULATE_INSPECTION_RISK)."),
    dict(slug="analytics", label="Analytics and Reports", icon="≣", roles=(ADMIN, SUPERVISOR, ANALYST), built=True,
         tables=["ESTABLISHMENTS_CLEAN", "CENSUS_STAGING"], desc="Census and inspection analytics."),
    dict(slug="prediction", label="Prediction Centre", icon="∿", roles=(ADMIN, ANALYST), built=True,
         tables=["(simulated training data; no real outcomes exist)"], desc="Illustrative machine-learning risk model."),
    dict(slug="ask", label="Ask the System", icon="?", roles=(ADMIN, ANALYST), built=True,
         tables=["(fixed, read-only queries)"], desc="Natural-language questions answered from a fixed list of safe queries."),
    dict(slug="notifications", label="Notifications", icon="●", roles=ALL_ROLES, built=True,
         tables=["INSPECTION_NOTIFICATIONS"], desc="Your inspection notifications."),
    dict(slug="users", label="User Management", icon="☺", roles=(ADMIN,), built=True,
         tables=["APP_USERS", "APP_ROLES", "APP_USER_CREDENTIALS"], desc="Users, roles and passwords."),
    dict(slug="audit", label="Audit History", icon="☰", roles=(ADMIN, SUPERVISOR), built=True,
         tables=["AUDIT_HISTORY"], desc="Who changed what, with previous and new values."),
]


def nav_for_role(role_key):
    return [m for m in MODULES if role_key in m["roles"]]
