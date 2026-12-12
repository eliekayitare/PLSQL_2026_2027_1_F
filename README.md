# Student Dropout Early Warning System

INSY 8311 Database Development with PL/SQL, AUCA. Final project, individual.

|  |  |
| --- | --- |
| Names | Mpano Benjamin (ID 20251SEN283) |
| Branch | `20251SEN283_benjamin_mpano_finalproject` |
| Data | Open University Learning Analytics Dataset (OULAD) |
| Database | Oracle XE 21c (Docker), schema `dropout_app` |
| Website | Streamlit (Option A), Python notebook for analysis and the AI question box |


## 1. What this project does

Universities usually find out that a student has dropped out only after the student has already left. However, there are warning signs, such as low scores, late submissions, missed assessments and previous attempts, that can be noticed early. This matters because a dropout that is seen before it happens can be prevented: the university can find out what is going wrong and act to reduce it. The problem affects university staff, who need to understand what leads to dropout, track students at risk and act on it. It also affects students, who need to know their own risk and be guided or counselled when they are at risk.

In this project a student who has **Withdrawn** as final result counts as a dropout. The system scores every enrollment for risk, warns teachers when a student reaches HIGH risk, forecasts weekly withdrawals per presentation, and answers plain-language questions from read-only views.

## 2. What is in the repository

```
sql/        01_staging.sql ... 99_demo.sql   all database code, run in this order
app/        db.py  charts.py  ai_engine.py  streamlit_app.py
            analysis.ipynb  requirements.txt  .env.example
docs/       er_diagram.png  screenshots/
README.md   this file
20251SEN283_benjamin_mpano_finalproject.pdf  the short report
```

CSV files and the `.env` file (passwords and API keys) are not in Git.

## 3. How to run it

## 3.1 Database

1. Start Oracle XE 21c in Docker and open a connection to `XEPDB1`.
2. Put the OULAD CSV files in the folder used by the directory object in `01_staging.sql` (the CSV files are not in Git).
3. Run the scripts in this order: `01_staging.sql`, `02_tables.sql`, `03a_helpers.sql`, `03b_load_reference.sql`, `03c_load_students_enrollments.sql`, `03d_load_scores.sql`, `04_security.sql`, `05_scores.sql`, `05b_enrollment_rules.sql`, `06_risk.sql`, `06b_forecast.sql`, `07_reports.sql`, `07b_ai_views.sql`, `08_admin.sql`, `08b_stats.sql`.
4. The load scripts only work on empty tables. To load again, run `02_tables.sql` first.
5. `07b_ai_views.sql` creates two read-only database users (`ai_reader`, `ai_student`). Creating users needs a DBA account. Choose your own passwords and keep them in `app/.env`, never in Git.

## 3.2 Website and notebook

```
cd app
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env      # then fill in the database and AI settings
streamlit run streamlit_app.py
```

The notebook `app/analysis.ipynb` uses the same `db.py`, `charts.py` and `ai_engine.py`. Open it with the kernel of the same virtual environment.

## 3.3 Demo accounts

| User | Role | Note |
| --- | --- | --- |
| admin | ADMIN | Full access |
| teacher1 | TEACHER | Reads risk, enters scores |
| student1 | STUDENT | Sees only own data |
| old_teacher | TEACHER | Inactive on purpose: every action is refused |

The demo-only passwords are in `sql/04_security.sql`.

## 4. Database design

![ER diagram: 16 tables, 12 foreign keys](docs/er_diagram.png)

| Table | Purpose |
| --- | --- |
| courses | The 7 OULAD modules (course codes) |
| course_presentations | One run of a course (for example 2014J): length in days |
| assessments | Tests and assignments of a presentation: type, due day, weight |
| students | One row per student: region, education, IMD band, disability, generated name |
| enrollments | A student in one presentation: result, registration and unregistration day |
| scores | One score per student and assessment: day submitted, score, banked flag |
| roles | ADMIN, TEACHER, STUDENT |
| app_users | Application accounts: salted password hash, role, active flag, student link |
| audit_log | History: who, what, when, old and new value |
| risk_flags | Current risk level and points of each enrollment, with the reason inputs |
| alerts | One alert when an enrollment reaches HIGH risk |
| risk_settings | All risk limits and the forecast warning limit (editable by the admin) |
| withdrawal_forecast | Weekly withdrawals per presentation: actual, moving average, trend |
| load_report | One line per table per load: read, loaded, rejected, flagged |
| rejected_rows | Every row the load refused, with the reason and the raw data |
| name_pool | First and last names used to generate readable student names |

