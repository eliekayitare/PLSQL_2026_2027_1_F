# Rwanda Fire Safety Management System — Stage 2 (all 13 modules)

Flask + Oracle 21c XE (`oracledb`). Works on the **existing** database (service `XEPDB1`, schema `LECTURER`).
No table is created, altered or dropped, and **the application never deletes any record**.

> **Honesty note.** The code was tested offline here (111 automated tests, fake database layer, SQL checked against your
> schema export). It has **not** been run against your Oracle database by me. Section 6 shows exactly how to verify it on
> your computer in two minutes (`python selftest.py` and `python selftest.py --write-test`).

## 1. What is implemented

| Module | What works (all data from Oracle) |
|---|---|
| Dashboard | Unchanged from Stage 1: live KPIs, census + inspection charts, 5-min cache with *Refresh now*, management attention panel, explainable risk, urgency-ranked actions. Cache is cleared after every write. |
| Establishments | Browse `ESTABLISHMENTS_CLEAN` (190,288 census records) with search by establishment/census number, province, district, activity and size (`SIZE2`) filters, pagination (25/page) and detail page with its inspections. Codes only (no code descriptions exist in the database). |
| Inspections | List/filter/paginate; create (inspector); detail; status workflow PLANNED → IN_PROGRESS → COMPLETED/CANCELLED (completion needs a result, notifies supervisors); supervisor approval; checklist items; **schedules** (supervisor/admin assign inspectors, inspector is notified, schedule converts to an inspection). |
| Inspection Findings | List/filter; record from an inspection; edit; severity/status/action-required per schema; a finding that requires action cannot be RESOLVED/CLOSED until all its actions are COMPLETED. |
| Corrective Actions | List/filter; create/update (inspector, own inspections); assigned/due/completion dates with the DB date rule; **overdue calculated from today's date**, red rows and "OVERDUE (n d)"; supervisors/admins can run the **overdue check** (marks OVERDUE + notifies inspectors, no duplicates). |
| Follow-up Inspections | List; record outcome (RESOLVED / UNRESOLVED / PARTIALLY_RESOLVED); optionally completes the action; linked to the right inspection automatically. |
| Risk Assessments | Latest assessment per inspection, full history, **score breakdown that is re-computed and checked against the stored score**, calculation through the existing procedure `CALCULATE_INSPECTION_RISK` (Data Analysts only; Oracle enforces it too). Labelled rule-based everywhere. |
| Analytics and Reports | 15 live charts: census (province, district, size, activity, manager age band, manager sex code) in one section, inspections/findings/actions/follow-ups/risk in a separate section; fixed-rule summary sentences; CSV export (formula-injection safe). |
| Prediction Centre | **No machine-learning model is trained or used** (the database has no history of real inspection outcomes). Provides: live data-readiness test for ML, rule-based early-warning watchlist, and a risk what-if simulator using the Oracle procedure's weights. |
| Ask the System | 19 fixed, read-only questions answered from Oracle in plain language, with the table, the data source and the exact query shown. User text never reaches SQL; unsupported questions get an honest "I can't answer that". |
| Notifications | Your own notifications, read/unread, mark one/all as read; unread badge in the menu. |
| User Management | Admin: list, create user (salted hash), activate/deactivate, change role, reset password, register inspector. Never shows hashes. Cannot lock out the last administrator. |
| Audit History | Filter by table/action/user/record/date/text, pagination, detail with previous/new values. Shows whether a row came from an Oracle trigger or the application. |

**Audit trail:** the existing triggers audit INSPECTIONS, INSPECTION_FINDINGS and CORRECTIVE_ACTIONS (the app sets the
Oracle client identifier on every request, so the right person is recorded). Tables without triggers (schedules, checklist,
follow-ups, risk assessments, approvals, users, inspector registration) are logged by the application as `[app]` rows in
`AUDIT_HISTORY` (it uses the existing `AUDIT_HISTORY_SEQ`). Notifications are not audited.

## 2. Permissions (server-side, approved matrix)

| Role | View | Write |
|---|---|---|
| Administrator | everything | users and roles, schedules, overdue check |
| Fire Safety Inspector | establishments, inspections, findings, actions, follow-ups, notifications | create/update **own** inspections, checklist, findings, actions, follow-ups |
| Inspection Supervisor | operational records, risk, analytics, audit | approve completed inspections, schedules/assign inspectors, overdue check |
| Data Analyst | establishments, risk, analytics, prediction, Ask the System | calculate risk (`CALCULATE_INSPECTION_RISK`) |

