"""Action permissions (approved matrix). Enforced by route decorators on the server;
templates call can() only to decide which buttons to show."""
from auth.roles import ADMIN, ANALYST, INSPECTOR, SUPERVISOR

PERMS = {
    "inspection.write": (INSPECTOR,),            # create / update own inspections, checklist
    "inspection.approve": (SUPERVISOR,),
    "schedule.manage": (SUPERVISOR, ADMIN),
    "finding.write": (INSPECTOR,),
    "action.write": (INSPECTOR,),
    "action.monitor": (SUPERVISOR, ADMIN),       # overdue check + overdue notifications
    "followup.write": (INSPECTOR,),
    "risk.calculate": (ANALYST,),                # CALCULATE_INSPECTION_RISK allows DATA ANALYST only
    "users.manage": (ADMIN,),
}


def can(role_key, perm):
    return role_key in PERMS.get(perm, ())
