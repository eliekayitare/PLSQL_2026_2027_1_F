"""Set (or reset) application passwords in APP_USER_CREDENTIALS.

What this script does - and nothing else:
  * looks up each username in APP_USERS (it never creates or changes users or roles);
  * asks you to type a password (hidden) twice;
  * stores ONLY a salted PBKDF2-SHA256 hash in APP_USER_CREDENTIALS
    (insert a row, or update PASSWORD_HASH/UPDATED_AT if the user already has one).
It touches no other table, procedure or trigger.

Usage:   python set_password.py --demo-users      (admin_demo, inspector_demo, supervisor_demo, analyst_demo)
         python set_password.py someusername
"""
import getpass
import sys

import db
from auth import passwords
from auth.roles import role_key

DEMO_USERS = ["admin_demo", "inspector_demo", "supervisor_demo", "analyst_demo"]

LOOKUP = """SELECT u.user_id, u.username, u.is_active, r.role_name
FROM app_users u JOIN app_roles r ON r.role_id = u.role_id
WHERE UPPER(u.username) = UPPER(:u)"""

MERGE = """MERGE INTO app_user_credentials c
USING (SELECT :usr_id AS user_id, :h AS password_hash FROM dual) s
ON (c.user_id = s.user_id)
WHEN MATCHED THEN UPDATE SET c.password_hash = s.password_hash, c.updated_at = SYSTIMESTAMP
WHEN NOT MATCHED THEN INSERT (user_id, password_hash, created_at)
VALUES (s.user_id, s.password_hash, SYSTIMESTAMP)"""


def set_one(conn, username):
    rows = db.fetch_all(LOOKUP, {"u": username}, conn=conn)
    if not rows:
        print(f"  [skip] user '{username}' does not exist in APP_USERS.")
        return False
    u = rows[0]
    print(f"\nUser {u['username']}  role={u['role_name']}  active={u['is_active']}"
          + ("" if role_key(u["role_name"]) else "   (WARNING: role not recognised by the app)"))
    pw1 = getpass.getpass("  New password (typing is hidden; press Enter to skip): ")
    if not pw1:
        print("  [skip]")
        return False
    err = passwords.policy_error(pw1, u["username"])
    if err:
        print("  [rejected]", err)
        return False
    if getpass.getpass("  Repeat password: ") != pw1:
        print("  [rejected] passwords did not match.")
        return False
    h = passwords.hash_password(pw1)
    assert len(h) <= 255
    with conn.cursor() as cur:
        cur.execute(MERGE, {"usr_id": u["user_id"], "h": h})
    conn.commit()
    print("  [saved] password hash stored.")
    return True


def main(argv):
    names = DEMO_USERS if "--demo-users" in argv else [a for a in argv if not a.startswith("-")]
    if not names:
        print(__doc__)
        return 2
    try:
        with db.plain_connection() as conn:
            saved = sum(set_one(conn, n) for n in names)
    except db.DatabaseUnavailable as exc:
        print("Cannot continue:", exc)
        return 1
    print(f"\nDone. {saved} password(s) saved.")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