Every route checks the role on the server; buttons are only hidden as a convenience. All forms have CSRF tokens.

## 3. Innovative features (for the presentation)

All are deterministic and explainable; **none is described as machine learning** and none uses invented data.

| Innovation | Where to demo |
|---|---|
| **Explainable risk** — the score is rebuilt from the stored explanation with the Oracle procedure's weights and shown as "1 × high (40) + … = 75 ✓ reproduces the stored score". | Dashboard card; Risk → inspection |
| **Smart prioritisation** — outstanding corrective actions ranked by an urgency score (severity + days overdue + missing owner) with the reasons printed. | Dashboard; Corrective Actions |
| **Intelligent overdue monitoring** — overdue is calculated, not trusted; one click marks OVERDUE and sends de-duplicated notifications to the responsible inspectors. | Corrective Actions → *Run overdue check*; Notifications |
| **Actionable recommendations** — a Management attention panel turns live counts into prioritised advice with a link to the right module. | Dashboard (top) |
| **Natural-language querying of real data, safely** — plain-English questions mapped to a fixed catalogue of read-only queries; the exact query is shown. | Ask the System |
| **Early-warning watchlist and what-if simulator** | Prediction Centre |
| **Data provenance** — 2017 census facts vs synthetic/demo inspection records labelled everywhere. | Dashboard, Analytics |
| **Audit-aware by design** — the signed-in user is pushed into Oracle so existing triggers record the true person. | Audit History |

*Value to state in the report:* inspectors act on the most dangerous overdue items first; supervisors see what needs
approval; analysts can show exactly why a score is what it is; managers get plain-language answers without SQL; and the
system is honest about what it cannot predict.

