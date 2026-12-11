# NCD-CARE: non-communicable disease screening and follow-up

**Course:** INSY 8311 Database Development with PL/SQL, final project (AUCA)
**Student:** Kagisha, ID 20251sen172

## 1. Problem
In Rwandan health centres, people with diabetes, hypertension and related conditions are often found late, and High risk patients are lost after the first visit. NCD-CARE lets a nurse screen a patient, scores the diabetes risk automatically, creates a follow-up and an alert for High risk patients, lets the doctor decide on diagnosis, care plan and referral, and gives the district health manager anonymous summaries.

## 2. Users and what each may do
| Role | Account (demo) | Can do |
|------|----------------|--------|
| Nurse | nurse@ncdcare.test | register patients, record screenings, schedule follow-ups, send a referral request to the doctor, view the patients of own health centre |
| Doctor | doctor@ncdcare.test (Gasabo), doctor2@ncdcare.test (Kicukiro) | record screenings, diagnose, create care plans, create and approve referrals, close follow-ups, view all patients of own centre |
| District health manager | manager@ncdcare.test | district reports and survey analytics (numbers only, no patient details) |
| Admin | admin@ncdcare.test | users, roles, settings, audit history (no patient data) |

Demo password for all accounts: `Ncd@2026`. The database passwords are never stored in any file.

## 3. Data
Kaggle *Diabetes Health Indicators* (BRFSS 2015): 253,680 rows loaded through an external table into staging, cleaned by `ncd_clean_pkg`: **228,890 rows kept, 24,790 rejected, each with a reason** in `rejected_rows` (nothing is deleted silently). The cleaned survey data trains the risk model and gives the disease analytics.

## 4. What is in the database
- **20 core tables** + 1 external table (ER diagram: `NCD-CARE_ERD.png`; constraints: `NCD-CARE_Constraints.xlsx`), all with named `pk_`, `fk_`, `uq_`, `ck_` constraints.
- **17 packages**, **23 triggers**, **26 views**, **1 scheduled job**.
- Application login with `ncd_security_pkg` (role permissions checked in every package, an inactive account cannot act).
- Audit history of changes (who, what, when) in `audit_log`, which can never be changed.
- A read-only database user `ai_reader` for the assistant, with select on six `v_ai_*` views only.

### The 8 business rules
See `BUSINESS_RULES.md` (where each rule is enforced, error codes, tests). In short: role checks, screening values and dates, patient age 18+ and one screening per day, High risk creates a follow-up within 30 days, referral needs a High risk assessment or a confirmed diagnosis, no follow-up in the past and Defaulted after 7 days, confirmed diagnoses are never deleted and every change has a reason.

## 5. The application (Streamlit)
Pages by role: Overview, Patients, Screening (the system calculates Low, Medium or High automatically), Referral requests (nurse), Clinical work (doctor: referral requests, diagnoses, due follow-ups), Conditions (filters), Risk scoring, Follow-ups, Alerts, Analytics, Assistant, District reports, Administration.

**Risk prediction.** `train_risk_model.py` trains a logistic regression (AUC 0.804). `compare_methods.py` compares it with a points rule and a decision tree on the same test people; logistic regression is best and is used. Thresholds Medium 0.135 and High 0.26 are stored in `system_config`.

**Analytics.** Disease prevalence, growth with age, comorbidity, trends of risk and disease over time (window functions `SUM OVER` and `LAG` in `ncd_trend_pkg`) and a 7-day forecast (`forecast.py`: moving average against linear trend, the better one is used).

**Assistant.** A rule-based chatbot. Summary questions read the `v_ai_*` views as the read-only user `ai_reader`; patient questions use the permissions of the logged-in user. For anything else it answers "I don't have that data".

## 6. How to install and run
Requirements: Docker Desktop, the Oracle Free container named `oracle-free` (port 1521), Python 3.13, SQL Developer.

