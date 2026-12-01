# Step 9 – The website (Streamlit): run and validate

## How it is built

```
Browser  ->  Streamlit (app/app.py)  ->  LFS_APP (EXECUTE packages only)  ->  PL/SQL packages  ->  tables
                     \-> Ask the system -> ai/ask.py -> LFS_AI (SELECT 9 views only)
```

- The website never reads a table: every page calls a package, and the package checks the
  user's role first (`sec_pkg.authorize`). A refused action shows the database's own message.
- The menu is built from the role's permissions (`web_pkg.my_actions`): a page you do not see
  is not allowed for your role.
- After a change (rule, data load, forecast) the cached numbers are cleared, so every page shows
  the new values at once.

## Pages

| Page | Who | Package |
|---|---|---|
| Login | all | `sec_pkg.login` (5 wrong passwords -> locked by trigger 4) |
| Dashboard (Q1-Q5, year slider) | Admin, Analyst | `analysis_pkg.get_view` |
| Forecast (Q6) + run | all view; Analyst runs | `forecast_pkg` |
| Ask the system | Analyst, Officer | `sec_pkg.authorize('AI_ASK')` + `ai/ask.py` |
| Reports: write, submit, review | Analyst writes, Admin reviews, Officer sees approved | `report_pkg` |
| Alerts + acknowledge | all view; Admin, Analyst acknowledge | `alert_pkg` |
| Data loading: load report, rejects, original rows, load a year live | Admin, Analyst (load: Admin) | `analysis_pkg`, `web_pkg.raw_sample`, `admin_pkg.load_year` |
| Business rules (live change) | Admin | `web_pkg.list_parameters`, `admin_pkg.set_parameter` |
| Users | Admin | `web_pkg.list_users`, `admin_pkg.create_user / set_user_active` |
| History (who did what, when) | Admin | `web_pkg.list_audit` |

Menus: admin 8 pages, analyst1 6 pages, officer1 4 pages.

## Run

1. SQL Developer, **XE_LFS_OWNER**, F5 on `sql/22_web_pkg.sql`
   -> `WEB_PKG` VALID; LFS_APP may EXECUTE 7 packages (ADMIN_PKG, ALERT_PKG, ANALYSIS_PKG,
   FORECAST_PKG, REPORT_PKG, SEC_PKG, WEB_PKG) and nothing else.
2. PowerShell, in `project`:
   ```
   pip install streamlit
   python app/check_app_account.py
   streamlit run app/app.py
   ```
   `check_app_account.py`: 8 lines `OK` (package call allowed; direct table access and wrong roles refused).
   The website opens at http://localhost:8501 (Ollama and Oracle must be running).

## Demo script (5 minutes)

1. Log in as **officer1**: only 4 pages. Ask "Which district had the highest youth unemployment in 2025?"
2. Log in as **analyst1**: Dashboard (move the year slider), Forecast -> Run the forecast again,
   Reports -> write a report and submit it.
3. Log in as **admin**: Reports -> approve it (an analyst cannot approve their own report).
   Business rules -> YOUTH_MAX_AGE 30 -> 35: about 51,600 respondents recalculated, youth rate changes;
   put it back to 30. Data loading -> original rows, then "Load and clean 2025 now".
   History -> every action above with user and time.
4. Log out, type a wrong password 5 times for analyst1 -> account locked; admin -> Users -> reactivate.
