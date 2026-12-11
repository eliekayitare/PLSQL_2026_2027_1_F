# Rwanda National Health Facility and Medical Supply Tracking System (RHF-MSTS)

**INSY 8311   Database Development with PL/SQL · Final Project (2026–2027)**  
- **Names:** Niyokwizigirwa Carmel | ID:29559 
- **Database:** Oracle Database 21c Express Edition (`localhost:1521/XEPDB1`, schema `RHF_MSTS_ADMIN`)  
- **Interface:** Option A  Streamlit Web Application (`Final_Project/Phase6/app/streamlit_app.py`) + Jupyter Analytics & Read-Only AI (`Final_Project/Phase5/RHF_MSTS_Analytics_Forecast_AI.ipynb`)  
- **Branch:** 29559_Carmel_Niyokwizigirwa_Finalproject

---

## 1. The Problem & Users

Public health facilities across Rwanda's **5 provinces** and **30 districts** manage high daily outpatient triage volumes alongside essential medicine inventory. Fragmented records create three operational risks:
1. **Clinical Triage & Integrity Gaps:** Unvalidated vital signs, duplicate visits at the same facility/timestamp, and post-finalization edits to clinical diagnoses.
2. **Preventable Medicine Stockouts:** Dispensing above available stock, delayed reorder alerts, and unapproved stock requisitions.
3. **Limited Rural Access Visibility:** Lack of unified analytics combining real facility locations (`1,216` validated Rwandan health facilities) with 60-minute hospital travel-time coverage and monthly medicine demand forecasts.

### Database Accounts 

| Oracle Account | Role in System | Privileges |
|---|---|---|
| `RHF_MSTS_ADMIN` | Schema owner & application backend | Owns all 15 tables, sequences, 4 packages, 10 triggers, and 6 analytical views |
| `RHF_AI_READONLY` | Read-only AI assistant | `CREATE SESSION` + `SELECT` **only** on the 6 `VW_*` analytical views (zero table access, zero DML/DDL) |

### Application Roles & Demo Users (`SYSTEM_ROLES` and `SYSTEM_USERS`)

| Username | Role (`ROLE_CODE`) | Status | What They Can Do |
|---|---|---|---|
| `admin_carmel` | `SYSTEM_ADMIN` | `ACTIVE` | Manage users, thresholds in `PKG_CONSTANTS`, facility metadata, and full system oversight |
| `officer_aline` | `HEALTH_OFFICER` | `ACTIVE` | Register patient consultations, record vital signs, and finalize visits (`OPEN` → `FINALIZED`) |
| `pharm_eric` | `PHARMACY_MANAGER` | `ACTIVE` | Dispense essential medicines and approve/reject facility stock requisitions |
| `officer_suspended` | `HEALTH_OFFICER` | `INACTIVE` | Deactivated test account used to prove **BR-01** (`PKG_SECURITY`) blocks inactive users |

---

## 2. The Data and ETL Cleaning Pipeline (Phase 2)

Built on **4 real Humanitarian Data Exchange (HDX) & HeiGIT Rwanda datasets** (`37,881` raw rows) staged via Python/SQL and processed in batches of `1,000` using `BULK COLLECT` and `FORALL ... SAVE EXCEPTIONS` (`Final_Project/Phase2/03_staging_and_etl.sql`):

| Dataset File | Raw Rows | Purpose |
|---|---|---|
| `rwanda.csv` | 1,359 | Health facility names, facility types, districts, and GPS coordinates |
| `RWA_hospitals_access_long.csv` | 2,592 | District-level 60-minute hospital travel-time accessibility metrics |
| `RWA_primary_healthcare_access_long.csv` | 2,580 | District-level 60-minute primary healthcare accessibility metrics |
| `health_indicators_rwa.csv` | 30,350 | National Rwandan health indicators and epidemiological baselines |

### How Data Problems Were Handled (`ETL_REJECTED_ROWS`)

Bad records are never silently dropped every rejected row is quarantined in `ETL_REJECTED_ROWS` with its source table and explicit rejection reason:

| Data Problem | Decision & Enforcement |
|---|---|
| Missing or blank facility names | Rejected and logged in `ETL_REJECTED_ROWS` |
| GPS coordinates outside Rwanda (`Lat NOT BETWEEN -2.9 AND -1.0` or `Lon NOT BETWEEN 28.8 AND 30.9`) | Rejected and logged in `ETL_REJECTED_ROWS` |
| Unmapped district names or inconsistent casing | Normalized via `UPPER(TRIM(...))`; unresolvable districts quarantined |
| Duplicate facility signatures | First valid record kept (`1,216` clean facilities loaded into `HEALTH_FACILITIES`); duplicates quarantined |