## 5. Data loading and cleaning

The CSV files are read into staging tables first. PL/SQL then cleans and moves the rows into the real tables with `BULK COLLECT ... LIMIT` and `FORALL`. A row that fails is never deleted or hidden: it goes to `rejected_rows` with the reason and the raw data, and every load writes one line per table to `load_report`.

| Table | Rows read | Loaded | Rejected | Flagged |
| --- | --- | --- | --- | --- |
| course_presentations | 22 | 22 | 0 | - |
| assessments | 206 | 206 | 0 | 11 |
| students | 28,785 | 28,785 | 0 | 971 |
| enrollments | 32,593 | 32,593 | 0 | 102 |
| scores | 173,912 | 173,141 | 771 | - |

A row was flagged and still loaded when it was usable but had something doubtful or missing: 971 students have no IMD band, 102 enrollments have a final result that does not match the unregistration date (Withdrawn without a date, or a date without Withdrawn), and 11 assessments have no deadline. A row was rejected when it could not be trusted or used: a score that is missing (173), a score submitted after the student unregistered (586) or a score submitted after the course ended (12). These rows are kept in `rejected_rows` with the reason and the raw data, so nothing is lost silently, the load can be explained, and the rows can be corrected and loaded again if the source data was wrong.

| Problem | How found | Decision | Rows |
| --- | --- | --- | --- |
| Score submitted after the student unregistered | Submission day compared with the unregistration day | Rejected, reason kept | 586 |
| Missing score | Score field empty in the source | Rejected, reason kept | 173 |
| Score submitted after the course ended | Submission day compared with the presentation length | Rejected, reason kept | 12 |
| Final result and unregistration day disagree | Result compared with the date | Loaded and flagged (result_mismatch = Y) | 102 |
| Missing registration date | fn_to_number turns the empty value into NULL | Loaded, reg_day left empty (not rejected, not flagged) | 45 |
| No IMD band for a student | fn_std_imd_band finds no valid value | Loaded, band left empty and counted as flagged | 971 |
| Assessment without a deadline | Date empty in the source | Loaded, due_day left empty and flagged | 11 |

## 6. Business rules

All rules are enforced in PL/SQL (packages and triggers), never in the website code. Every error has its own number and a clear message.

| # | Rule | Enforced by | Error |
| --- | --- | --- | --- |
| P1 | A score must be between 0 and 100 | pkg_scores.pr_validate, trg_scores_rules | ORA-20201 |
| P2 | A student cannot submit an assessment after unregistering from the course | pkg_scores.pr_validate | ORA-20203 |
| P3 | A submission cannot be dated after the course presentation has ended | pkg_scores.pr_validate | ORA-20204 |
| P4 | A student cannot register twice for the same course presentation | trg_enrol_rules, pkg_enrol_rules.pr_check_duplicate (key uq_enr_student_cp as backstop) | ORA-20207 |
| P5 | A final result of Withdrawn needs an unregistration date, and the other way round | trg_enrol_rules, pkg_enrol_rules.pr_check_result | ORA-20208 |
| P6 | Only a tutor records or changes a score (the admin can also correct scores), and every change is logged | pkg_scores.pr_add_score and pr_update_score (pkg_security.pr_check_access), trg_scores_audit | ORA-20103 |
| E1 | The student must be enrolled in the presentation of the assessment | pkg_scores.pr_validate | ORA-20202 |
| E2 | One score per student and assessment | pkg_scores.pr_add_score | ORA-20205 |
| E3 | A score to change or delete must exist | pkg_scores.pr_update_score, pr_delete_score | ORA-20206 |
| E4 | Only an admin changes a risk setting, and it must be a number of 0 or more | pkg_risk.pr_set_setting | ORA-20301, 20302 |
| E5 | The last active admin cannot be deactivated, demoted or deleted | trg_users_guard | ORA-20110 |
| E6 | The history cannot be changed or erased | trg_audit_immutable | ORA-20120 |
| E7 | The present day must be a whole number from 56 to 200 | pkg_admin.pr_set_present_day | ORA-20601 |
| E8 | An inactive account can do nothing; a role can only do its own actions | pkg_security.pr_check_access | ORA-20102, 20103 |

