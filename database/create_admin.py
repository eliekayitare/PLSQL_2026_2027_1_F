"""First-run setup: create the FIRST administrator account.

Works only while no ADMIN exists (TIS_AUTH_PKG.bootstrap_first_admin);
afterwards accounts are created by an administrator inside the app.
The password is typed hidden, twice, hashed here (PBKDF2) and only the
hash is sent to Oracle. Nothing is written to disk.

Run from the project root (venv active):
    python -m database.create_admin
"""

from __future__ import annotations

import getpass
import re
import sys

import oracledb

from database.auth import oracle_error_code
from database.connection import get_connection
from database.passwords import hash_password, password_problems

USERNAME_RULE = re.compile(r"^[a-z][a-z0-9_.]{2,29}$")


def ask_username() -> str:
    while True:
        username = input("Admin username (3-30 chars: a-z, 0-9, _ or ., starting with a letter): ").strip().lower()
        if USERNAME_RULE.match(username):
            return username
        print("  Not a valid username, try again.")


def ask_password(username: str) -> str:
    while True:
        password = getpass.getpass("Password (hidden, at least 12 characters): ")
        problems = password_problems(password, username)
        if problems:
            print("  Too weak: " + "; ".join(problems) + ".")
            continue
        if getpass.getpass("Repeat the password: ") != password:
            print("  The two passwords differ, try again.")
            continue
        return password


def main() -> int:
    print("=== Create the first administrator of the Tactical Intelligence System ===")
    username = ask_username()
    full_name = input("Full name: ").strip()
    if not full_name:
        print("A full name is required.")
        return 1
    password_hash = hash_password(ask_password(username))

    with get_connection("app") as conn, conn.cursor() as cur:
        try:
            user_id = cur.callfunc("tactical_admin.tis_auth_pkg.bootstrap_first_admin", int,
                                   [username, full_name, password_hash])
            conn.commit()
        except oracledb.DatabaseError as exc:
            print(f"Refused by Oracle: {str(exc.args[0]).splitlines()[0]}")
            return 1 if oracle_error_code(exc) else 2
    print(f"[OK] Administrator '{username}' created (user_id {user_id}).")
    print("     Check it with: python -m database.login_check")
    return 0


if __name__ == "__main__":
    sys.exit(main())
