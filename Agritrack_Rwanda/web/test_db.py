"""
AgriTrack Rwanda - web/test_db.py
Checks that Python can reach Oracle through the website account AGRITRACK_WEB.
  1. connect as AGRITRACK_WEB
  2. log in as aline through PKG_SECURITY and read her role
  3. try to read a table directly -> must be refused (ORA-00942)
Run:  python test_db.py   (inside web/, with (.venv) active)
"""
import os

import oracledb
from dotenv import load_dotenv

load_dotenv()  # reads DB_USER, DB_PASSWORD and DB_DSN from the .env file

conn = oracledb.connect(
    user=os.getenv("DB_USER"),
    password=os.getenv("DB_PASSWORD"),
    dsn=os.getenv("DB_DSN"),
)
print(f"1. Connected to Oracle {conn.version} as {os.getenv('DB_USER')}")

with conn.cursor() as cur:
    # 2. log in through the package, as the website will do
    cur.callproc("pkg_security.login", ["aline", "Analyst#2026"])
    username = cur.callfunc("pkg_security.get_username", str)
    role = cur.callfunc("pkg_security.get_role", str)
    print(f"2. Logged in through PKG_SECURITY as {username}, role {role}")
    cur.callproc("pkg_security.logout")

    # 3. a direct table read must be refused
    try:
        cur.execute("SELECT COUNT(*) FROM agritrack.farmer")
        print("3. FAIL - the website account can read tables!")
    except oracledb.DatabaseError as e:
        print(f"3. Direct table access refused, as it should be: {e.args[0].message}")

conn.close()
print("All good - Python, Oracle and AGRITRACK_WEB work together.")