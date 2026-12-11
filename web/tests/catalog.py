"""Collects every SQL statement the application can run (used by the static tests and by selftest.py)."""
import importlib

MODULES = ("m_establishments", "m_inspections", "m_schedules", "m_findings", "m_actions", "m_followups", "m_risk",
           "m_notifications", "m_audit", "m_users", "m_analytics", "m_prediction", "m_ask")


def all_statements():
    import modules.routes  # noqa: F401  (imports every module)
    from dashboard.queries import QUERIES
    cat = {}
    for name in MODULES:
        cat.update({f"{name}.{k}": v for k, v in importlib.import_module("modules." + name).CATALOG.items()})
    for mod in ("core.audit", "core.lookup", "core.notify"):
        cat.update({f"{mod}.{k}": v for k, v in importlib.import_module(mod).CATALOG.items()})
    cat.update({f"dashboard.{k}": v for k, v in QUERIES.items()})
    return cat


def is_write(sql):
    return sql.strip().upper().startswith(("INSERT", "UPDATE"))
