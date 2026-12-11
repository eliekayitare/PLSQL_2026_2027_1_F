"""K. User management (administrators only). Password hashes are NEVER selected or displayed.
APP_USERS / APP_USER_CREDENTIALS / INSPECTORS have no audit trigger, so every change is logged by the application."""
import re

from flask import abort, flash, g, redirect, render_template, request, url_for

import db
from auth import passwords
from auth.roles import ADMIN, role_key
from core import audit
from core.forms import Form
from modules.bp import modules_bp
from modules.common import F, access, args_clean, fmt_ts, touch

_LIST = """
SELECT u.user_id, u.username, u.full_name, u.email, r.role_name, u.is_active, u.created_at,
       CASE WHEN c.user_id IS NULL THEN 'No' ELSE 'Yes' END AS has_password, c.updated_at AS password_changed,
       n.inspector_id, n.employee_number
FROM app_users u
JOIN app_roles r ON r.role_id = u.role_id
LEFT JOIN app_user_credentials c ON c.user_id = u.user_id
LEFT JOIN inspectors n ON n.user_id = u.user_id"""
_ONE = _LIST + " WHERE u.user_id = :usr_id"
_ROLES = "SELECT role_id, role_name FROM app_roles ORDER BY role_name"
_ADMIN_COUNT = """
SELECT COUNT(*) AS total_n FROM app_users u JOIN app_roles r ON r.role_id = u.role_id
WHERE u.is_active = 'Y' AND UPPER(TRIM(r.role_name)) = 'ADMINISTRATOR' AND u.user_id <> :usr_id"""
_INSERT_USER = """
INSERT INTO app_users (role_id, username, full_name, email, is_active, created_at)
VALUES (:rid, :uname, :fname, :email, 'Y', SYSTIMESTAMP)
RETURNING user_id INTO :new_id"""
_INSERT_CRED = "INSERT INTO app_user_credentials (user_id, password_hash, created_at) VALUES (:usr_id, :h, SYSTIMESTAMP)"
_UPDATE_CRED = "UPDATE app_user_credentials SET password_hash = :h, updated_at = SYSTIMESTAMP WHERE user_id = :usr_id"
_SET_ACTIVE = "UPDATE app_users SET is_active = :flag WHERE user_id = :usr_id"
_SET_ROLE = "UPDATE app_users SET role_id = :rid WHERE user_id = :usr_id"
_INSERT_INSPECTOR = """
INSERT INTO inspectors (user_id, employee_number, specialization, date_registered, inspector_status)
VALUES (:usr_id, :emp, :spec, TRUNC(SYSDATE), 'ACTIVE')
RETURNING inspector_id INTO :new_id"""

CATALOG = {"usr_list": _LIST + " ORDER BY u.username", "usr_one": _ONE, "usr_roles": _ROLES, "usr_admin_count": _ADMIN_COUNT,
           "usr_insert": _INSERT_USER, "usr_cred_insert": _INSERT_CRED, "usr_cred_update": _UPDATE_CRED,
           "usr_set_active": _SET_ACTIVE, "usr_set_role": _SET_ROLE, "usr_insert_inspector": _INSERT_INSPECTOR}


def _get_user(conn, uid):
    rows = db.fetch_all(_ONE, {"usr_id": uid}, conn=conn)
    if not rows:
        abort(404)
    return rows[0]


@modules_bp.route("/users")
@access(ADMIN)
def users():
    with db.app_connection(g.user["username"]) as conn:
        rows = db.fetch_all(_LIST + " ORDER BY u.username", conn=conn)
    for r in rows:
        r["_url"] = url_for("modules.user_detail", uid=r["user_id"])
        r["role"] = (r["role_name"] or "").strip().title()
        r["created_at"] = fmt_ts(r["created_at"])
        r["inspector"] = r["employee_number"] or ("-" if role_key(r["role_name"]) != "inspector" else "not registered")
    cols = [dict(key="username", label="Username", kind="link"), dict(key="full_name", label="Name"), dict(key="role", label="Role"),
            dict(key="is_active", label="Active", kind="badge"), dict(key="has_password", label="Password set"),
            dict(key="inspector", label="Inspector no."), dict(key="email", label="Email"), dict(key="created_at", label="Created")]
    return render_template("list.html", title="User management", active="users", subtitle="Application users, roles and account status.",
                           tags=[("APP_USERS", "tag-live")], cols=cols, rows=rows, pager_obj=None,
                           notes=["Password hashes are never shown. Use a user's page to activate/deactivate, change role, reset the password or register an inspector."],
                           buttons=[dict(label="New user", url=url_for("modules.user_new"), style="btn-primary")])


