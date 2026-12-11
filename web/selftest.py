"""Self-test (Stage 1 + Stage 2). Run:  python selftest.py            (read-only checks)
                                      python selftest.py --write-test   (adds a full workflow that is ALWAYS rolled back)

Default mode is READ-ONLY: SELECT statements, EXPLAIN PLAN (compiles every application SQL statement without running it),
and the existing SET_CURRENT_APP_USER / DBMS_SESSION.CLEAR_IDENTIFIER (session identifier only, nothing stored).

--write-test creates an inspection, checklist item, finding, corrective action and follow-up, runs CALCULATE_INSPECTION_RISK
as a Data Analyst and inspects the audit trail - all inside ONE transaction that is rolled back at the end, so nothing is saved.
(Oracle identity values used inside a rolled-back transaction are consumed, so you may see gaps in ID numbers afterwards.)
"""
import re
import sys
import time
from datetime import date, timedelta

import db
from auth.roles import role_key
from dashboard.queries import COLUMNS_USED, QUERIES
from dashboard import service

results = []


def _versions():
    from importlib.metadata import PackageNotFoundError, version
    out = [f"Python {sys.version.split()[0]}"]
    for pkg in ("Flask", "Werkzeug", "oracledb", "python-dotenv"):
        try:
            out.append(f"{pkg} {version(pkg)}")
        except PackageNotFoundError:
            out.append(f"{pkg} NOT INSTALLED")
    return ", ".join(out)


print("Environment:", _versions(), "\n")


def check(name, fn):
    try:
        status, detail = fn()
    except db.DatabaseUnavailable as exc:
        status, detail = "FAIL", str(exc)
    except Exception as exc:
        status, detail = "FAIL", f"{type(exc).__name__}: {exc}"
    results.append((status, name, detail))
    print(f"[{status}] {name}\n        {detail}")


def t_config():
    return ("PASS", "Oracle settings present in .env") if db.is_configured() else ("FAIL", "ORACLE_USER / ORACLE_PASSWORD / ORACLE_DSN are still placeholders in .env")


def t_connect():
    ok, msg = db.test_connection()
    who = db.fetch_all("SELECT USER AS u, SYS_CONTEXT('USERENV','CON_NAME') AS pdb FROM dual")[0]
    return ("PASS", f"{msg} Schema={who['u']}, container={who['pdb']}") if ok else ("FAIL", msg)


def t_counts():
    out, bad = [], False
    for t in ("CENSUS_STAGING", "ESTABLISHMENTS", "ESTABLISHMENTS_CLEAN"):
        n = db.fetch_all(f"SELECT COUNT(*) AS n FROM {t}")[0]["n"]
        out.append(f"{t}={n:,}")
        bad |= n != 190288
    return ("WARN" if bad else "PASS", ", ".join(out) + ("" if not bad else "  (expected 190,288 each)"))


def t_columns():
    missing = []
    for table, cols in COLUMNS_USED.items():
        have = {r["column_name"] for r in db.fetch_all(
            "SELECT column_name FROM user_tab_columns WHERE table_name = :t", {"t": table})}
        missing += [f"{table}.{c}" for c in cols if c not in have]
    return ("FAIL", "Missing columns: " + ", ".join(missing)) if missing else ("PASS", "Every column used by the app exists")


def t_objects():
    rows = db.fetch_all("SELECT object_name, status FROM user_objects WHERE object_name IN "
                        "('SET_CURRENT_APP_USER','REQUIRE_APP_ROLE','CALCULATE_INSPECTION_RISK') AND object_type='PROCEDURE'")
    found = {r["object_name"]: r["status"] for r in rows}
    need = ["SET_CURRENT_APP_USER", "REQUIRE_APP_ROLE", "CALCULATE_INSPECTION_RISK"]
    bad = [n for n in need if found.get(n) != "VALID"]
    return ("FAIL", "Not found/valid: " + ", ".join(bad)) if bad else ("PASS", "Procedures present and VALID: " + ", ".join(need))


def t_triggers():
    rows = db.fetch_all("SELECT trigger_name, status FROM user_triggers WHERE trigger_name IN "
                        "('TRG_INSPECTIONS_AUDIT','TRG_FINDINGS_AUDIT','TRG_CORRECTIVE_ACTIONS_AUDIT')")
    bad = [r["trigger_name"] for r in rows if r["status"] != "ENABLED"]
    if len(rows) < 3 or bad:
        return "WARN", f"Found {len(rows)}/3 audit triggers; not enabled: {bad}"
    return "PASS", "3 audit triggers present and ENABLED"