**Database** (SQL Developer, service `freepdb1`)
1. As `sys`: `00_admin_setup.sql` (creates user `ncd_care` and the csv directory). Put the Kaggle csv in the folder mapped to `/opt/oracle/csv`.
2. As `ncd_care`, in this order: `01_staging_tables.sql`, `02_data_profile.sql`, `03_create_tables.sql`, `04_verify_tables.sql`, `05_import_package.sql`, `06_clean_package.sql` (run the import), `07_seed_reference_data.sql`, `08_security_package.sql`, `09_test_security.sql`, `10_business_rule_triggers.sql`, `11_test_business_rules.sql`, `12` to `19` (packages, job, alerts, audit, views, risk), `20_end_to_end_tests.sql`, `22` to `25` (conditions, disease analytics, trends, referral requests).
3. As `sys`: `26_ai_reader_user.sql`; then as `ncd_care`: `26_ai_views.sql`.
4. As `ncd_care`: `21_verify_database.sql`. Expected: **ALL CHECKS PASS 18/18** (26 views, 17 packages, 23 triggers, 20 core tables).
5. Optional: `27_live_rule_change_demo.sql`.

**Application** (Terminal)
```
python3.13 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python train_risk_model.py --save-thresholds      # trains the model and saves the thresholds
python compare_methods.py                        # method comparison
python seed_demo_data.py --count 80              # optional demo patients (remove with --remove)
./run.sh                                         # starts Docker, the database and the dashboard
```
`run.sh` asks for the `ncd_care` password and for the `ai_reader` password (Enter to skip). The dashboard opens at http://localhost:8501.

## 7. How the work was checked
| Script / program | What it proves |
|------------------|----------------|
| `04_verify_tables.sql` | 20 tables, 167 columns, 19 PK, 29 FK, 7 UQ, 45 CK |
| `09_test_security.sql` | login, roles and permissions |
| `11_test_business_rules.sql` | the 8 business rules, with PASS or FAIL per line |
| `20_end_to_end_tests.sql` | a full High risk story from registration to closed follow-up (88 checks) |
| `22`, `23`, `24`, `25` | conditions, disease analytics, trends, referral requests (each with its own test) |
| `check_ai_reader.py` | the assistant's database user is read-only |
| `21_verify_database.sql` | the whole database in one grid |

## 8. Screenshots
The main screenshots are shown here. All 18 are in the folder `Screenshots/`.

**Business rules tested** (`11_test_business_rules.sql`, PASS or FAIL per line)

![Business rule tests](Screenshots/05_business_rules_tests.png)

**The whole database verified in one grid** (`21_verify_database.sql`)

![Database verification](Screenshots/07_verify_database.png)

**The nurse records a screening and the system calculates the risk**

![Screening](Screenshots/10_screening.png)

**Comparison of the three prediction methods**

![Method comparison](Screenshots/15_method_comparison.png)

**District health manager (numbers only)**

![District reports](Screenshots/17_district_reports.png)

**More in `Screenshots/`:** `01_verify_tables.png`, `02_data_load.png`, `03_rejected_rows.png`, `04_security_tests.png`, `06_end_to_end.png`, `08_login.png`, `09_inactive_user_refused.png`, `11_nurse_referral_request.png`, `12_doctor_referral.png`, `13_analytics_trend.png`, `14_forecast.png`, `16_assistant.png`, `18_admin_users.png`.

## 9. Project structure
```
SQL/        00_admin_setup.sql ... 27_live_rule_change_demo.sql
app.py chatbot.py forecast.py db.py        the dashboard, assistant and helpers
train_risk_model.py compare_methods.py score_screenings.py findings.py
seed_demo_data.py shift_demo_dates.py check_ai_reader.py run.sh
artifacts/  model, charts and comparison files created by the training
docs/       BUSINESS_RULES.md, FINDINGS.md
Screenshots/  18 screenshots of the tests and the application
```

## 10. Limits
- The risk score is a screening aid, not a diagnosis; a doctor decides.
- The model is trained on survey data from the United States (BRFSS 2015), not on Rwandan patients.
- The demo patients and screenings are generated for the demonstration; their numbers are not real health statistics.
- The forecast is an estimate from the screening history in the system.