### Suggested 6-minute demo
1. Sign in as `inspector_demo` → Establishments (filter, open one) → *Create inspection* → update status → add checklist item (FAIL) → record finding (HIGH) → add corrective action.
2. `supervisor_demo` → Notifications → Inspections → approve → Corrective Actions → *Run overdue check*.
3. `analyst_demo` → Risk → open the inspection → *Calculate risk* → show the 75 / HIGH breakdown ✓ → Ask the System ("Which findings require management attention?") → Prediction Centre (readiness + simulator).
4. `admin_demo` → Audit History (filter table INSPECTIONS: the inspector's name is on every change) → User Management → Dashboard.

## 4. Installation on Windows (step by step)

(If you already ran Stage 1, replace the project folder contents with this ZIP but **keep your `.env` file**; passwords you already set stay valid.)

1. **Python** 3.11–3.14 from https://www.python.org/downloads/ (tick *Add python.exe to PATH*). Check `python --version`.
2. **Unzip** to a simple folder such as `C:\rfsms` (not OneDrive). Open PowerShell there: `cd C:\rfsms`
3. **Environment and packages**
   ```
   python -m venv venv
   venv\Scripts\Activate.ps1
   pip install -r requirements.txt
   ```
   (If activation is blocked: `Set-ExecutionPolicy -Scope Process Bypass`.)
4. **Settings**: `copy .env.example .env`, then `notepad .env` and set `SECRET_KEY` (generate with `python -c "import secrets; print(secrets.token_hex(32))"`) and `ORACLE_PASSWORD`. Keep `ORACLE_USER=LECTURER`, `ORACLE_DSN=localhost:1521/XEPDB1`. Save as `.env` (not `.env.txt`).
5. Make sure Oracle and its listener are running (Windows Services).
6. `python selftest.py` — expect all PASS (a WARN about passwords is fine before step 7).
7. `python set_password.py --demo-users` (choose passwords for the four demo accounts; only salted hashes are stored).
8. `python selftest.py --write-test` — runs a full create → update → risk → audit workflow and **rolls it all back** (nothing is saved).
9. `python app.py` → open http://127.0.0.1:5000 and sign in.
10. Optional offline tests: `python -m unittest discover -s tests -v`

The pages load Bootstrap and Chart.js from a CDN, so internet access is needed for styling and charts.

**Inspector accounts:** an inspector must also have a row in `INSPECTORS`. `inspector_demo` already has one; for new inspector users use *User Management → Register as inspector*.

## 5. Database notes (no SQL scripts needed)

Tables the application writes to (INSERT/UPDATE only, bind variables only, never DELETE): `INSPECTIONS`, `INSPECTION_CHECKLIST_ITEMS`,
`INSPECTION_FINDINGS`, `CORRECTIVE_ACTIONS`, `FOLLOW_UP_INSPECTIONS`, `INSPECTION_SCHEDULES`, `INSPECTION_NOTIFICATIONS`,
`RISK_ASSESSMENTS` (via the existing procedure), `AUDIT_HISTORY` (app-level rows), `APP_USERS`, `APP_USER_CREDENTIALS`, `INSPECTORS`.
**Census tables are read-only** (`CENSUS_STAGING`, `ESTABLISHMENTS`, `ESTABLISHMENTS_CLEAN`). Existing procedures, triggers and constraints are used, never modified.
Inspections link to `ESTABLISHMENTS.ESTABLISHMENT_ID` (the foreign-key table); census details are joined through `SOURCE_RECORD_ID`.
Rolled-back or failed inserts consume identity numbers, so ID gaps are normal.

## 6. Test report

**Tested here — 111 automated tests, all passing** (Python 3.12.3, fake database layer):
login/lock-out/CSRF/session re-validation; the permission matrix on every module URL; for each module: valid create/update writes the right
bind values, invalid input is rejected with no write, other inspectors' records are forbidden, transactions commit only on success, Oracle
errors become friendly messages (no internals); establishment search/filter/pagination offsets; status workflow and concurrent-change detection;
approval; findings/actions rules; overdue highlighting and the overdue job; follow-up completion; risk calculation (analyst only, repeat
confirmation, audit row); analytics render and CSV formula protection; prediction readiness and simulator; Ask the System (the 8 questions from your
brief, role limits, user text never reaches SQL); notifications scoped to the user; user management (hash only, last-admin and self-lock guards);
audit filters; dashboard unchanged and refreshed after writes. **Static SQL checks:** all 139 SQL statements use only tables/columns that exist in
your `schema_export.txt`, are INSERT/UPDATE/SELECT only, and use no Oracle-reserved bind names.

**Verified only on your computer (`selftest.py`):** connection; row counts; every SQL statement compiling on Oracle 21c (check 11, `EXPLAIN PLAN`, nothing executed);
procedures valid; triggers enabled; identifier handling; census link; live dashboard queries; and with `--write-test` (check 12) the real insert/update/
constraint/trigger/`CALCULATE_INSPECTION_RISK`/audit behaviour, rolled back.

**Not tested at all:** browser appearance and mobile layout (written responsively but not viewed), Chart.js rendering, speed of the 190,288-row queries,
Windows installation, Python 3.14 (tested on 3.12).

## 7. Incomplete / deliberately not done
- **Registering new establishments** — postponed by agreement (would need writes to `CENSUS_STAGING`).
- **Inspection evidence** (`INSPECTION_EVIDENCE`: photos/documents) — not implemented.
- **Machine learning** — not implemented, because no real outcome data exists; the Prediction Centre says so and shows the live readiness test.
- **Deleting records** — intentionally absent to preserve data. Administrators cannot create or edit inspections (matrix); they can schedule and manage users.
- **Ask the System** is keyword-rule based (19 question types), not a language model; unusual phrasing may be declined.
- Census codes are shown as codes (no descriptions exist in the database). Synthetic/demo flagging uses the wording of notes/method names (stated on the pages).
- Login lock-out is in memory (resets on restart). The app connects as the schema owner `LECTURER` (acceptable for coursework).

## 8. Troubleshooting
| Message | Fix |
|---|---|
| ORA-01017 | wrong `ORACLE_PASSWORD` in `.env` |
| Cannot reach Oracle / ORA-12541 / 12514 | start Oracle + listener; check `ORACLE_DSN` |
| "No password yet" at login | `python set_password.py --demo-users` |
| "Your account is not registered as an active inspector" | User Management → Register as inspector |
| selftest check 11 lists a statement | send me that line; it names the exact query and Oracle error |
| pip/import error on Python 3.14 | install Python 3.12 beside it and use `py -3.12 -m venv venv` |

## 9. Layout
```
app.py config.py db.py set_password.py selftest.py .env.example requirements.txt
auth/        login, hashing, roles, CSRF, throttle
core/        forms, paging, cache, permissions, audit, notifications, lookups
dashboard/   live dashboard (queries, rules, cache)
modules/     one file per module (m_*.py) + navigation registry
templates/ static/   pages, CSS, JS
tests/       111 offline tests + static SQL checker (schema_columns.json comes from your schema export)
```