@modules_bp.route("/users/<int:uid>")
@access(ADMIN)
def user_detail(uid):
    with db.app_connection(g.user["username"]) as conn:
        d = _get_user(conn, uid)
    is_insp = role_key(d["role_name"]) == "inspector"
    kv = [("Username", d["username"], "text"), ("Full name", d["full_name"], "text"), ("Email", d["email"], "text"),
          ("Role", (d["role_name"] or "").strip().title(), "text"), ("Active", d["is_active"], "badge"),
          ("Password set", d["has_password"], "text"), ("Password last changed", fmt_ts(d["password_changed"]), "text"),
          ("Inspector registration", (f"Employee no. {d['employee_number']}" if d["employee_number"] else ("Not registered" if is_insp else "Not an inspector")), "text"),
          ("Created", fmt_ts(d["created_at"]), "text")]
    buttons = [dict(label="Reset password", url=url_for("modules.user_password", uid=uid)),
               dict(label="Change role", url=url_for("modules.user_role", uid=uid))]
    if uid != g.user["user_id"]:
        on = d["is_active"] == "Y"
        buttons.append(dict(label="Deactivate" if on else "Activate", url=url_for("modules.user_active", uid=uid), post=True,
                            fields={"active": "N" if on else "Y"}, style="btn-outline-danger" if on else "btn-outline-success",
                            confirm=("Deactivate this account? They will be signed out." if on else None)))
    if is_insp and not d["inspector_id"]:
        buttons.append(dict(label="Register as inspector", url=url_for("modules.user_inspector", uid=uid), style="btn-primary"))
    buttons.append(dict(label="Audit trail", url=url_for("modules.audit", table="APP_USERS", record=uid)))
    return render_template("detail.html", title=f"User: {d['username']}", active="users", kv=kv, buttons=buttons,
                           subtitle="Account details (credentials are never displayed).", back_url=url_for("modules.users"))