## 7. Users, roles and access

Passwords are stored as a salted SHA-256 hash. Every public procedure and function starts with `pkg_security.pr_check_access(user, allowed_roles)`. It refuses an unknown or inactive user (ORA-20102) and a role that may not do the action (ORA-20103). It works the same from the website and from SQL Developer, and every refusal is written to the history.

| Role | Can use |
| --- | --- |
| Tutor (TEACHER) | Dashboard, At-risk students, Charts, Forecast, Alerts, Student lookup, Scores, Ask the system |
| Admin | Everything a teacher has, plus Users, Load report, History, Settings (present day) |
| Student | My scores, My risk, My presentations, Ask the system (own data only) |

## 8. Triggers and history

| Trigger | When it runs | What it does |
| --- | --- | --- |
| trg_enrol_rules | Before INSERT or UPDATE (result, unregistration day) on ENROLLMENTS | Blocks a double registration and a Withdrawn result without an unregistration day (and the reverse) |
| trg_enroll_age | INSERT or UPDATE on ENROLLMENTS | Fills age_estimate from the age band (calculated value) |
| trg_scores_rules | INSERT or UPDATE on SCORES | Blocks a score that breaks a rule, even from direct SQL |
| trg_scores_risk | INSERT, UPDATE or DELETE on SCORES | Recalculates the risk of the enrollment (status update) |
| trg_enrol_risk | UPDATE on ENROLLMENTS | Recalculates the risk when previous attempts or result change |
| trg_risk_alert | INSERT or UPDATE on RISK_FLAGS | Creates one alert when an enrollment reaches HIGH |
| trg_users_guard | UPDATE or DELETE on APP_USERS | Blocks removing the last active admin |
| trg_scores_audit | INSERT, UPDATE or DELETE on SCORES | Writes the history (who, what, when) |
| trg_audit_immutable | UPDATE or DELETE on AUDIT_LOG | Keeps the history unchangeable |

`audit_log` records who (application user), what (action, table, record), the old and new value, and when. It also records refused actions and AI questions.

## 9. Risk score

Each enrollment gets 0 to 7 points using only data up to the present day (default day 100): weighted average score below 40 gives 2 points and below 60 gives 1; 3 or more late submissions give 2 and 1 or 2 give 1; 2 or more missed assessments give 2 and 1 gives 1; a previous attempt adds 1. LOW is below 2 points, MEDIUM is 2 to 3, HIGH is 4 or more. Every limit is a row in `risk_settings`, so the admin can change a rule without changing code.

## 10. Prediction

The system predicts weekly withdrawals for each presentation with two methods and compares them on the same past weeks (week 5 up to the present week):

- **Moving average** of the last 3 weeks.
- **Linear trend** over up to 8 weeks (`REGR_SLOPE`, `REGR_INTERCEPT`).

The method with the lower mean absolute error (MAE) is used. In the last run the moving average had MAE 4.438 and the trend 6.387, so the moving average is used. A presentation gets a **warning** when the forecast for the next 4 weeks is more than 20% above the last 4 actual weeks (`warn_rise_pct` in `risk_settings`).

## 11. Ask your system (AI)

- The question goes to a free-tier model (Groq first, Gemini as backup), which writes one SELECT statement.
- `validate_sql` accepts only a single SELECT on the allowed `v_ai_*` views. Anything else is refused.
- The query runs as `ai_reader` (staff) or `ai_student` (own data only). These users have SELECT on the views and nothing else, so the AI cannot change data.
- At most 200 rows are read, and the model answers only from at most 50 of them. If the views cannot answer, it says so.
- Every question is written to the history (`AI_QUERY`).

## 12. Findings

Finding 1: Among students who were still enrolled at the present day (day 100), the share who later withdrew was 7.3% for LOW risk, 16.9% for MEDIUM and 27.3% for HIGH. The risk score therefore separates students who stayed from those who left: a HIGH-risk student was about four times as likely to withdraw as a LOW-risk one. This shows the risk assessment makes sense, and the university can use the HIGH list to contact and support students before they withdraw.

Finding 2: Course CCC has both the highest late-submission rate and the highest withdrawal rates. In CCC, 66.0% of submissions were late (Figure 4), and its presentations lose the most students, 46.4% for CCC2014B and 43.1% for CCC2014J (Figure 2). The two may be linked, although this is a pattern and not proof of a cause. The university should therefore look at the assignments given in this course, such as their deadlines and workload, and at how students attempt them.