---

## 3. Database Design (Phase 1)

**15 Third Normal Form (3NF) tables** (`Final_Project/Phase1/02_schema_tables.sql`) plus staging/rejection tables, enforced with Primary Keys, Foreign Keys, `UNIQUE` constraints, `CHECK` constraints, and `NOT NULL` rules:

* **Geography & Facilities:** `PROVINCES` (5), `DISTRICTS` (30), `HEALTH_FACILITIES` (1,216)
* **Security & RBAC:** `SYSTEM_ROLES` (3), `SYSTEM_USERS`
* **Clinical Operations:** `PATIENTS`, `CONSULTATIONS`
* **Pharmacy & Supply Chain:** `MEDICINE_CATEGORIES`, `MEDICINES`, `FACILITY_INVENTORY`, `DISPENSATIONS`, `STOCK_REQUISITIONS`
* **Automation, Forecasting & Auditing:** `SYSTEM_ALERTS`, `DEMAND_PREDICTIONS`, `AUDIT_LOG` (plus `STG_*` and `ETL_REJECTED_ROWS`)

Entity-Relationship Diagram: [`Final_Project/ERDIAGRAM.png`](Final_Project/ERDIAGRAM.png)

---

## 4. Business Rules and PL/SQL Packages (Phase 3)

**Rules live in the database, not in the web interface.** Every transactional action flows through PL/SQL packages in `Final_Project/Phase3/04_packages_rules_rbac.sql`:

| Rule | Description | Enforced In | Oracle Error |
|---|---|---|---|
| **BR-01** | Only `ACTIVE` users with an authorized role may execute procedures; denied attempts are logged via `AUTONOMOUS_TRANSACTION` | `PKG_SECURITY.VERIFY_USER_ACCESS` | `ORA-20001` / `ORA-20002` |
| **BR-02** | Pharmacy dispensations cannot exceed `QUANTITY_ON_HAND` (row locked with `FOR UPDATE`) | `PKG_PHARMACY.DISPENSE_MEDICINE` | `ORA-20020` |
| **BR-03** | Vital signs (`Temp 34.0–43.0°C`, `Systolic BP 60–250`, `HR 30–220`) and patient age (`0–120`) must be clinically valid | `PKG_CLINICAL.CREATE_CONSULTATION` | `ORA-20010` |
| **BR-04** | Duplicate consultations for the same patient, facility, and timestamp are blocked | `PKG_CLINICAL.CREATE_CONSULTATION` | `ORA-20011` |
| **BR-05** | Once `CONSULTATION_STATUS = 'FINALIZED'`, diagnosis and clinical notes are immutable | `PKG_CLINICAL.FINALIZE_CONSULTATION` & trigger | `ORA-20012` |
| **BR-06** | Only `PHARMACY_MANAGER` or `SYSTEM_ADMIN` may approve stock requisitions (`HEALTH_OFFICER` blocked) | `PKG_PHARMACY.APPROVE_STOCK_REQUISITION` | `ORA-20021` |

### Packages Summary

| Package | Role / Purpose |
|---|---|
| `PKG_CONSTANTS` | Centralizes all clinical thresholds, vital-sign bounds, and alert cutoffs in one specification header |
| `PKG_SECURITY` | Validates active user status, checks role permissions, sets application user context, and logs security denials |
| `PKG_CLINICAL` | Registers consultations (`OPEN`), validates vitals/duplicates, and locks records on `FINALIZE_CONSULTATION` |
| `PKG_PHARMACY` | Deducts inventory atomically upon dispensation and processes stock requisition approvals/replenishments |

### Live Business-Rule Modification

All operational thresholds reside in **`PKG_CONSTANTS`** (`Final_Project/Phase3/04_packages_rules_rbac.sql`). Updating a constant (such as `c_max_temp_c` or `c_emergency_fever_c`) and recompiling `PKG_CONSTANTS` takes effect immediately across all packages, triggers, and the Streamlit UI without changing a single line of Python or application code.

---

## 5. Automated Triggers and Application-Level Auditing (Phase 4)

Defined in `Final_Project/Phase4/05_triggers_and_audit.sql`:

