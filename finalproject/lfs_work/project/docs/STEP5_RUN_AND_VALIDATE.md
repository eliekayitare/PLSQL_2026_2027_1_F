# Step 5: Triggers (automatic actions) and history (run and validate)

## What this step delivers

| Guide requirement | Trigger |
|---|---|
| Filling calculated values | 1 `trg_respondent_derive`: youth flag, age group, outlier flag (from Step 3) |
| Blocking unsafe changes | 2 `trg_report_protect`: approved reports are final; only valid status steps. 3 `trg_rejected_protect`: rejected rows can't be edited or deleted (BR6) |
| Automatic protection | 4 `trg_user_lockout`: 5 failed logins → account deactivated + alert + history |
| Creating alerts when a value crosses a limit | 5 `trg_batch_alert`: load reject % above `MAX_REJECT_PCT` → warning (Step 7 adds the forecast alert) |
| History: who did what and when | 6 `trg_audit_user`, `trg_audit_param`, `trg_audit_report`, `trg_audit_permission` → `AUDIT_LOG` |

Plus `ALERT_PKG` (view and acknowledge alerts, role-checked).

## Run (XE_LFS_OWNER, F5, Dbms Output on)

| # | File | Why |
|---|---|---|
| 1 | `sql/11_security_pkg.sql` (again) | `login` is now shorter: the lockout moved into trigger 4 |
| 2 | `sql/14_triggers.sql` | Creates the triggers and `ALERT_PKG` |
| 3 | `sql/15_test_triggers.sql` | Shows every trigger working or blocking (~1 min) |

## Expected

**#1:** `No errors.`

**#2:** `No errors.`, `Grant succeeded.`, then the trigger list, all `ENABLED`:
```
TRG_USER_LOCKOUT, TRG_AUDIT_USER                 APP_USER
TRG_BATCH_ALERT                                  LOAD_BATCH
TRG_REJECTED_PROTECT                             REJECTED_RECORD
TRG_AUDIT_REPORT, TRG_REPORT_PROTECT             REPORT
TRG_RESPONDENT_DERIVE                            RESPONDENT
TRG_AUDIT_PERMISSION                             ROLE_PERMISSION
TRG_AUDIT_PARAM                                  SYSTEM_PARAMETER
```

**#3, Dbms Output:** every line starts with **OK**:
```
---- Trigger 1: calculated values ----
OK    insert age 22, income 4M  -> is_youth=Y, age_group=21-25, outlier=Y
OK    update age to 45          -> is_youth=N, age_group=41-50
---- Trigger 2: approved reports are final ----
OK    change the title of approved report N   -> ORA-20030: An approved report is final and cannot be changed.
OK    delete approved report N                -> ORA-20030: An approved report cannot be deleted.
OK    jump a DRAFT straight to APPROVED       -> ORA-20030: Report status cannot go from DRAFT to APPROVED.
OK    delete a DRAFT report                   -> allowed
---- Trigger 3: rejected rows are evidence ----
OK    delete a rejected record by hand        -> ORA-20031: Rejected records are kept as evidence ...
OK    edit a rejected record by hand          -> ORA-20031: ...
---- Trigger 4: lock account after 5 failed logins ----
OK    tester wrong password, attempt 1 … 5    -> ORA-20004: Wrong username or password.
OK    tester RIGHT password after lockout     -> ORA-20002: Account "tester" is inactive. ...
OK    admin re-activated tester, login works again -> role OFFICER
---- Trigger 5: alert when a load rejects too much ----
OK    reload 2020 with limit 0.1% -> 1 warning alert (batch N)
```
Script Output:
- Alerts: `HIGH_REJECT_RATE … Load of 2020 rejected 164 rows (0.23%), above the limit of 0.1%.` and `ACCOUNT_LOCKED … "tester" was locked after 5 failed logins.`
- History: lines for `SYSTEM_PARAMETER` (MAX_REJECT_PCT 5 → 0.1 → 5), `APP_USER` (tester active Y→N, N→Y), `REPORT` (insert/delete of the draft), each with user and time.

**Note:** trigger 5 reloads 2020 (about 30 seconds). It still loads 41,942 rows, exactly as before.

## How to explain it in the demo

- **Calculated values:** "I insert a person with is_youth = N on purpose. The trigger corrects it to Y, because the age is inside the youth rule."
- **Blocking:** "An approved report is evidence for decisions; even the owner of the schema cannot change it with a plain UPDATE."
- **Why `clean_pkg.g_reloading`?** The reject table is locked against everyone, except the cleaning package at the moment it reloads a whole year.
- **Alert:** "I lower the limit to 0.1% and reload 2020. Its 164 duplicates are 0.23%, so the trigger raises a warning by itself."
- **History:** every change to users, reports, permissions and rules writes who (the website user, or the database user in SQL Developer), what (old → new) and when.