def t_users():
    rows = db.fetch_all("SELECT u.username, u.is_active, r.role_name, "
                        "(SELECT COUNT(*) FROM app_user_credentials c WHERE c.user_id = u.user_id) AS has_cred "
                        "FROM app_users u JOIN app_roles r ON r.role_id = u.role_id ORDER BY u.user_id")
    lines, warn = [], False
    for r in rows:
        k = role_key(r["role_name"])
        cred = "password set" if r["has_cred"] else "NO PASSWORD YET"
        warn |= (not r["has_cred"]) or k is None
        lines.append(f"{r['username']} [{r['role_name']} -> {k}] active={r['is_active']} {cred}")
    status = "WARN" if warn else "PASS"
    if warn:
        lines.append("Run:  python set_password.py --demo-users")
    return status, "; ".join(lines)


def t_identifier():
    with db.app_connection("admin_demo") as conn:
        got = db.fetch_all("SELECT SYS_CONTEXT('USERENV','CLIENT_IDENTIFIER') AS c FROM dual", conn=conn)[0]["c"]
    if str(got).upper() != "ADMIN_DEMO":
        return "FAIL", f"CLIENT_IDENTIFIER inside request was {got!r}, expected admin_demo"
    with db.plain_connection() as conn:
        after = db.fetch_all("SELECT SYS_CONTEXT('USERENV','CLIENT_IDENTIFIER') AS c FROM dual", conn=conn)[0]["c"]
    if after is not None:
        return "FAIL", f"Identifier leaked into the pool: {after!r}"
    return "PASS", f"SET_CURRENT_APP_USER set the identifier ({got!r}) on the request connection and it is cleared afterwards"


def t_link():
    r = db.fetch_all("SELECT COUNT(*) AS linked, SUM(CASE WHEN e.establishment_id <> c.establishment_id THEN 1 ELSE 0 END) AS id_diff "
                     "FROM establishments_clean c JOIN establishments e ON e.source_record_id = c.source_record_id")[0]
    diff = int(r["id_diff"] or 0)
    return ("PASS" if diff == 0 else "WARN",
            f"{int(r['linked']):,} clean rows link to ESTABLISHMENTS via SOURCE_RECORD_ID; ESTABLISHMENT_ID differs in {diff:,} rows")


def t_dashboard():
    t0 = time.time()
    view = service.load_fresh("admin_demo", 190288)
    secs = time.time() - t0
    if view["errors"]:
        return "FAIL", f"{len(view['errors'])} query error(s): {view['errors']}"
    k = {x["label"]: x["value"] for x in view["inspection"]["kpis"]}
    return "PASS", f"All {len(QUERIES)} dashboard queries ran in {secs:.1f}s. Census total={view['census']['total']:,}; KPIs={k}"


def t_sql_compile():
    """Compile every statement the application can run, using EXPLAIN PLAN (nothing is executed or changed)."""
    from tests import catalog
    stmts = catalog.all_statements()
    bad, done = [], 0
    with db.plain_connection() as conn:
        with conn.cursor() as cur:
            for name, sql in stmts.items():
                text = re.sub(r"\s+RETURNING\s+\w+\s+INTO\s+:new_id", "", sql, flags=re.I)
                names = set(re.findall(r":([A-Za-z_][A-Za-z0-9_]*)", re.sub(r"'[^']*'", "''", text)))
                binds = {n: (0 if n == "off" else 25 if n == "lim" else None) for n in names}
                try:
                    cur.execute("EXPLAIN PLAN FOR " + text, binds)
                    done += 1
                except Exception as exc:
                    bad.append(f"{name}: {str(exc).splitlines()[0][:150]}")
        conn.rollback()
    return ("FAIL", f"{len(bad)} of {len(stmts)} statements do not compile: " + " | ".join(bad)) if bad else \
           ("PASS", f"All {done} application SQL statements compile on this database (EXPLAIN PLAN; nothing executed)")