| Trigger | Event | Automated Action |
|---|---|---|
| `TRG_DISPENSATION_STOCK_ALERT` | `AFTER INSERT` on `DISPENSATIONS` | Inserts `LOW_STOCK` or `STOCK_OUT` alert into `SYSTEM_ALERTS` when inventory drops below `REORDER_THRESHOLD` |
| `TRG_BLOCK_FINALIZED_CONS_EDIT` | `BEFORE UPDATE` on `CONSULTATIONS` | Blocks any modification to `FINALIZED` consultations even from direct SQL (`ORA-20012`) |
| `TRG_EMERGENCY_SURGE_ALERT` | `AFTER INSERT` on `CONSULTATIONS` | Raises `CRITICAL` `EMERGENCY_SURGE` alert for emergency triage visits with high fever (`>= 39.5°C`) or excessive wait time |
| `TRG_PREDICTED_SHORTAGE_ALERT` | `AFTER INSERT/UPDATE` on `DEMAND_PREDICTIONS` | Raises `PREDICTED_SHORTAGE` alert when forecasted next-month demand exceeds `QUANTITY_ON_HAND` |
| `TRG_AUDIT_*` (6 triggers) | `AFTER INSERT/UPDATE/DELETE` | Writes `APP_USERNAME` (tracked via `PKG_SECURITY` context), `DB_USERNAME`, `TABLE_NAME`, `ACTION_TYPE`, `OLD_VALUES`, `NEW_VALUES`, and timestamp to `AUDIT_LOG` |

---

## 6. Analytical Views, Charts and Three Findings (Phase 5)

Notebook: `Final_Project/Phase5/RHF_MSTS_Analytics_Forecast_AI.ipynb` · SQL Views: `Final_Project/Phase5/06_views_and_ai_readonly.sql`

| Proposal Question | Analytical View |
|---|---|
| 1. How are health facilities and 60-minute hospital access distributed across provinces and districts? | `VW_FACILITY_COVERAGE_BY_DISTRICT` |
| 2. How do patient wait times and visit volumes vary by triage priority (`EMERGENCY`, `URGENT`, `ROUTINE`)? | `VW_CLINICAL_TRIAGE_PERFORMANCE` |
| 3. Which facilities have low-stock or out-of-stock essential medicines? | `VW_PHARMACY_STOCK_HEALTH` |
| 4. What are the monthly consumption volumes and RWF values by medicine category? | `VW_MONTHLY_MEDICINE_DEMAND` |
| 5. Which medicines face predicted shortages next month based on historical demand? | `VW_SHORTAGE_FORECAST_RISK` & `VW_SYSTEM_ALERTS_SUMMARY` |

### Key Analytical Findings
1. **Facility Distribution vs. Rural Hospital Access:** Out of `1,216` validated health facilities nationwide, health centers form the primary care backbone, while rural districts show measurably lower 60-minute hospital travel-time coverage than Kigali City—highlighting priority districts for mobile supply routing.
2. **Triage Wait-Time Bottlenecks:** `EMERGENCY` cases receive priority routing over `ROUTINE` visits, yet peak-hour facilities still trigger `EMERGENCY_SURGE` alerts when patient wait times or critical fever thresholds spike.
3. **Concentrated Stockout Risk in High-Turnover Essential Drugs:** First-line antimalarials and essential antibiotics account for the highest monthly dispensation velocity and drive the majority of `LOW_STOCK` and `PREDICTED_SHORTAGE` alerts.

---

## 7. Demand Forecasting (Phase 5)

Two forecasting methods are evaluated on monthly medicine dispensation series in `RHF_MSTS_Analytics_Forecast_AI.ipynb`:
1. **3-Month Moving Average (`MOVING_AVG_3M`)**
2. **Ordinary Least Squares Linear Regression (`OLS_LINEAR_TREND`)**

Both methods are compared using **Mean Absolute Error (MAE)** on held-out historical months. The winning model's next-month demand predictions are written back into Oracle (`DEMAND_PREDICTIONS`), automatically firing `TRG_PREDICTED_SHORTAGE_ALERT` wherever projected demand exceeds current `QUANTITY_ON_HAND`.

---

## 8. "Ask Your System" Read-Only AI Assistant (Phase 5 & Phase 6)

Implemented in both the Jupyter Notebook and **Tab 4** of the Streamlit web app (`Final_Project/Phase6/app/db.py` → `ask_system_readonly`):
* **Strict Database Isolation:** Connects exclusively as **`RHF_AI_READONLY`**, which has `SELECT` privileges **only** on the 6 `VW_*` analytical views.
* **SQL Guard & Transparency:** Every natural-language question is translated into a single `SELECT` query against `VW_*` views (blocking all DML/DDL keywords), displayed transparently in an expandable SQL viewer alongside the exact rows returned.
* **Zero Hallucination:** Out-of-scope questions (e.g., *"What was the weather rainfall in Kigali yesterday?"*) are safely refused with `"Data Unavailable / Out of Scope"` without fabricating numbers.