@modules_bp.route("/users/new", methods=["GET", "POST"])
@access(ADMIN)
def user_new():
    form = None
    with db.app_connection(g.user["username"]) as conn:
        roles = [(r["role_id"], (r["role_name"] or "").strip().title()) for r in db.fetch_all(_ROLES, conn=conn)]
        if request.method == "POST":
            form = Form(request.form)
            uname = form.text("username", "Username", max_len=50, min_len=3)
            fname = form.text("full_name", "Full name", max_len=100)
            email = form.text("email", "Email", required=False, max_len=100)
            rid = form.integer("role_id", "Role")
            pw, pw2 = request.form.get("password", ""), request.form.get("password2", "")
            if uname and not re.fullmatch(r"[A-Za-z0-9_.-]{3,50}", uname):
                form.errors["username"] = "Use letters, digits, dot, dash or underscore only."
            if email and not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email):
                form.errors["email"] = "Enter a valid email address."
            if rid and rid not in [r[0] for r in roles]:
                form.errors["role_id"] = "Choose a valid role."
            msg = passwords.policy_error(pw, uname or "")
            if msg:
                form.errors["password"] = msg
            elif pw != pw2:
                form.errors["password2"] = "The two passwords do not match."
            if form.ok:
                try:
                    uid = db.insert_returning(conn, _INSERT_USER, dict(rid=rid, uname=uname, fname=fname, email=email))
                    db.execute(conn, _INSERT_CRED, {"usr_id": uid, "h": passwords.hash_password(pw)})
                    audit.log(conn, g.user, "INSERT", "APP_USERS", uid, new_value=f"USERNAME={uname}; ROLE_ID={rid}; ACTIVE=Y", description=f"User {uname} created")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash(f"User {uname} created.", "success")
                    return redirect(url_for("modules.user_detail", uid=uid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("username", "Username", "text", form), F("full_name", "Full name", "text", form), F("email", "Email (optional)", "text", form, required=False),
              F("role_id", "Role", "select", form, options=roles), F("password", "Initial password", "password", form, help="At least 10 characters, with letters and digits."),
              F("password2", "Repeat password", "password", form)]
    return render_template("form.html", title="New user", active="users", fields=fields, subtitle="The password is stored only as a salted hash.",
                           submit_label="Create user", cancel_url=url_for("modules.users"))


@modules_bp.route("/users/<int:uid>/password", methods=["GET", "POST"])
@access(ADMIN)
def user_password(uid):
    form = None
    with db.app_connection(g.user["username"]) as conn:
        d = _get_user(conn, uid)
        if request.method == "POST":
            form = Form(request.form)
            pw, pw2 = request.form.get("password", ""), request.form.get("password2", "")
            msg = passwords.policy_error(pw, d["username"])
            if msg:
                form.errors["password"] = msg
            elif pw != pw2:
                form.errors["password2"] = "The two passwords do not match."
            if form.ok:
                try:
                    h = passwords.hash_password(pw)
                    if not db.execute(conn, _UPDATE_CRED, {"h": h, "usr_id": uid}):
                        db.execute(conn, _INSERT_CRED, {"usr_id": uid, "h": h})
                    audit.log(conn, g.user, "UPDATE", "APP_USER_CREDENTIALS", uid, new_value="PASSWORD_HASH replaced (value not logged)",
                              description=f"Password reset for {d['username']}")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    flash(f"Password updated for {d['username']}.", "success")
                    return redirect(url_for("modules.user_detail", uid=uid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("password", "New password", "password", form), F("password2", "Repeat password", "password", form)]
    return render_template("form.html", title=f"Reset password - {d['username']}", active="users", fields=fields, submit_label="Set password",
                           subtitle="At least 10 characters, with letters and digits. Only a salted hash is stored.", cancel_url=url_for("modules.user_detail", uid=uid))


def _other_admin_exists(conn, uid):
    return int(db.fetch_all(_ADMIN_COUNT, {"usr_id": uid}, conn=conn)[0]["total_n"]) > 0


@modules_bp.route("/users/<int:uid>/active", methods=["POST"])
@access(ADMIN)
def user_active(uid):
    flag = request.form.get("active")
    try:
        with db.app_connection(g.user["username"]) as conn:
            d = _get_user(conn, uid)
            if flag not in ("Y", "N"):
                raise db.WriteError("Invalid request.")
            if uid == g.user["user_id"]:
                raise db.WriteError("You cannot change your own account status.")
            if flag == "N" and role_key(d["role_name"]) == "admin" and not _other_admin_exists(conn, uid):
                raise db.WriteError("This is the last active administrator and cannot be deactivated.")
            db.execute(conn, _SET_ACTIVE, {"flag": flag, "usr_id": uid})
            audit.log(conn, g.user, "UPDATE", "APP_USERS", uid, old_value=f"IS_ACTIVE={d['is_active']}", new_value=f"IS_ACTIVE={flag}",
                      description=f"User {d['username']} {'activated' if flag == 'Y' else 'deactivated'}")
            conn.commit()
    except db.WriteError as exc:
        flash(exc.message, "danger")
    else:
        touch()
        flash("Account " + ("activated." if flag == "Y" else "deactivated."), "success")
    return redirect(url_for("modules.user_detail", uid=uid))


@modules_bp.route("/users/<int:uid>/role", methods=["GET", "POST"])
@access(ADMIN)
def user_role(uid):
    form = None
    with db.app_connection(g.user["username"]) as conn:
        d = _get_user(conn, uid)
        roles = [(r["role_id"], (r["role_name"] or "").strip().title()) for r in db.fetch_all(_ROLES, conn=conn)]
        if request.method == "POST":
            form = Form(request.form)
            rid = form.integer("role_id", "Role")
            if rid and rid not in [r[0] for r in roles]:
                form.errors["role_id"] = "Choose a valid role."
            if uid == g.user["user_id"]:
                form.errors["role_id"] = "You cannot change your own role."
            new_name = dict(roles).get(rid, "")
            if form.ok and role_key(d["role_name"]) == "admin" and role_key(new_name) != "admin" and not _other_admin_exists(conn, uid):
                form.errors["role_id"] = "This is the last active administrator."
            if form.ok:
                try:
                    db.execute(conn, _SET_ROLE, {"rid": rid, "usr_id": uid})
                    audit.log(conn, g.user, "UPDATE", "APP_USERS", uid, old_value=f"ROLE={(d['role_name'] or '').strip()}", new_value=f"ROLE={new_name}",
                              description=f"Role of {d['username']} changed")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash("Role updated. The user's next request uses the new role.", "success")
                    return redirect(url_for("modules.user_detail", uid=uid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    cur = next((r[0] for r in roles if r[1].upper() == (d["role_name"] or "").strip().upper()), None)
    fields = [F("role_id", "Role", "select", form, options=roles, value=cur)]
    return render_template("form.html", title=f"Change role - {d['username']}", active="users", fields=fields, submit_label="Save role",
                           subtitle="Role changes take effect on the user's next request.", cancel_url=url_for("modules.user_detail", uid=uid))


@modules_bp.route("/users/<int:uid>/inspector", methods=["GET", "POST"])
@access(ADMIN)
def user_inspector(uid):
    form = None
    with db.app_connection(g.user["username"]) as conn:
        d = _get_user(conn, uid)
        if role_key(d["role_name"]) != "inspector" or d["inspector_id"]:
            flash("Only users with the Fire Safety Inspector role and no inspector record can be registered.", "warning")
            return redirect(url_for("modules.user_detail", uid=uid))
        if request.method == "POST":
            form = Form(request.form)
            emp = form.text("employee_number", "Employee number", max_len=30)
            spec = form.text("specialization", "Specialization", required=False, max_len=100)
            if form.ok:
                try:
                    nid = db.insert_returning(conn, _INSERT_INSPECTOR, dict(usr_id=uid, emp=emp, spec=spec))
                    audit.log(conn, g.user, "INSERT", "INSPECTORS", nid, new_value=f"USER_ID={uid}; EMPLOYEE_NUMBER={emp}; STATUS=ACTIVE",
                              description=f"{d['username']} registered as inspector")
                    conn.commit()
                except db.WriteError as exc:
                    flash(exc.message, "danger")
                else:
                    touch()
                    flash("Inspector registered.", "success")
                    return redirect(url_for("modules.user_detail", uid=uid))
            else:
                flash("Please correct the highlighted fields.", "danger")
    fields = [F("employee_number", "Employee number", "text", form), F("specialization", "Specialization (optional)", "text", form, required=False)]
    return render_template("form.html", title=f"Register inspector - {d['username']}", active="users", fields=fields, submit_label="Register",
                           subtitle="Inspectors can create inspections only after registration.", cancel_url=url_for("modules.user_detail", uid=uid))
