# RwandaHire
## Online Job Recruitment and Application Management System

**Student:** Muyango Hirwa Herve  
**Student ID:** 29276   
**Course:** INSY 8311 – Database Development with PL/SQL  
**Project branch:** `29276_muyango_hirwa_herve_finalproject`

## 1. Project overview

RwandaHire is a database-driven recruitment management system that connects job seekers, employers and administrators. It addresses difficulties in managing vacancies, evaluating applications consistently, monitoring skill demand and understanding labour market trends. The application uses Oracle PL/SQL for authentication, business rules, automated screening, reporting and audit history, with a React website as its user interface.

The project combines real public historical job and labour market data with clearly identified synthetic recruitment records. Historical advertisements are used for analytics, not presented as live job opportunities. Demonstration accounts, simulated companies and applications are not real personal records.

### Objectives

- Manage job vacancies, candidate CV profiles, skills and applications.
- Enforce recruitment rules and role permissions in Oracle.
- Calculate screening scores automatically and record recruitment decisions.
- Notify users of relevant events and maintain an audit trail.
- Analyse historical skill demand and Rwanda labour market indicators.
- Compare two forecasting methods and store the selected results.
- Answer supported natural-language questions through approved read-only database views.

## 2. System architecture

```mermaid
flowchart TD
    UI[React and TypeScript website - port 8443] --> API[Node.js recruitment API - port 3002]
    UI --> AI[Node.js AI API - port 3001]
    API --> APP[RWANDAHIRE_APP]
    APP --> PKG[Security, recruitment and website packages]
    PKG --> DB[(Oracle XE - XEPDB1)]
    DB --> TRG[Screening, notifications and audit triggers]
    TRG --> DB
    AI --> OLL[Local Ollama - qwen2.5:3b]
    AI --> RO[RWANDAHIRE_AI - SELECT only on approved views]
    RO --> DB
    DB --> NB[Jupyter analytics notebook]
```

| Layer | Technology |
|---|---|
| Database | Oracle Database 21c XE, XEPDB1 |
| Database logic | SQL and PL/SQL |
| Database development | Oracle SQL Developer |
| Website | React, TypeScript, Vite, Tailwind CSS |
| Backend | Node.js, node-oracledb |
| CV extraction | PDF.js, browser-side text extraction |
| Analytics | Python, pandas, matplotlib, Jupyter Notebook |
| Natural-language interface | Ollama, Qwen2.5 3B, restricted SQL queries |
| Version control | Git and GitHub |

## 3. Users and permissions

| Role | Permitted activities |
|---|---|
| JOB_SEEKER | Browse open vacancies and required skills, import a readable PDF CV, review and save profile information, select skills, apply, view own applications and withdraw eligible applications. |
| EMPLOYER | Create draft vacancies for own company, select required skills, publish vacancies, review own company's applications and record eligible recruitment decisions. |
| ADMIN | View user accounts, activate or deactivate other users, view audit history and reports. |

The database owner provisions demonstration passwords. Public self-registration and administrator registration are outside the project scope. Existing role-specific demonstration accounts are sufficient for testing the implemented workflows.

## 4. Data sources and provenance

