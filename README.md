# Academic Records Management System (ARMS)

| Name | ID | Course |
|---|---|---|
| **UWASE Cathy** | 29078 | INSY 8311 PL/SQL, group F |

## The problem
Universities keep student records in scattered files. Instructors lose track of former students, rules (prerequisites, credit limits, deadlines) are checked by hand, nobody knows who changed a grade, and students who are about to fail are noticed too late.

**ARMS** keeps records, rules, access and history inside Oracle, and uses real student data to find who needs help early.

## The data
**Open University Learning Analytics Dataset (OULAD):** real, anonymised records from The Open University (UK), licence CC BY 4.0. Five CSV files hold **239,326 rows**, which become 28,785 students, 32,593 enrollments and 173,739 assessment scores (2013-2014). Source and mapping: [`dataset/README.md`](dataset/README.md).

---

## How the system works

```
CSV files --SQL*Loader--> STG_ tables --pkg_load--> ARMS tables --> views --> website / AI
                                          |               |
                               bad rows -> LOAD_REJECTS   +-- triggers --> AUDIT_LOG
```

1. **Tables (25).** At the centre are students, courses, terms and instructors. Enrollments, grades and assessment results link them. `TEACHING_ASSIGNMENTS` keeps who taught which course in which term, permanently, so an instructor can still find a former student years later.
2. **Loading real data.** SQL*Loader copies the CSV files into `STG_` staging tables. `pkg_load.run_load` then moves them into ARMS with `BULK COLLECT` + `FORALL SAVE EXCEPTIONS`. A bad row doesn't stop the load: it goes to `LOAD_REJECTS` with its reason (here, 173 missing scores). Each run is logged in `LOAD_RUNS`.
3. **Who may do what.** Every user is in `APP_USERS` with a role: Student, Instructor, Registrar or Admin. Every procedure starts with `pkg_security.check_access(user, action)`:
   - inactive user: `ORA-20001`
   - role not allowed: `ORA-20002`
   - passwords are stored only as salted SHA-256 hashes, and 5 wrong passwords lock the account
4. **Business rules.** `pkg_academic` refuses anything against the rules, each with its own `ORA-204xx` message (table below). The limits are constants in `pkg_rules`: change one value, recompile, and the new rule applies everywhere at once.
5. **History.** Triggers on `GRADES`, `STUDENTS`, `ENROLLMENTS` and `APP_USERS` write every change to `AUDIT_LOG`: old and new values, plus *which app user* made the change. Nobody can edit or delete the history (`ORA-20501`).
6. **Analysis.** The `v_ai_*` views turn the records into rates per course and per group. They hold no names, and groups under 10 students are hidden. They give the 3 findings.
7. **Prediction.** `pkg_predict` predicts who will fail or withdraw, with two methods (a simple rule and Naive Bayes, all in SQL). It trains on 2013, tests on 2014 and compares them.
8. **AI, read-only.** The AI connects as `AI_READER`, an Oracle user that can only `SELECT` from the `v_ai_*` views. The AI model (Google Gemini) writes the SQL, the website checks it, Oracle enforces the limits, and every query is shown under the answer.
9. **Website.** Streamlit pages for each role. The website has no access logic of its own: every page calls an ARMS package, so the database decides what each user sees.

---

## Folder structure
```
sql/            the database, numbered in run order (01 ... 15)
sql/demos/      4 demo scripts: rules, audit, AI user, live rule change
dataset/        OULAD CSV files, SQL*Loader control files, load_staging.ps1
website/        the website (Python, Streamlit) with Ask the AI
docs/           DEMO.md (demo script), FINDINGS.md, phase 2/3 documents, diagrams, charts
```

## How to run
Use Oracle 21c XE, pluggable database `XEPDB1`. Your user needs `CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE` and quota on its tablespace.

| # | Where | File | What it does |
|---|---|---|---|
| 1 | SQL Developer | `sql/01_create_tables.sql` | core tables |
| 2 | SQL Developer | `sql/02_sample_data.sql` | sample students, courses, grades |
| 3 | SQL Developer | `sql/03_security.sql` | roles, users, passwords, `pkg_security` |
| 4 | SQL Developer | `sql/04_instructor_records.sql` | terms, teaching history, `pkg_instructor_records` |
| 5 | SQL Developer | `sql/05_business_rules.sql` | `pkg_rules`, `pkg_academic` |
| 6 | SQL Developer | `sql/06_audit.sql` | `AUDIT_LOG`, the 4 audit triggers |
| 7 | SQL Developer | `sql/07_dataset_tables.sql` | staging and dataset tables, 10 dataset instructors |
| 8 | SQL Developer | `sql/08_pkg_load.sql` | the bulk loader |
| - | PowerShell | `.\dataset\load_staging.ps1 -User <your_user>` | CSV files into the `STG_` tables |
| 9 | SQL Developer | `sql/09_run_load.sql` | staging into ARMS, with rejects |
| 10 | SQL Developer | `sql/10_verify_load.sql` | proof: row counts, constraints, rejects |
| 11 | SQL Developer | `sql/11_analysis_views.sql` | `v_ai_*` views and the 3 findings |
| 12 | SQL Developer | `sql/12_prediction.sql` | trains and compares the two methods |
| 13 | SQL Developer | `sql/13_web_support.sql` | `pkg_web`, the lists the website shows |
| 14 | SQL Developer, **as SYSTEM** | `sql/14_ai_reader_user.sql` | creates the read-only `AI_READER` user |
| 15 | SQL Developer | `sql/15_ai_reader_grants.sql` | `AI_READER` may read the `v_ai_*` views only |
| - | Double-click | `website\setup_website.bat` once, then `website\start_website.bat` | the website, at http://localhost:8501 |