---

## 9. Integration Testing (`T1`–`T10`) and Streamlit Web App (Phase 6)

* **`Final_Project/Phase6/07_integration_test.sql`:** Executes and verifies all 10 end-to-end test cases (`T1` active consultation creation, `T2` `INACTIVE` user block, `T3` `HEALTH_OFFICER` requisition block, `T4` vital bounds rejection, `T5` duplicate visit rejection, `T6` `FINALIZED` immutability trigger, `T7` over-dispense block, `T8` `LOW_STOCK` alert trigger, `T9` `PHARMACY_MANAGER` approval + restock, and `T10` `USER_OBJECTS` `VALID` verification).
* **`Final_Project/Phase6/app/streamlit_app.py`:** 5-tab interactive web interface:
  1. **National Overview & Alerts:** Live KPIs (`1,216` facilities, consultations, low-stock lines, active alerts), provincial coverage, active alerts, and demand forecast risk table.
  2. **Clinical Consultations:** Live form invoking `PKG_CLINICAL.CREATE_CONSULTATION` and `FINALIZE_CONSULTATION`.
  3. **Pharmacy & Requisitions:** Live forms invoking `PKG_PHARMACY.DISPENSE_MEDICINE` and `APPROVE_STOCK_REQUISITION`.
  4. **Ask Your System (Read-Only AI):** Natural-language query interface backed by `RHF_AI_READONLY`.
  5. **Audit Trail & ETL Log:** Real-time view of `AUDIT_LOG` and `ETL_REJECTED_ROWS`.

---

## 10. What I Learned and Challenges Solved

### Key Takeaways
* **Database-First Security:** Enforcing RBAC and business rules inside PL/SQL packages and triggers guarantees data integrity regardless of whether a user connects via Streamlit, Python, or SQL Developer.
* **Separation of Duties:** Isolating `RHF_AI_READONLY` to read-only views prevents an AI assistant or reporting layer from ever mutating clinical or inventory tables.
* **Bulk ETL Discipline:** Using `BULK COLLECT LIMIT 1000` with `FORALL ... SAVE EXCEPTIONS` processes tens of thousands of messy public-health records while preserving full visibility into rejected rows.

### Technical Challenges & Resolutions

| Challenge | What Happened | How It Was Solved |
|---|---|---|
| SQL Developer `&` substitution prompts | Ampersands (`&`) inside SQL comments caused `Substitution cancelled` errors during script execution | Replaced `&` with `and` / `CHR(38)` across all SQL scripts |
| Application user tracking across pooled DB connections | All Streamlit sessions connect via `RHF_MSTS_ADMIN`, risking generic audit logs | Added `PKG_SECURITY` session context so every procedure passes `app_user` and `AUDIT_LOG` records the exact `APP_USERNAME` |
| Schema column alignment between Oracle & Streamlit | Early UI queries referenced assumed column names (`ROLE_NAME`, `NATIONAL_ID`) | Queried `USER_TAB_COLUMNS` directly and aligned `streamlit_app.py` to exact schema identifiers (`ROLE_CODE`, `NATIONAL_ID_CODE`, `CONSULTATION_STATUS`, `REQUISITION_STATUS`) |
| Messy real-world HDX facility coordinates | Raw CSV contained incomplete rows and out-of-bounds coordinates | Enforced Rwanda bounding-box validation in `03_staging_and_etl.sql` and quarantined invalid rows into `ETL_REJECTED_ROWS` |

---

## 11. How to Run Everything

### Step 1: Execute Oracle SQL Scripts in Order (`XEPDB1`)
1. Connect as `SYS` / `SYSTEM` and run `Final_Project/Phase1/01_create_users_and_pdb.sql`.
2. Connect as `RHF_MSTS_ADMIN` and run (`F5`):
   * `Final_Project/Phase1/02_schema_tables.sql`
   * `Final_Project/Phase2/03_staging_and_etl.sql`
   * `Final_Project/Phase3/04_packages_rules_rbac.sql`
   * `Final_Project/Phase4/05_triggers_and_audit.sql`
   * `Final_Project/Phase5/06_views_and_ai_readonly.sql`
   * `Final_Project/Phase6/07_integration_test.sql`

### Step 2: Run Python Analytics and Streamlit Web Interface (PowerShell)
```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r Requirements.txt
streamlit run Final_Project/Phase6/app/streamlit_app.py