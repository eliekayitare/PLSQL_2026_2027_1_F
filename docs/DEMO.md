# ARMS - Demo script

**Academic Records Management System** - UWASE Cathy (29078), INSY 8311 PL/SQL, group F.

This script follows the 14 points of the demo video. For each point it says what to open, what to run, what to say, and what you should see. Every number below comes from a fresh run of all the scripts (README, "How to run").

## Before recording
1. On a fresh schema, run every step of "How to run" in the README: `sql/01` to `sql/15` and the staging load (about 20 seconds). The scripts in `sql/demos/` are run live, in points 6, 8, 12 and 14. Run `demo4_live_rule_change.sql` only after `demo1_business_rules.sql`.
2. Keep these windows open: SQL Developer (connected as the ARMS owner), GitHub (branch `29078_uwase_cathy_finalproject`), and a PowerShell window in `website\`.
3. Start the website: `.\run_website.ps1 -User <your_user>`, then open http://localhost:8501. For "Ask the AI", put your API key in `website\.env` (README, "How to run").
4. Demo logins: every sample user has the password `Arms@2026`.

| Login | Role | Use it for |
|---|---|---|
| `admin.eric` | Admin | users, audit, retraining |
| `registrar.ange` | Registrar | records, enrollment, grade approvals, audit |
| `instructor101` | Instructor (dataset) | former students from 2013-2014 |
| `grace.mukamana` | Instructor (sample) | grade changes |
| `alice.johnson` | Student | own record, enrollment |
| `paul.habimana` | Instructor, **inactive** | shows that inactive users are stopped |

---

## 1. The problem, the real data and its size
**Show:** `README.md` (Problem Statement) and `dataset/README.md`.

**Say:**
- Universities keep academic records in scattered files.
- Instructors lose track of their former students.
- Nobody sees early who is about to fail or drop out.
- ARMS keeps records, rules, access and history in Oracle, and uses real student data to find who needs help.

**Data:** the *Open University Learning Analytics Dataset* (OULAD). It holds real, anonymised records from The Open University (UK), published on the UCI repository under licence CC BY 4.0.

| File | Rows |
|---|---:|
| studentInfo.csv | 32,593 |
| studentRegistration.csv | 32,593 |
| studentAssessment.csv | 173,912 |
| assessments.csv | 206 |
| courses.csv | 22 |
| **Total** | **239,326** |

**Result in ARMS:** 28,785 students, 32,593 enrollments and 173,739 assessment results, across 22 course offerings in 2013-2014.

## 2. Git
**Show:** GitHub, branch `29078_uwase_cathy_finalproject` in `eliekayitare/PLSQL_2026_2027_1_F`, then the commit list:

```powershell
git log --oneline
```

**Say:** the project was built in steps, one commit per step, all by `kcscathy-maker`:
1. Documents and design.
2. Tables and data.
3. Instructor records.
4. Bulk load.
5. Roles.
6. Business rules.
7. Audit.
8. Analysis.
9. Prediction.
10. AI user.
11. Website.
12. This demo.

## 3. ER design (25 tables)
**Show:** the diagram below. It is generated from the foreign keys in the database. The 5 `STG_` staging tables, `AUDIT_LOG`, `RECORD_ACCESS_LOG` and `DEPARTMENT` have no foreign keys, so they are not drawn.

```mermaid
erDiagram
    STUDENTS ||--o| STUDENT_PROFILES : "has"
    STUDENTS ||--o{ ENROLLMENTS : "enrolls"
    STUDENTS ||--o{ GRADES : "receives"
    STUDENTS ||--o{ ASSESSMENT_RESULTS : "scores"
    COURSES ||--o{ ENROLLMENTS : "taken in"
    COURSES ||--o{ GRADES : "graded in"
    COURSES ||--o{ ASSESSMENTS : "has"
    COURSES ||--o{ COURSE_PREREQUISITES : "requires"
    COURSES ||--o{ TEACHING_ASSIGNMENTS : "taught as"
    COURSES ||--o{ COURSES_INSTRUCTORS : "taught by"
    TERMS ||--o{ ENROLLMENTS : "in"
    TERMS ||--o{ GRADES : "in"
    TERMS ||--o{ ASSESSMENTS : "in"
    TERMS ||--o{ TEACHING_ASSIGNMENTS : "in"
    INSTRUCTORS ||--o{ TEACHING_ASSIGNMENTS : "teaches"
    INSTRUCTORS ||--o{ COURSES_INSTRUCTORS : "teaches"
    ASSESSMENTS ||--o{ ASSESSMENT_RESULTS : "results"
    GRADES ||--o{ GRADE_CHANGE_REQUESTS : "change asked"
    ROLES ||--o{ ROLE_PERMISSIONS : "allows"
    ROLES ||--o{ APP_USERS : "given to"
    STUDENTS ||--o| APP_USERS : "logs in as"
    INSTRUCTORS ||--o| APP_USERS : "logs in as"
    APP_USERS ||--o{ GRADE_CHANGE_REQUESTS : "requests / decides"
    LOAD_RUNS ||--o{ LOAD_REJECTS : "rejected rows"
    PRED_RUNS ||--o{ PRED_RESULTS : "scores"
    PRED_RUNS ||--o{ PRED_EVALUATION : "measures"
```

**Say:**
- The core is Students, Courses, Terms and Instructors.
- `TEACHING_ASSIGNMENTS` keeps who taught what in which term. That's how an instructor still finds former students years later.
- Around the core: security (Roles, App_Users), rules (prerequisites, grade change requests), the load log, and the prediction tables.

## 4. Proof of tables and constraints
**Run** in SQL Developer: `10_verify_load.sql`, parts 1 and 2.

**Expect:**
- Row counts for each table.
- For each table, how many PK, FK and CHECK constraints it has.

| | Count |
|---|---:|
| Tables | 25 (+5 staging) |
| Primary keys | 25 |
| Foreign keys | 28 |
| Check constraints | 96 |
| Unique constraints | 5 |

## 5. Bulk load with a reject table
**Show:** `dataset/load_staging.ps1` (SQL*Loader puts the CSV files into the `STG_` tables), then `sql/08_pkg_load.sql` and `sql/09_run_load.sql`, which you ran before recording.

**This is what `09_run_load.sql` printed (about 5 seconds):**

```
Rows read from staging ........... 206,711
Rows loaded ...................... 296,734
Rows rejected .................... 173
Rejected by reason:  MISSING_SCORE .... 173
```

More rows are loaded than read, because one student row fills Students, Student_Profiles, Enrollments and Grades.

**Say:**
- `pkg_load` uses `BULK COLLECT LIMIT 1000` and `FORALL ... SAVE EXCEPTIONS`.
- A bad row doesn't stop the load. It goes to `LOAD_REJECTS` with the reason, the source file, the key and the raw value: here, the 173 scores recorded as "?".
- Each run is logged in `LOAD_RUNS`.

**Show:**
```sql
SELECT * FROM load_runs;
SELECT * FROM load_rejects FETCH FIRST 5 ROWS ONLY;
-- run the load again: refused with ORA-20302, the data cannot be loaded twice
EXEC pkg_load.run_load(p_user_id => 1);
```

## 6. Business rules with ORA-20xxx errors
**Run:** `demo1_business_rules.sql`.

**Expect:** 14 refusals, each with its own message:

| Error | Rule |
|---|---|
| ORA-20401 | Inactive student |
| ORA-20402 | Prerequisite not passed |
| ORA-20403 | Over 18 credits |
| ORA-20404 | Enrollment deadline passed |
| ORA-20405 | Already enrolled or passed |
| ORA-20406 / 20407 / 20413 | Wrong instructor, not enrolled, term not started |
| ORA-20408 | Invalid grade |
| ORA-20409 | A student may enroll only themselves |
| ORA-20410 / 20411 | Grade change after the term (needs the registrar), reject needs a reason |

**On the website:** log in as `alice.johnson`, open My record, and enroll in *Artificial Intelligence*. The page shows:

```
ORA-20402: Alice Johnson must first pass: Data Structures and Algorithms (rule R2).
```

## 7. Roles, with inactive users stopped
**Say:**
- There are 4 roles: Student, Instructor, Registrar and Admin.
- Every package call starts with `pkg_security.check_access(user, action)`.

**Show:**
1. On the website, log in as `paul.habimana`. He is refused with `ORA-20001: Your account is inactive`, but only after typing the right password.
2. Log in with a wrong password. You get `ORA-20009`, the same message as for an unknown username. 5 wrong passwords lock the account.
3. In SQL Developer:
   ```sql
   EXEC pkg_security.check_access(4, 'VIEW_MY_STUDENTS');
   EXEC pkg_security.list_users(6);
   ```
   - The first gives ORA-20001 (Paul is inactive).
   - The second gives `ORA-20002: Role STUDENT cannot MANAGE_USERS`.
4. On the website, each role sees only its own pages.

**Say:** passwords are stored only as salted SHA-256 hashes.

## 8. Four triggers
**Show:** `06_audit.sql`, then:

```sql
SELECT trigger_name, table_name FROM user_triggers ORDER BY 1;
```

**Audit triggers:**

| Trigger | Table |
|---|---|
| `trg_audit_grades` | GRADES |
| `trg_audit_students` | STUDENTS |
| `trg_audit_enrollments` | ENROLLMENTS |
| `trg_audit_app_users` | APP_USERS |

**Also:**
- `trg_audit_log_read_only` protects the history (ORA-20501).
- `trg_enroll_record_teacher` and `trg_students_keep_records` support the instructor records.

**Run:** `demo2_audit.sql`. It changes data, shows the history, and tries to delete an audit row (refused).

## 9. Audit history recording the app user
**On the website:**
1. As `grace.mukamana`, open Grades and change a grade in an ended term. It becomes a request (rule R8).
2. As `registrar.ange`, open Grade changes and approve it.
3. As `admin.eric`, open Audit history.

**Expect:** a new GRADES row (`grade=B` → `grade=A`) with **app_username = registrar.ange**, although the website connects to Oracle with a single account.

**Say:**
- The trigger takes the user from `pkg_security`, which `check_access` sets.
- A change made directly in SQL is recorded as "(direct SQL)", with the Oracle user, OS user and program.
- The bulk load writes one summary row, not 296,734.
- Passwords appear only as `(set)` or `(changed)`.

## 10. Views, charts and 3 findings
**Show:** the website's Outcomes page (charts with tooltips), `docs/FINDINGS.md`, and `docs/charts/*.svg`. In SQL Developer:

```sql
SELECT finding_no, title, evidence FROM v_ai_findings;
```

**The 3 findings:**
1. **The first assessment is the earliest warning.**
   - 7,239 students (22.2%) never submitted it.
   - Only 1.8% of them passed, and 77.8% withdrew.
   - Of students who scored 80 or more, 73.2% passed.
2. **Too many credits leads to withdrawal.**
   - Students taking over 120 credits withdrew 51.3% of the time, against 25.4% for 60 credits or fewer.
   - Their pass rate was 30.4% against 51.8%.
3. **Pass rates follow deprivation.**
   - 35.2% pass in the most deprived areas, against 57.5% in the least.
   - That's a gap of 22.3 points.

**Say:** the findings are computed live by the views. Groups under 10 students are hidden, and no view shows a name.

## 11. Prediction comparing 2 methods
**Show:** the website's Risk prediction page, or in SQL:

```sql
SELECT * FROM v_ai_prediction_comparison;
```

Trained on 12,015 enrollments from 2013, tested on 15,889 from 2014. Base rate 44.5%.

| Method | Accuracy | Precision | Recall | F1 | Caught | Missed |
|---|---:|---:|---:|---:|---:|---:|
| Rule (first assessment missed or under 40) | 65.6% | 78.8% | 31.2% | 44.7% | 2,208 | 4,866 |
| Naive Bayes (6 facts, in SQL) | 69.3% | 70.2% | 54.1% | 61.1% | 3,824 | 3,250 |

**Say:**
- Naive Bayes finds 1,616 more students at risk, for 1,033 more false alarms.
- For offering help early, recall matters most.

**Show:** the "What if" form. Choose credits 61-90, first attempt, IMD 20-30%, "Lower Than A Level", age 0-35. With the first assessment "Not submitted" the risk is 97.9%; change only that to "60-79" and it drops to 57.9%.

**As admin:** "Run pkg_predict.train_and_compare" retrains in about 4 seconds and gives the same results.

## 12. Read-only AI that answers from views only
**Run:** `demo3_ai_reader.sql`, connected as AI_READER.

**Expect:**
- The `v_ai_*` views can be read.
- Tables give ORA-00942.
- UPDATE, DELETE and CREATE give ORA-01031.
- Package calls give PLS-00201.

**On the website:** open Ask the AI and ask *"Which course has the highest withdrawal rate?"* Claude answers from `v_ai_course_outcomes`, and the SQL it ran is shown under the answer.

Then ask it to *"list the names of students who failed"*. The views hold no names, so it has nothing to list them from. A query on `STUDENTS` would be refused by the website's check and by Oracle.

**Say:** there are two separate checks:
1. The website's SQL check: one SELECT, `v_ai_*` views only, no package calls.
2. Oracle's permissions on AI_READER.

## 13. A website (Option A)
**Show:** http://localhost:8501. Log in as each role and show its menu:

| Role | Pages |
|---|---|
| Student | My record |
| Instructor | My students (Current / Former) and Grades |
| Registrar | Student records, Enroll, Grade changes, Audit |
| Admin | Users, Audit |

**Point out:** `instructor101` → My students → **Former** lists students from 2013-2014. Opening one shows their grades, and the access is written to `RECORD_ACCESS_LOG`.

**Say:** the website has no access logic of its own. Every page calls an ARMS package, and the database decides.

## 14. A live rule change
**Story:** "The university lowers the credit limit from 18 to 12."

**Run:** `demo4_live_rule_change.sql`. It edits one constant in `pkg_rules`, recompiles, and enrolls Bob:

```
Credit limit now: 12
Enrolled Bob Smith in OU Module DDD ... (7 of 12 credits this term).
Enrolled Bob Smith in OU Module EEE ... (11 of 12 credits this term).
ORA-20403: Bob Smith has 11 credits in Spring 2027; adding OU Module FFF (4) would pass the limit of 12 (rule R3).
-- back to 18:
Enrolled Bob Smith in OU Module FFF ... (15 of 18 credits this term).
```

**On the website:** to show it there too, run the script only up to the first `CREATE OR REPLACE PACKAGE pkg_rules` (limit 12). The enrollment pages now say "at most 12 credits per term", and an enrollment over 12 is refused. Then run the rest, which puts it back to 18. The website keeps working; nothing needs restarting.

**Say:** one value in one package changes the rule everywhere: SQL Developer, the website, and every future enrollment. No table or other code changes.
