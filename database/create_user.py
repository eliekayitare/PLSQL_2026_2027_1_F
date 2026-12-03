"""Create an application account (COACH, SCOUT or ADMIN) from the terminal.

An administrator signs in first: Oracle (TIS_AUTH_PKG.create_user) checks
that the signed-in user may MANAGE_USERS, that the username is free and
valid, and that a COACH is linked to a real club. Passwords are typed
hidden, hashed here (PBKDF2) and only the hash is sent. Nothing is written
to disk. (The Admin page of the app will offer the same, later in Phase 11.)

Run from the project root (venv active):
    python -m database.create_user
"""

from __future__ import annotations

import getpass
import sys

from database.auth import LoginError, login, logout
from database.calls import BusinessError, call_function
from database.connection import get_connection
from database.create_admin import USERNAME_RULE, ask_password
from database.passwords import hash_password

ROLES = ("COACH", "SCOUT", "ADMIN")


def ask_role() -> str:
    while True:
        role = input("Role of the new account (COACH / SCOUT / ADMIN): ").strip().upper()
        if role in ROLES:
            return role
        print("  Type COACH, SCOUT or ADMIN.")


def ask_new_username() -> str:
    while True:
        username = input("New username (3-30 chars: a-z, 0-9, _ or ., starting with a letter): ").strip().lower()
        if USERNAME_RULE.match(username):
            return username
        print("  Not a valid username, try again.")


def ask_club(conn) -> tuple[int, str]:
    """Search the clubs that have a current squad and pick one."""
    while True:
        text = input("Club of the coach (part of its name, e.g. arsenal): ").strip()
        if not text:
            continue
        with conn.cursor() as cur:
            cur.execute("""
                SELECT DISTINCT team_id, team_name FROM tactical_admin.v_squad_status
                WHERE  UPPER(team_name) LIKE '%' || UPPER(:q) || '%' ORDER BY team_name""", q=text)
            clubs = cur.fetchall()
        if not clubs:
            print("  No club with a current squad matches that, try again.")
            continue
        if len(clubs) == 1:
            answer = input(f"  Found: {clubs[0][1]}. Use this club? [Y/n]: ").strip().lower()
            if answer in ("", "y", "yes"):
                return clubs[0]
            continue
        for i, (_, name) in enumerate(clubs, 1):
            print(f"  {i}. {name}")
        while True:
            pick = input(f"Number of the club (1-{len(clubs)}, Enter = search again): ").strip()
            if not pick:
                break
            if pick.isdigit() and 1 <= int(pick) <= len(clubs):
                return clubs[int(pick) - 1]
            print("  Not a number from the list, try again.")


def main() -> int:
    print("=== Create an application account ===")
    print("Sign in as an administrator first.")
    admin = input("Admin username: ").strip()
    admin_password = getpass.getpass("Admin password (hidden): ")

    with get_connection("app") as conn:
        try:
            me = login(conn, admin, admin_password)
        except LoginError as exc:
            print(f"Sign-in refused: {exc}")
            return 1
        try:
            print(f"Signed in as {me.full_name} ({me.role}).\n")
            role = ask_role()
            username = ask_new_username()
            full_name = input("Full name: ").strip()
            team_id, club = ask_club(conn) if role == "COACH" else (None, None)
            password_hash = hash_password(ask_password(username))
            try:
                user_id = call_function(conn, "tactical_admin.tis_auth_pkg.create_user", int,
                                        [username, full_name, role, team_id, password_hash])
            except BusinessError as exc:
                print(f"Refused by Oracle (ORA-{exc.code}): {exc.message}")
                return 1
        finally:
            logout(conn)

    print(f"[OK] {role} '{username}' created (user_id {user_id})" + (f" for {club}." if club else "."))
    print("     They can now sign in to the app with this username and password.")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (KeyboardInterrupt, EOFError):
        print("\nCancelled - no account was created.")      # the admin was signed out by main()'s finally
        sys.exit(1)
