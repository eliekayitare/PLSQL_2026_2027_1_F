"""Break the rules with the WEBSITE account (LFS_APP):  python app/check_app_account.py
Expected: every line starts with OK. LFS_APP can only call the packages; the packages
check the application user's role; nothing else is possible.
"""
import os
import oracledb

conn = oracledb.connect(user="lfs_app", password=os.getenv("LFS_APP_PASSWORD", "App#2026"),
                        dsn=os.getenv("LFS_DSN", "localhost:1521/XEPDB1"))
cur = conn.cursor()

def check(label, should_work, action):
    try:
        action()
        result = "allowed"
    except oracledb.DatabaseError as e:
        result = str(e).split("\n")[0][:75]
    good = (result == "allowed") == should_work
    print(f"{'OK   ' if good else 'WRONG'} {label:52} -> {result}")

ref = lambda user, view: cur.callfunc("lfs_owner.analysis_pkg.get_view", oracledb.DB_TYPE_CURSOR, [user, view])

check("analyst1 reads the Q1 view through the package", True,  lambda: ref("analyst1", "V_Q1_TREND"))
check("officer1 reads the Q1 view (role not allowed)",  False, lambda: ref("officer1", "V_Q1_TREND"))
check("analyst1 asks for a view not on the list",       False, lambda: ref("analyst1", "APP_USER"))
check("read the RESPONDENT table directly",             False, lambda: cur.execute("SELECT COUNT(*) FROM lfs_owner.respondent"))
check("read the password hashes directly",              False, lambda: cur.execute("SELECT password_hash FROM lfs_owner.app_user"))
check("change a business rule directly",                False, lambda: cur.execute("UPDATE lfs_owner.system_parameter SET num_value = 99"))
check("officer1 changes a business rule (package)",     False, lambda: cur.callfunc("lfs_owner.admin_pkg.set_parameter",
                                                                   oracledb.DB_TYPE_NUMBER, ["officer1", "YOUTH_MAX_AGE", 35]))
check("officer1 loads survey data (package)",           False, lambda: cur.callfunc("lfs_owner.admin_pkg.load_year",
                                                                   oracledb.DB_TYPE_NUMBER, ["officer1", 2025]))
conn.rollback()
conn.close()