| Source | Data and purpose |
|---|---|
| [LinkedIn Job Postings](https://www.kaggle.com/datasets/arshkon/linkedin-job-postings) | Historical international job advertisements, companies and related recruitment attributes. |
| [Historical Data Jobs](https://huggingface.co/datasets/lukebarousse/data_jobs) | Historical data-related job advertisements, including 2023 technical skill demand used for forecasting. |
| [NISR Labour Force Survey 2023](https://microdata.statistics.gov.rw/index.php/catalog/110) | Rwanda labour force survey data. |
| [NISR Labour Force Survey 2025](https://microdata.statistics.gov.rw/index.php/catalog/125) | Rwanda labour force survey data. |
| [O*NET Database](https://www.onetcenter.org/database.html) | Occupation and skill reference information. |
| Synthetic RwandaHire data | Demonstration companies, user accounts, candidate profiles, skills, vacancies and applications used to exercise recruitment workflows. |

Source labels distinguish `LINKEDIN`, `DATA_JOBS`, `SYNTHETIC` and `SYSTEM` records where applicable. Historical international skill demand should not be interpreted as Rwanda-specific demand. Survey results are weighted estimates calculated from the imported eligible records, not unweighted sample proportions.

## 5. Database design

The main schema contains 19 related tables. Staging tables receive raw source data before it is cleaned and transferred into the main schema.

| Table | Purpose |
|---|---|
| ROLES | Supported user roles |
| COMPANIES | Employer and historical company information |
| USERS | User identity, role, account status and password hash |
| CANDIDATE_PROFILES | Candidate education, experience and CV text |
| OCCUPATIONS | Occupational reference information |
| SKILLS | Skill catalogue |
| OCCUPATION_SKILLS | Skills associated with occupations |
| JOBS | Historical advertisements and recruitment vacancies |
| INDUSTRIES | Industry reference information |
| JOB_INDUSTRIES | Job-to-industry relationships |
| JOB_SKILLS | Required skills associated with jobs |
| CANDIDATE_SKILLS | Skills associated with candidate profiles |
| APPLICATIONS | Candidate applications, screening scores and decisions |
| LABOUR_FORCE | Eligible labour force survey records |
| SKILL_PREDICTIONS | Forecast values, methods and error measures |
| NOTIFICATIONS | Event-generated user notifications |
| AUDIT_LOGS | Changes, actors, database accounts and timestamps |
| IMPORT_LOGS | Data loading and cleaning counts |
| REJECTED_RECORDS | Rejected source records and rejection reasons |

Primary keys, foreign keys, unique constraints, check constraints and required fields protect integrity. The recorded schema verification showed 138 constraints across the 19 main tables before the later website integration.

Key relationships include companies to employers and jobs, users to candidate profiles, candidates to applications, jobs to applications, jobs and candidates to skills, and occupations to reference skills. Many-to-many relationships are implemented using junction tables.

## 6. Data cleaning and validation

Raw records are loaded into staging tables. PL/SQL cleaning routines validate source keys, normalise values, convert supported data types, remove or reject invalid records, resolve relationships and load accepted rows. Import logs preserve processing counts; rejected records retain reasons for investigation. Bulk processing techniques include `BULK COLLECT` and `FORALL`.

The recorded cleaning snapshot is:

| Metric | Records |
|---|---:|
| Raw records processed | 1,539,406 |
| Accepted records | 1,448,321 |
| Corrected records (subset of accepted) | 271,042 |
| Rejected records | 14,044 |
| Excluded records | 77,041 |

Reconciliation: **1,539,406 = 1,448,321 + 14,044 + 77,041**.

Corrected records are not added again to the accepted total. The second historical skill-extraction pass is excluded from the consolidated raw-data total to avoid double counting.

Selected initial loaded counts, before live website demonstration changes:

| Entity | Records |
|---|---:|
| Companies | 24,503 |
| Jobs | 909,685 |
| Historical data jobs | 785,740 |
| Historical LinkedIn jobs | 123,849 |
| Synthetic vacancies | 96 |
| Synthetic users | 231 |
| Candidate profiles | 197 |
| Synthetic applications | 478 |
| Labour force records | 104,760 |
| Job skills relationships | 3,801,156 |

The 231 synthetic users comprise 198 job seekers, 30 employers and 3 administrators. Live demonstration operations may increase counts or change application statuses; the tables above document the original analysis snapshot.

## 7. PL/SQL logic and business rules

### Main packages

- `SECURITY_PKG`: password provisioning, authentication, logout, current user and role checks.
- `RECRUITMENT_PKG`: vacancy creation, skill management, publication, profile updates, application submission, review, withdrawal and account status changes.
- `SCREENING_PKG`: assessment of matching skills, education and experience; automatic screening result.
- `AUDIT_PKG`: shared audit logging routines.
- `WEBSITE_PKG`: controlled website reads through role-aware procedures and reference cursors.
- Data cleaning and prediction packages: validated loading, rejection reporting, comparison and storage of forecasts.

### Enforced rules

1. Only authenticated, active users can perform protected operations.
2. A user must have the required role; employers may manage only their own company's vacancies and applications, and candidates may manage only their own profiles and applications.
3. Salary amounts must be nonnegative; minimum salary cannot exceed maximum salary.
4. Vacancies are created as drafts before publication; historical advertisements cannot be used as live vacancies.
5. Closing dates must be valid, and applications are allowed only for eligible open vacancies.
6. A candidate cannot submit duplicate applications to the same job and must have a candidate profile.
7. Screening scores must remain between 0 and 100; qualifying applications are automatically shortlisted.
8. Application decisions follow permitted status transitions. Withdrawn applications cannot be accepted by an employer.
9. Administrators cannot deactivate their own accounts.
10. Password provisioning is restricted to the trusted database owner; passwords must meet length requirements and are stored as salted PBKDF2-HMAC-SHA256 hashes with 600,000 iterations.

The database enforces these rules through PL/SQL, constraints and triggers. Custom application errors are communicated to the website. Mutating recruitment operations are committed by the backend after success and rolled back on failure.

### Automatic CV screening

| Criterion | Maximum points |
|---|---:|
| Matching required skills | 60 |
| Required education | 20 |
| Required experience | 20 |
| **Total** | **100** |

Scores of 70 or higher qualify for automatic shortlisting; lower scores remain pending for review. The screening reason records the breakdown. The historical synthetic screening snapshot contained 126 shortlisted and 352 pending applications.

The website can import a text-based PDF CV, extract readable text, detect supported education and experience information, and match skills against the Oracle catalogue. The candidate reviews or corrects these values before saving. Oracle stores the extracted text and structured profile, not the original PDF. Scanned image-only CVs require manual input or conversion to readable text.

## 8. Triggers and audit history

| Event-driven trigger | Purpose |
|---|---|
| TRG_AUTO_SCREENING | Validates and calculates screening before application insertion. |
| TRG_APPLICATION_NOTIFY | Generates notifications on application events. |
| TRG_JOB_PUBLISH_NOTIFY | Generates matching vacancy notifications when a vacancy is published. |
| TRG_PREDICTION_ALERT | Generates alerts for selected forecasts meeting the configured threshold conditions. |

Additional audit triggers track jobs, applications, user status, candidate profiles, job skills and candidate skills. Audit records identify the actor when available, database user, affected table and key, action, old/new values and time. Audit triggers are separate from the four operational triggers listed above.

## 9. Analytics and findings

The notebook is available at [RwandaHire_Analytics.ipynb](notebook/RwandaHire_Analytics.ipynb). It uses a recorded Oracle results snapshot by default and provides an optional restricted Oracle refresh. The notebook and the six exported charts document the analysis.

### Finding 1 – SQL and Python lead historical technical skill demand

Among 668,704 historical data job postings with skill information, SQL was mentioned in 384,849 (57.55%) and Python in 380,909 (56.96%). Postings can mention multiple skills; demand shares do not sum to 100%.

![Historical technical skill demand](notebook/RwandaHire_Charts/01_top_skills.png)

### Finding 2 – Rwanda labour indicators improved between the two survey years

| Indicator | 2023 | 2025 |
|---|---:|---:|
| Unemployment rate | 17.24% | 12.41% |
| Labour force participation | 59.26% | 63.80% |
| Employment-to-population ratio | 49.04% | 55.88% |

The calculated unemployment rate decreased by 4.83 percentage points between the imported survey snapshots. These results relate to Rwanda, unlike the international job advertisement analysis.

![Rwanda labour force indicators](notebook/RwandaHire_Charts/03_rwanda_labour.png)

### Finding 3 – Screening and skills gaps

In the initial synthetic screening dataset, 126 out of 478 applications were shortlisted (26.36%). SQL had 157 unmatched required-skill instances, followed by Power BI (140) and Excel (132), illustrating how the system can identify candidate training needs. These are synthetic recruitment findings, not national estimates.

![Synthetic screening outcomes](notebook/RwandaHire_Charts/04_screening_outcomes.png)

Additional charts: [Monthly skill trends](notebook/RwandaHire_Charts/02_monthly_skill_trends.png), [Candidate skill gaps](notebook/RwandaHire_Charts/05_candidate_skill_gaps.png), [Forecast comparison](notebook/RwandaHire_Charts/06_prediction_mae.png).

## 10. Prediction and comparison

The forecasting implementation compares a three-month moving average with linear regression using historical monthly technical skill shares. A rolling-origin evaluation over October–December 2023 measures mean absolute error (MAE). The method with the lower test MAE is selected for each skill. The forecast period is **January 2024**, making this a historical forecasting demonstration rather than a current labour market prediction.

| Skill | Moving average MAE (percentage points) | Linear regression MAE (percentage points) | Selected method | Selected forecast |
|---|---:|---:|---|---:|
| Excel | 0.5711 | 0.5823 | Moving average | 18.46% |
| Python | 0.8499 | 0.7757 | Linear regression | 56.38% |
| SQL | 0.9309 | 1.0973 | Moving average | 55.82% |

Predictions are stored in `SKILL_PREDICTIONS`, exposed through the selected prediction view, displayed in the website reports and used by the prediction alert trigger.

![Prediction model comparison](notebook/RwandaHire_Charts/06_prediction_mae.png)

## 11. RwandaHire AI assistant

The local Ollama model interprets supported natural-language questions. The Node.js assistant maps supported intents to predefined, parameterised SELECT statements against approved aggregate views. It formats retrieved results into plain-language answers. It does not execute arbitrary model-generated SQL, and the AI database account has no direct write permission on recruitment tables.

Example questions:

- What was the unemployment rate in Rwanda in 2025?
- What are the five most demanded technical skills?
- How many raw records were processed?
- How many applications were shortlisted?
- What is the predicted demand for Python in January 2024?
- What was the unemployment rate in Rwanda in 2010? (Unavailable data test.)

Unsupported questions return a no-answer message. The assistant uses aggregate views and cannot provide private passwords or modify recruitment records. Natural-language interpretation may be imperfect; the underlying SQL views remain the authoritative source.

## 12. Project structure

This README belongs in `finalproject/` within the student branch.

```text
finalproject/
├── README.md
├── sql/                       # Numbered schema, cleaning, logic and verification scripts
│   ├── 05_security_pkg.sql
│   └── 12_website_access.sql  # Website read procedures and grants
├── loader/                    # Data loading utilities
├── ai/
│   └── assistant.cjs          # Local AI interpretation and approved queries
├── notebook/
│   ├── RwandaHire_Analytics.ipynb
│   └── RwandaHire_Charts/      # Six exported PNG charts
├── website/
│   ├── .figma/make/site.json
│   ├── package.json
│   ├── package-lock.json
│   ├── vite.config.ts
│   ├── src/
│   │   ├── LivePortal.tsx
│   │   ├── SkillPicker.tsx
│   │   ├── cvAutofill.ts
│   │   └── components/AiChat.tsx
│   └── server/
│       ├── recruitment-server.cjs
│       └── ai-server.cjs
├── screenshots/               # Development and website screenshots
└── report/                    # Final PDF report
```

## 13. Setup and execution

### A. Database preparation

1. Install and start Oracle Database 21c XE. The local connection used by the project is `localhost:1521/XEPDB1`.
2. Use the numbered SQL scripts and loader utilities in dependency order. Create the schema owner `RWANDAHIRE` in XEPDB1 and grant the required schema privileges, tablespace quota and direct `EXECUTE` on `SYS.DBMS_CRYPTO` using an authorised administrative connection.
3. Create staging and main tables, obtain the source datasets listed above, and use the loading utilities with the expected raw CSV files. Complete the cleaning and reconciliation before running recruitment tests or analytics.
4. Install security, screening, recruitment, triggers, reporting, prediction and restricted-access objects in their numbered order. Create the restricted `RWANDAHIRE_APP` and `RWANDAHIRE_AI` accounts as directed in the access scripts. Do not grant either account unrestricted table access.
5. Run `sql/12_website_access.sql` as `RWANDAHIRE` after the earlier objects are installed. Verify that both the `WEBSITE_PKG` specification and body are `VALID`.
6. Provision demonstration login passwords using `SECURITY_PKG.SET_PASSWORD` as the owner. Commit password provisioning locally. Do not place actual passwords in source files.

Useful verification queries (run as the owner):

```sql
select object_name,object_type,status from user_objects where status='INVALID';
select object_name,object_type,status from user_objects where object_name='WEBSITE_PKG';
select data_source,role_code,count(*) from users group by data_source,role_code;
select user_id,email,role_code from users where user_id in ('SYN:SU231','SYN:SU201','SYN:SU001');
```

Raw source datasets must be downloaded or supplied locally if they are not bundled in the repository. Review the actual loader configuration for filenames and expected paths. Installation from an empty database has not been independently rerun as part of this README preparation.

### B. Install the website and AI dependencies

From the `finalproject` directory, using Git Bash:

```bash
cd ai
npm install
# If node-oracledb is not already declared/installed:
npm install oracledb
cd ../website
npm ci
```

Use a compatible recent Node.js version; the development environment used Node.js 24. Install Ollama locally and obtain the configured model:

```bash
ollama pull qwen2.5:3b
```

Ensure Ollama is running on its local service port before using the AI assistant. The recruitment backend also uses the Oracle driver installed under `ai/node_modules`.

### C. Start the three local services

Open three terminals. Start each command from `finalproject/website`.

**Terminal 1 – AI API (PowerShell)**

```powershell
$secure = Read-Host "Enter RwandaHire AI database password" -AsSecureString
$env:RWANDAHIRE_AI_PASSWORD = [System.Net.NetworkCredential]::new("", $secure).Password
node server/ai-server.cjs
```

**Terminal 2 – recruitment API (PowerShell)**

```powershell
$secure = Read-Host "Enter RwandaHire APP database password" -AsSecureString
$env:RWANDAHIRE_APP_PASSWORD = [System.Net.NetworkCredential]::new("", $secure).Password
node server/recruitment-server.cjs
```

**Terminal 3 – website (Git Bash or PowerShell)**

```bash
npm run dev -- --host 127.0.0.1
```

Open **http://127.0.0.1:8443/** in a browser. Keep both API terminals and the website terminal running. The API services bind to localhost on ports 3001 and 3002. The Vite development proxy routes API requests to them. This is a local demonstration environment, not a production internet deployment.

### D. Demo accounts

| Role | Email |
|---|---|
| Administrator | `demo231@example.invalid` |
| Employer | `demo201@example.invalid` |
| Job seeker | `demo1@example.invalid` |

Use the locally provisioned password for each account. The database account passwords used to start the APIs are different from the website user's login password. Restarting the recruitment API invalidates its in-memory sessions, so sign in again if required.

### E. Run the notebook

Install Python, Jupyter, pandas and matplotlib. Install the Python `oracledb` package if using live database refresh.

```bash
python -m pip install jupyter pandas matplotlib oracledb
cd notebook
jupyter notebook RwandaHire_Analytics.ipynb
```

Run all cells with `LIVE_ORACLE = False` for the recorded snapshot. For optional refresh, set `LIVE_ORACLE = True` and enter the restricted AI database password when prompted. The notebook explains which comparison and coverage values remain from the recorded snapshot.

## 14. Testing and demonstration evidence

The following tests describe completed development evidence and recommended final demonstration checks. Report screenshots should show actual results, not illustrative mockups.

| Test | Evidence / expected behaviour |
|---|---|
| Data cleaning | Consolidated import reconciliation; rejected records have reasons. |
| Authentication | Security package tests for valid login, wrong password, wrong role, inactive account and unauthenticated access. |
| Website login | Administrator, employer and job seeker dashboards were opened using demo accounts. |
| Vacancy workflow | Create and publish a vacancy; the published vacancy appears to a candidate. |
| Screening and withdrawal | Live Java Programming Lecturer application scored 80/100 (skills 60, education 0, experience 20), then was withdrawn. |
| Skills and CV | Select catalogue skills, upload a readable PDF and review auto-filled fields. |
| Reports | Historical skill demand displayed using actual Oracle analytical results; forecast and other tabs available. |
| AI | Supported questions return database-derived answers; unavailable information returns a no-answer message. |
| Additional checks | Invalid salary, duplicate application, employer ownership, permitted review transitions, notification generation and administrator self-deactivation protection. |

### Database, PL/SQL and AI evidence

The following selected screenshots document the development and validation stages. The original figure numbers and filenames are retained. Additional development evidence is available in the [screenshots folder](screenshots/).

**Figure 2 — Database table creation.**

![Database table creation](screenshots/Figure%202-Successfully%20created%20database%20tables.png)

**Figure 3 — Database constraint verification.**

![Database constraint verification](screenshots/Figure%203-Constraint%20verification%20results.png)

**Figure 8 — Raw data import verification.**

![Raw data import verification](screenshots/Figure%208-Verification%20of%201%2C539%2C406%20raw%20records.png)

**Figure 19 — Combined cleaning report and reconciliation.**

![Combined cleaning report and reconciliation](screenshots/Figure%2019%20%E2%80%94%20Combined%20cleaning%20report%20and%20reconciliation.png)

**Figure 22 — Main rejection reasons.**

![Main rejection reasons](screenshots/Figure%2022%20%E2%80%94%20Main%20rejection%20reasons.png)

**Figure 24 — Authentication and role-based access control validation.**

![Authentication and role-based access control validation](screenshots/Figure%2024%20%E2%80%94%20Authentication%20and%20role-based%20access%20control%20validation..png)

**Figure 25 — Recruitment business rule test results.**

![Recruitment business rule test results](screenshots/Figure%2025-%20all%20ten%20recruitment%20business%20rule%20tests%20passed.png)

**Figure 26 — Automatic CV screening results.**

![Automatic CV screening results](screenshots/Figure%2026%20%E2%80%94%20Automatic%20CV%20screening%20results.png)

**Figure 28 — Automatic trigger validation and audit history.**

![Automatic trigger validation and audit history](screenshots/Figure%2028%20%E2%80%94%20Automatic%20trigger%20validation%20and%20audit%20history.png)

**Figure 32 — Natural-language AI questions and database answers.**

![Natural-language AI questions and database answers](screenshots/Figure%2032%20%E2%80%94%20Natural-language%20AI%20questions%20and%20successful%20database%20answers..png)

### Website screenshots

The following screenshots show the working Oracle-connected website during live testing on 10 December 2026. They were captured before the final skill-selector, PDF auto-fill and graphical reports update, so they document the core recruitment workflow rather than every later interface feature.

**1. Administrator dashboard** — synthetic user accounts retrieved from Oracle with their roles and account statuses.

![Administrator dashboard showing Oracle user records](screenshots/01_administration.png)

**2. Employer dashboard** — vacancy creation form and existing company vacancies.

![Employer vacancy management](screenshots/02_employer_vacancies.png)

**3. Job seeker dashboard** — 97 available vacancies, including the newly published Java Programming Lecturer demonstration vacancy.

![Job seeker dashboard and published vacancy](screenshots/03_jobseeker_vacancies.png)

**4. Application screening and withdrawal** — the new application received 80/100 (60 for skills, 0 for education and 20 for experience) and was subsequently withdrawn by the candidate.

![Automatic screening and withdrawn application](screenshots/04_screening_withdrawal.png)

**5. Historical skill demand report** — Oracle results for the most demanded technical skills in the historical dataset.

![Historical technical skill demand report in the website](screenshots/05_skill_demand_report.png)

The analytical charts in Sections 9 and 10 provide additional visual evidence. Selected SQL Developer evidence is embedded above; other captured evidence remains in `screenshots/`. The short PDF report in `report/` should use selected figures to support its explanation. A separate three-minute demonstration video accompanies the submission according to the previously specified course requirements.

## 15. Scope and limitations

- The system uses real public historical advertisements and survey records for analysis; synthetic data demonstrates operational recruitment.
- Historical forecasts are not present-day predictions.
- PDF extraction requires readable text and human review; scanned images are not OCR-processed.
- The original PDF is not stored permanently by the website. Extracted CV text and selected skills are stored in Oracle.
- Public sign-up, interview scheduling and external deployment are not included. Demonstration accounts are provisioned by the database owner.
- Some original prototype components remain in the source tree; the active interface uses `LivePortal.tsx` and the Oracle APIs rather than the prototype local-storage recruitment data.
- No passwords, private CVs, environment secrets or installed dependency directories should be committed to GitHub.

## 16. Author

**Muyango Hirwa Herve – 29276**  
Faculty of Information Technology, AUCA  
INSY 8311 – Database Development with PL/SQL