Finding 3: The average score falls as the weight of the assessment rises: CMA 81.1 (average weight 1.2), TMA 72.6 (17.1) and Exam 65.6 (100) (Figure 3 and the `assessments` table). Students score lowest on the assessments that count most, so the university could offer revision sessions and practice tests before exams.

## 13. Screenshots

**1. Load report: rows read, loaded, rejected and flagged per table, with the rejected reasons**

![1. Load report: rows read, loaded, rejected and flagged per table, with the rejected reasons](docs/screenshots/01_load_report.png)

**2. The 16 tables with their primary key, foreign key, check and unique constraints**

![2. The 16 tables with their primary key, foreign key, check and unique constraints](docs/screenshots/02_constraints.png)

**3. Score rules broken one by one (ORA-20201 to ORA-20205), each with a clear message**

![3. Score rules broken one by one (ORA-20201 to ORA-20205), each with a clear message](docs/screenshots/03a_score_rules.png)

![3. Score rules broken one by one (ORA-20201 to ORA-20205), each with a clear message](docs/screenshots/03b_score_rules.png)

![3. Score rules broken one by one (ORA-20201 to ORA-20205), each with a clear message](docs/screenshots/03c_score_rules.png)

**4. Enrollment rules: double registration (ORA-20207) and Withdrawn without a day (ORA-20208)**

![4. Enrollment rules: double registration (ORA-20207) and Withdrawn without a day (ORA-20208)](docs/screenshots/04_enrollment_rules.png)

**5. Inactive account (ORA-20102) and wrong role (ORA-20103) stopped, and logged as DENIED**

![5. Inactive account (ORA-20102) and wrong role (ORA-20103) stopped, and logged as DENIED](docs/screenshots/05a_access_refused.png)

![5. Inactive account (ORA-20102) and wrong role (ORA-20103) stopped, and logged as DENIED](docs/screenshots/05b_access_refused.png)

**6. Triggers: the 9 triggers, a score of 10 recalculating the risk from MEDIUM to HIGH, and the HIGH-risk alert**

![6. Triggers: the 9 triggers, a score of 10 recalculating the risk from MEDIUM to HIGH, and the HIGH-risk alert](docs/screenshots/06a_triggers.png)

![6. Triggers: the 9 triggers, a score of 10 recalculating the risk from MEDIUM to HIGH, and the HIGH-risk alert](docs/screenshots/06b_risk_recalculation.png)

![6. Triggers: the 9 triggers, a score of 10 recalculating the risk from MEDIUM to HIGH, and the HIGH-risk alert](docs/screenshots/06c_alert.png)

**7. History: who, what and when for every change**

![7. History: who, what and when for every change](docs/screenshots/07_history.png)

**8. Charts from the notebook that answer the five questions**

![8. Charts from the notebook that answer the five questions](docs/screenshots/08a_charts.png)

![8. Charts from the notebook that answer the five questions](docs/screenshots/08b_charts.png)

![8. Charts from the notebook that answer the five questions](docs/screenshots/08c_charts.png)

**9. Prediction: moving average (4.438) compared with linear trend (6.387)**

![9. Prediction: moving average (4.438) compared with linear trend (6.387)](docs/screenshots/09_prediction.png)

**10. Ask your system: an answer, with the SQL it ran from the read-only views**

![10. Ask your system: an answer, with the SQL it ran from the read-only views](docs/screenshots/10_ask_answer.png)

**11. Ask your system: questions it refuses because the data is not there**

![11. Ask your system: questions it refuses because the data is not there](docs/screenshots/11_ask_refusal.png)

**12. Website: a red PL/SQL error for a score of 105, then a green success for a valid score**

![12. Website: a red PL/SQL error for a score of 105, then a green success for a valid score](docs/screenshots/12a_website_error.png)

![12. Website: a red PL/SQL error for a score of 105, then a green success for a valid score](docs/screenshots/12b_website_success.png)

**13. Live rule change: the HIGH limit changed in risk_settings, MEDIUM becomes HIGH at 3 points**

![13. Live rule change: the HIGH limit changed in risk_settings, MEDIUM becomes HIGH at 3 points](docs/screenshots/13_live_rule_change.png)