def t_write_workflow():
    """Full create -> update -> risk -> audit workflow in one transaction, then ROLLBACK."""
    from modules import m_actions, m_findings, m_followups, m_inspections
    from core import audit as core_audit
    notes = []
    with db.plain_connection() as conn:
        def as_user(name):
            with conn.cursor() as cur:
                cur.callproc("SET_CURRENT_APP_USER", [name])

        def one(sql, **b):
            return db.fetch_all(sql, b, conn=conn)

        before = one("SELECT (SELECT COUNT(*) FROM inspections) AS i, (SELECT COUNT(*) FROM inspection_findings) AS f, "
                     "(SELECT COUNT(*) FROM corrective_actions) AS a, (SELECT COUNT(*) FROM audit_history) AS h, "
                     "(SELECT COUNT(*) FROM risk_assessments) AS r FROM dual")[0]
        insp = one("SELECT n.inspector_id, n.user_id FROM inspectors n JOIN app_users u ON u.user_id = n.user_id "
                   "WHERE UPPER(u.username) = 'INSPECTOR_DEMO' AND n.inspector_status = 'ACTIVE'")
        est = one("SELECT MIN(establishment_id) AS e FROM establishments")
        if not insp or not est or est[0]["e"] is None:
            return "WARN", "Skipped: inspector_demo has no ACTIVE INSPECTORS row, or no establishments exist."
        nid, uid, eid = insp[0]["inspector_id"], insp[0]["user_id"], est[0]["e"]
        as_user("inspector_demo")
        iid = db.insert_returning(conn, m_inspections._INSERT, dict(eid=eid, nid=nid, itype="SELFTEST", sdate=date.today(), notes="rolled back"))
        db.execute(conn, m_inspections._STATUS_UPDATE, dict(new_status="IN_PROGRESS", result=None, idate=date.today(), notes=None, iid=iid, old_status="PLANNED"))
        db.insert_returning(conn, m_inspections._CHECK_INSERT, dict(iid=iid, cat="Selftest", descr="Exit blocked", res="FAIL", notes=None))
        fid = db.insert_returning(conn, m_findings._INSERT, dict(iid=iid, cat="Selftest", descr="High finding", sev="HIGH", req="Y"))
        aid = db.insert_returning(conn, m_actions._INSERT, dict(fid=fid, descr="Fix it", assignee="Selftest", adate=date.today(), due=date.today() + timedelta(days=7)))
        notes.append("created inspection/checklist/finding/action")
        try:
            db.insert_returning(conn, m_actions._INSERT, dict(fid=fid, descr="bad", assignee="x", adate=date.today(), due=date.today() - timedelta(days=1)))
            return "FAIL", "Oracle accepted a due date earlier than the assigned date (CHK_ACTION_DATES missing?)"
        except db.WriteError as exc:
            notes.append(f"constraint message OK ('{exc.message}')")
        db.execute(conn, m_inspections._STATUS_UPDATE, dict(new_status="COMPLETED", result="NON_COMPLIANT", idate=date.today(), notes=None, iid=iid, old_status="IN_PROGRESS"))
        db.insert_returning(conn, m_followups._INSERT, dict(iid=iid, aid=aid, nid=nid, fdate=date.today(), result="UNRESOLVED", notes="selftest"))
        try:
            db.call_risk(conn, iid)
            return "FAIL", "CALCULATE_INSPECTION_RISK ran for a Fire Safety Inspector (REQUIRE_APP_ROLE not enforcing?)"
        except db.WriteError as exc:
            notes.append(f"inspector correctly refused by Oracle ('{exc.message}')")
        as_user("analyst_demo")
        score, level = db.call_risk(conn, iid)
        if (score, level) != (75.0, "HIGH"):
            return "FAIL", f"Expected 75/HIGH from 1 High finding + 1 failed item + action required + not completed, got {score}/{level}"
        notes.append("analyst risk calculation gave 75 / HIGH")
        audit_rows = one("SELECT a.user_id, a.action_type FROM audit_history a WHERE a.table_name = 'INSPECTIONS' AND a.record_id = :iid", iid=iid)
        if not audit_rows or any(r["user_id"] != uid for r in audit_rows):
            return "FAIL", f"Audit triggers did not attribute inspection changes to inspector_demo: {audit_rows}"
        notes.append(f"{len(audit_rows)} trigger audit rows attributed to inspector_demo")
        conn.rollback()
        try:
            with conn.cursor() as cur:
                cur.callproc("DBMS_SESSION.CLEAR_IDENTIFIER")
        except Exception:
            pass
        after = one("SELECT (SELECT COUNT(*) FROM inspections) AS i, (SELECT COUNT(*) FROM inspection_findings) AS f, "
                    "(SELECT COUNT(*) FROM corrective_actions) AS a, (SELECT COUNT(*) FROM audit_history) AS h, "
                    "(SELECT COUNT(*) FROM risk_assessments) AS r FROM dual")[0]
        if after != before:
            return "FAIL", f"Row counts changed after rollback! before={before} after={after}"
    return "PASS", "; ".join(notes) + "; everything rolled back, row counts unchanged"


checks = [
    ("1. .env configuration", t_config), ("2. Oracle connection", t_connect), ("3. Census row counts", t_counts),
    ("4. Columns used by the app exist", t_columns), ("5. Existing procedures valid", t_objects),
    ("6. Audit triggers enabled", t_triggers), ("7. Users, roles, passwords", t_users),
    ("8. Client identifier set and cleared", t_identifier), ("9. Establishment table linkage", t_link),
    ("10. Live dashboard queries", t_dashboard), ("11. All application SQL compiles", t_sql_compile)]
if "--write-test" in sys.argv:
    checks.append(("12. Write workflow (rolled back)", t_write_workflow))
for title, fn in checks:
    check(title, fn)
    if title.startswith("1.") and results[-1][0] == "FAIL":
        break
if "--write-test" not in sys.argv:
    print("\n(Optional) python selftest.py --write-test   runs a full create/update/risk/audit workflow that is always rolled back.")

counts = {s: sum(1 for r in results if r[0] == s) for s in ("PASS", "WARN", "FAIL")}
print(f"\nSUMMARY: {counts['PASS']} passed, {counts['WARN']} warnings, {counts['FAIL']} failed")
sys.exit(1 if counts["FAIL"] else 0)