The demos in `sql/demos/` are run live during the presentation; [`docs/DEMO.md`](docs/DEMO.md) says when.

**Website settings** are in `website\.env`: the database address, the ARMS and AI_READER users and their passwords, and the AI key. `setup_website.bat` creates it from `website\.env.example`; fill in the two passwords. The same passwords log you in to SQL Developer (users `ARMS` and `AI_READER`, service `XEPDB1`).

**Ask the AI** needs a free Google Gemini API key: at aistudio.google.com click **Get API key**, then put the line `GEMINI_API_KEY=your-key` in `website\.env` and reload the page. (A paid Claude key, `ANTHROPIC_API_KEY=...`, also works.)

**If PowerShell says "running scripts is disabled on this system"** when you run `load_staging.ps1`, allow your own scripts once, for your Windows user only:
```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

`website\.env` is excluded by `.gitignore`, so passwords and keys are never committed.

---

## Users and roles
Every sample user has the demo password **`Arms@2026`**.

| User | Role | Can do |
|---|---|---|
| `alice.johnson`, `bob.smith` | STUDENT | see own record, enroll self |
| `grace.mukamana`, `linda.uwera`, `instructor101`-`110` | INSTRUCTOR | see current **and former** students, enter grades |
| `paul.habimana` | INSTRUCTOR, **inactive** | nothing: `ORA-20001` |
| `registrar.ange` | REGISTRAR | any record, enrollment, approve grade changes, audit |
| `admin.eric` | ADMIN | users, data load, prediction, audit |

## Business rules
| Rule | What it says | Error |
|---|---|---|
| R1 | Only Active students can enroll | ORA-20401 |
| R2 | Prerequisites must be passed first | ORA-20402 |
| R3 | At most 18 credits a term (`pkg_rules`) | ORA-20403 |
| R4 | Enrollment closes 14 days after the term starts (`pkg_rules`) | ORA-20404 |
| R5 | No double enrollment; no retaking a passed course | ORA-20405 |
| R6 | Only the course's instructor grades it, only enrolled students, once the term has started | ORA-20406, 20407, 20413 |
| R7 | Grade must be A, B, C, D, F, P or W | ORA-20408 |
| R8 | A grade change after the term needs the registrar's approval | ORA-20410, 20411 |

Other messages:

| Code | Meaning |
|---|---|
| ORA-20001 | inactive account |
| ORA-20002 | role not allowed |
| ORA-20009 | wrong username or password |
| ORA-20010 | account locked |
| ORA-20101 | a student with records cannot be deleted |
| ORA-20202 | an instructor can only see students they taught |
| ORA-20302 | data already loaded |
| ORA-20501 | the audit history cannot be changed |

## Triggers
| Trigger | Table | Does |
|---|---|---|
| `trg_audit_grades` | GRADES | audit row for every change |
| `trg_audit_students` | STUDENTS | audit row for every change |
| `trg_audit_enrollments` | ENROLLMENTS | audit row for every change |
| `trg_audit_app_users` | APP_USERS | audit row (a password shows only as `(set)` / `(changed)`) |
| `trg_audit_log_read_only` | AUDIT_LOG | refuses updates and deletes (ORA-20501) |
| `trg_enroll_record_teacher` | ENROLLMENTS | records who teaches each enrollment |
| `trg_students_keep_records` | STUDENTS | stops deleting a student with records (ORA-20101) |

## Findings and prediction
Full write-up with charts: [`docs/FINDINGS.md`](docs/FINDINGS.md).

1. **The first assessment is the earliest warning.** 22.2% never submitted it; only 1.8% of them passed.
2. **Too many credits leads to withdrawal.** Over 120 credits: 51.3% withdrew, against 25.4% at 60 credits or fewer.
3. **Pass rates follow deprivation.** 35.2% pass in the most deprived areas, 57.5% in the least.

| Method (trained on 2013, tested on 2014) | Accuracy | Precision | Recall | F1 |
|---|---:|---:|---:|---:|
| Rule: first assessment missed or under 40 | 65.6% | 78.8% | 31.2% | 44.7% |
| Naive Bayes on 6 facts | 69.3% | 70.2% | 54.1% | 61.1% |

Naive Bayes finds 1,616 more students at risk, so advisers should use it.

## Website and AI
| Role | Pages |
|---|---|
| Everyone | Outcomes (findings, charts), Risk prediction (with a "what if" estimate), Ask the AI, My account |
| Student | My record, Enroll |
| Instructor | My students (current / former), Grades |
| Registrar | Student records, Enroll, Grade changes, Audit history |
| Admin | Users, Audit history |

**Ask the AI** uses Google Gemini (`gemini-3.8-flash`, free tier; Claude can be used instead) with a single tool, `run_sql`. Two separate checks stand between it and the data:
1. **The website** (`website/ai_assistant.py`) accepts only one `SELECT` that reads `v_ai_*` views.
2. **Oracle** runs it as `AI_READER`, which can read nothing else: tables give `ORA-00942`, changes give `ORA-01031`. At most 200 rows come back, and a query stops after 15 seconds.

## Documents
- [`docs/DEMO.md`](docs/DEMO.md): the demo script, point by point
- [`docs/FINDINGS.md`](docs/FINDINGS.md): findings, charts, prediction
- `docs/phase2_business_process.docx` and the diagrams `docs/diagrams/swimlanes.png`, `bpmn.png`: business process (Phase 2)
- `docs/phase3_logical_design.docx` and `docs/diagrams/flow_diagram.png`: logical design (Phase 3)
