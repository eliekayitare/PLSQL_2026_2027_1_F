# Step 4: Security and business rules (run and validate)

## What this step delivers

| Guide / proposal requirement | Where |
|---|---|
| "Check the user's role before every action" (website or SQL Developer) | `sec_pkg.authorize` at the start of every procedure |
| "Inactive users must not be able to act" (BR1) | `authorize` → ORA-20002; `login` → ORA-20002 |
| Clear error messages, custom exceptions | `e_unknown_user` -20001, `e_inactive_user` -20002, `e_not_authorised` -20003, `e_wrong_password` -20004, rules -20010 … -20022 |
| Website code holds no rules | `LFS_APP` gets only `EXECUTE` on the 3 packages |
| Live business-rule change | `admin_pkg.set_parameter` (youth ages, outlier limit …) with automatic recalculation |
| History of refused attempts | `sec_pkg.log_event` (autonomous transaction) → `AUDIT_LOG` |

## Run (XE_LFS_OWNER, F5, Dbms Output on)

| # | File | What it does |
|---|---|---|
| 1 | `sql/11_security_pkg.sql` | `SEC_PKG`: authorize, login, can, history |
| 2 | `sql/12_business_pkgs.sql` | `ADMIN_PKG` (users, rules, data load), `REPORT_PKG` (report workflow), grants to `LFS_APP` |
| 3 | `sql/13_test_security.sql` | Every rule allowed or blocked, plus a live rule change |

## Expected

**#1:** `Package Body SEC_PKG compiled`, `No errors.`

**#2:** `No errors.` (twice), `Grant succeeded.` (×3), then 6 objects `VALID` (ADMIN_PKG, REPORT_PKG, SEC_PKG; package and body each).

**#3, Dbms Output:** every line starts with **OK**:
```
---- 1. who may do what (proposal BR1) ----
OK    analyst1 views indicators (allowed)              -> allowed
OK    officer1 tries to write a report (blocked)       -> ORA-20003: Role OFFICER is not allowed to do REPORT_CREATE.
OK    analyst2 is INACTIVE (blocked)                   -> ORA-20002: Account "analyst2" is inactive. ...
OK    unknown user "ghost" (blocked)                   -> ORA-20001: User "ghost" does not exist.
OK    analyst1 tries to change a rule (blocked)        -> ORA-20003: Role ANALYST is not allowed to do PARAM_UPDATE.
---- 2. login ----
OK    officer1 with a wrong password (blocked)         -> ORA-20004: Wrong username or password.
OK    officer1 with the right password (allowed)       -> allowed
OK    analyst2 inactive, right password (blocked)      -> ORA-20002: ...
---- 3. report approval workflow ----
OK    analyst1 created report N
OK    admin approves a DRAFT report (blocked)          -> ORA-20021: Only a SUBMITTED report can be reviewed (it is DRAFT).
OK    analyst1 submits the report (allowed)            -> allowed
OK    analyst1 approves own report (blocked: role)     -> ORA-20003: Role ANALYST is not allowed to do REPORT_REVIEW.
OK    admin approves the report (allowed)              -> allowed
OK    admin approves it a second time (blocked)        -> ORA-20021: ... (it is APPROVED).
---- 4. user and rule management ----
OK    admin deactivates the LAST admin (blocked)       -> ORA-20010: Cannot deactivate the last active administrator.
OK    admin creates user "admin" again (blocked)       -> ORA-20012: Username or e-mail is already used.
OK    youth max age 50, outside 24-35 (blocked)        -> ORA-20011: YOUTH_MAX_AGE must be between 24 and 35.
---- 5. live business-rule change ----
Youth = 16-30         youth in 2024: 27213   youth unemployment 2024: 18.5%
Admin set YOUTH_MAX_AGE = 35: 51593 respondents became youth
Youth = 16-35         youth in 2024: 33847   youth unemployment 2024: 17.34%
Admin set YOUTH_MAX_AGE = 30: 51593 respondents changed back
Youth = 16-30 again   youth in 2024: 27213   youth unemployment 2024: 18.5%
```
Section 6 (history): the latest lines of `AUDIT_LOG`, including `PARAM_CHANGE`, `LOGIN`, `LOGIN_FAILED` and `ACCESS_DENIED` with the user and time.

**Optional proof that the website account can't touch tables.** Make a connection `XE_LFS_APP` (user `lfs_app`, password `App#2026`, XEPDB1) and run:
```sql
SELECT COUNT(*) FROM lfs_owner.respondent;              -- ORA-00942: table or view does not exist
EXEC lfs_owner.sec_pkg.authorize('officer1', 'REPORT_CREATE')   -- ORA-20003 (the package works)
```

## How to explain it in the demo

- **One gate for everything:** every action begins with `sec_pkg.authorize(user, action)`, which checks that the user exists, is active, and has a role that holds the action in `ROLE_PERMISSION`. The same check runs whether the call comes from the website or from SQL Developer.
- **Why log refused attempts with an autonomous transaction?** The refused action is cancelled (rolled back), but the history line must stay. `PRAGMA AUTONOMOUS_TRANSACTION` saves the log line separately.
- **Live rule change:** the instructor says "make youth 16–35". Run `admin_pkg.set_parameter('admin','YOUTH_MAX_AGE',35)`. The parameter is saved, the trigger recalculates 51,593 respondents, every indicator uses the new definition, and the change is in the history. To undo, set 30.
- **Password safety:** passwords are stored as SHA-256 hashes of `username:password`. After 5 wrong passwords the account is deactivated automatically.
