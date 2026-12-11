"""Role names exactly as stored in APP_ROLES.ROLE_NAME, mapped to internal keys."""
ADMIN, INSPECTOR, SUPERVISOR, ANALYST = "admin", "inspector", "supervisor", "analyst"

ROLE_KEYS = {
    "ADMINISTRATOR": ADMIN,
    "FIRE SAFETY INSPECTOR": INSPECTOR,
    "INSPECTION SUPERVISOR": SUPERVISOR,
    "DATA ANALYST": ANALYST,
}
DB_ROLE_NAMES = {v: k for k, v in ROLE_KEYS.items()}
ALL_ROLES = tuple(ROLE_KEYS.values())


def normalize_role_name(name):
    """Trim, collapse repeated spaces and upper-case (mirrors Oracle's UPPER(TRIM()))."""
    return " ".join((name or "").upper().split())


def role_key(name):
    return ROLE_KEYS.get(normalize_role_name(name))
