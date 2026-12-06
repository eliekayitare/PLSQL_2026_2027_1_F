# FitClub Kigali — Multi-Branch Fitness Club & Class Booking System
**Course:** INSY 8311 — Database Development with PL/SQL (AUCA)  
**Student:** Uwineza Narada Alice (ID: `29591`)  
**Database:** Oracle Database 21c Express Edition (`XEPDB1` / `LECTURER` Schema)  
**Interface:** Option A (Streamlit Web App) & Option B (PL/SQL `DBMS_OUTPUT` Package)

---

## 1. Project Overview
FitClub Kigali operates three studio branches (**Kimihurura Performance Lab**, **Remera Arena Studio**, and **Kigali Heights FitClub**) offering Strength, HIIT, Yoga, and Cycling classes. All operational rules, security gates, credit checks, capacity limits, and audit logs are enforced inside **Oracle PL/SQL triggers and packages**, supported by an idempotent ETL pipeline (`10,410+` records), read-only analytical/AI views, a Streamlit web frontend (`app/`), and a Scikit-Learn predictive modeling notebook (`notebooks/`).

## 2. Repository Structure
* `app/` — Option A Streamlit web application (`streamlit_app.py`, `requirements.txt`)
* `data/` — Fitness class dataset (`fitness_class_2212.csv`) scaled to 10,410+ rows
* `notebooks/` — Executed Jupyter Notebook (`fitclub_analytics_and_ml.ipynb`) with charts, 3 findings, and 2-method ML comparison
* `screenshots/` — Analytical and ML comparison PNG charts
* `sql/` — Numbered scripts (`01_schema/`, `02_etl/`, `03_logic/`, `04_analytics/`, `05_security/`)
* `FitClub_Kigali_Final_Report_29591.pdf` — Formal summary report with embedded charts

## 3. Enforced Business Rules (Oracle PL/SQL)
1. **Active Account & Role Gate (`ORA-20001`):** Blocks inactive or suspended users from booking or marking attendance.
2. **Minimum Lead-Time Check (`ORA-20002`):** Rejects negative lead times (`DAYS_BEFORE < 0`).
3. **Credit Balance Enforcement (`ORA-20003`):** Verifies `CREDIT_BALANCE >= CREDIT_COST` and deducts credits atomically.
4. **Hard Studio Capacity Limit (`ORA-20004`):** Prevents overbooking when `BOOKED_COUNT >= MAX_CAPACITY`.
5. **Duplicate Booking Guard (`ORA-20005`):** Prevents double-booking the same session.
6. **Automated Reliability & Audit Trail:** Updates `RELIABILITY_SCORE` and logs `BEFORE`/`AFTER` changes to `SYSTEM_AUDIT_LOG`.

## 4. Visual Charts & Three Data Findings
![Branch and Category Performance](screenshots/chart1_branch_category_performance.png)
![Lead Time and Retention Segments](screenshots/chart2_leadtime_and_segments.png)

* **Finding 1 (Demand Concentration):** **Remera Arena Studio (HIIT)** leads demand with **739 bookings** (`31.12%` attendance), while **Kimihurura Performance Lab (Cycling)** has the lowest attendance rate (`28.68%`).
* **Finding 2 (Lead-Time Decay):** Bookings made **8+ days ahead** show a **69.66% no-show rate** vs. **69.14%** for **0–2 days ahead**, justifying automated 24-hour reminder alerts.
* **Finding 3 (Retention Segmentation):** **6.7% of members** fall into `AT_RISK` (`RELIABILITY_SCORE < 60`), validating automated PL/SQL credit-hold and waitlist policies.

## 5. Two-Method No-Show Prediction Comparison
![Model Comparison](screenshots/chart3_model_comparison.png)
* **Method 1 (Logistic Regression):** Interpretable linear baseline on standardized numeric features and one-hot encoded schedule attributes.
* **Method 2 (Random Forest Classifier):** Non-linear 150-tree ensemble capturing feature interactions across `RELIABILITY_SCORE`, `WEIGHT_KG_IMPUTED`, `DAYS_BEFORE`, and `MONTHS_AS_MEMBER` to trigger `HIGH_RISK` ($\ge 0.60$) booking warnings.

## 6. How to Run
1. Run SQL scripts `01_schema` through `05_security` in Oracle SQL Developer (`LECTURER` / `XEPDB1`).
2. Launch Option A Web App: `python -m streamlit run app/streamlit_app.py` (`http://localhost:8501`).
3. Or run Option B in SQL Developer: `EXEC pkg_gym_analytics.run_option_c_demo;`
