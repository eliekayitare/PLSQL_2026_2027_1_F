"""Proves the assistant's database user is read-only: it can read the v_ai_* views and nothing else.
Run:  python check_ai_reader.py   (asks for the ai_reader password through NCD_AI_PASSWORD or a prompt)"""
import getpass, os
import oracledb
from db import DEFAULT_DSN

password = os.environ.get("NCD_AI_PASSWORD") or getpass.getpass("Password for ai_reader: ")
conn = oracledb.connect(user="ai_reader", password=password, dsn=os.environ.get("NCD_DB_DSN", DEFAULT_DSN))
cur = conn.cursor()
passed = failed = 0


def check(label, sql, should_work):
    global passed, failed
    try:
        cur.execute(sql)
        if cur.description:
            cur.fetchall()
        got = True
        msg = "allowed"
    except oracledb.DatabaseError as e:
        got = False
        msg = str(e.args[0].message).split("\n")[0]
    ok = got == should_work
    passed += ok
    failed += (not ok)
    print(f"{'PASS' if ok else 'FAIL'}  {label:<58} {msg}")


check("reads v_ai_disease_prevalence", "select * from ncd_care.v_ai_disease_prevalence", True)
check("reads v_ai_district_risk", "select * from ncd_care.v_ai_district_risk", True)
check("cannot read the patients table", "select * from ncd_care.patients", False)
check("cannot read the patient views", "select * from ncd_care.v_patient_summary", False)
check("cannot read app_users", "select * from ncd_care.app_users", False)
check("cannot insert into a table", "insert into ncd_care.patients (full_name) values ('x')", False)
check("cannot change a view", "update ncd_care.v_ai_district_risk set patients = 0", False)
check("cannot run a package", "begin ncd_care.ncd_security_pkg.logout; end;", False)
conn.rollback()
print(f"\n{passed} passed, {failed} failed")
