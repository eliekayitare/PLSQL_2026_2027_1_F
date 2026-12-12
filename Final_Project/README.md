# FitClub Kigali — Class Capacity, Attendance & Retention Management System

**Course:** INSY 8311 — Database Development with PL/SQL  
**Student:** Narada Uwineza (`29591`)  
**Schema:** `FITCLUB_29591` (Oracle Database 21c Express Edition — `XEPDB1`)  
**Interface Option:** Option A — Python Streamlit Web Portal (`app/streamlit_app.py`)  

---

## 1. Problem Overview
FitClub Kigali operates four fitness branches across Kigali (**Kimihurura Performance Lab**, **Remera Arena Studio**, **Kigali Heights FitClub**, and **Nyarutarama Wellness Hub**). Managing class bookings across 70 weekly sessions requires strict enforcement of room capacities, membership credit balances, booking lead-time windows, role-based staff/member permissions, automated no-show alerts, and tamper-evident audit logging.

All business rules, security gates, ETL batch transformations, triggers, and analytical queries are enforced directly inside **Oracle PL/SQL (`FITCLUB_29591`)**, while Streamlit acts strictly as a thin user interface.

---

## 2. Database Design (15 Normalized Tables)
The `FITCLUB_29591` relational schema comprises **15 tables** linked via primary keys, foreign keys, unique constraints, and check constraints:

* **Core Operational Entities (8):** `CLUB_BRANCHES`, `MEMBERSHIP_PLANS`, `CLASS_TYPES`, `SYSTEM_USERS`, `MEMBERS`, `TRAINERS`, `CLASS_SCHEDULES`, `CLASS_BOOKINGS`
* **Automated Alerts (2):** `ATTENDANCE_ALERTS`, `EQUIPMENT_ALERTS`
* **Audit & Change History (2):** `BOOKING_AUDIT_LOG`, `AUDIT_LOGS`
* **ETL Staging & Rejection Tracking (3):** `LOAD_RUNS`, `GYM_BOOKINGS_STG`, `LOAD_REJECTS`

### Entity-Relationship Diagram (`Relational_1`)

#### Core Bookings & Schedules
![ERD Core Bookings](screenshots/screenshot_01a_erd_core_bookings.png)

#### System Users & Relationships
![ERD System Users](screenshots/screenshot_01b_erd_system_users.png)

#### Alerts, Audit Logs & ETL Pipeline Tables
![ERD Alerts, Audit Logs and ETL](screenshots/screenshot_01c_erd_alerts_audit_etl.png)

---

## 3. ETL Data Pipeline & Data Cleaning
Raw booking records are staged in `GYM_BOOKINGS_STG` and processed into `CLASS_BOOKINGS` using PL/SQL `BULK COLLECT` and `FORALL` batch operations:
* **Total Records Processed:** `10,409` bookings loaded cleanly
* **Rejected Records:** `13` malformed/invalid rows quarantined in `LOAD_REJECTS` with explicit rejection reasons
* **Batch Metadata:** Logged in `LOAD_RUNS` (`STARTED_AT`, `FINISHED_AT`, `TOTAL_READ`, `TOTAL_LOADED`, `TOTAL_REJECTED`, `STATUS`)
* **Seeded Schedules:** `70` weekly class sessions across 4 branches and multiple fitness categories (`Strength`, `HIIT`, `Cycling`, etc.)

---

## 4. PL/SQL Architecture & Business Rules

| Database Object | Responsibility |
| :--- | :--- |
| `PKG_GYM_SECURITY` | Verifies active account status (`IS_ACTIVE = 'Y'`) and role permissions (`MANAGER`, `TRAINER`, `MEMBER`) on every operation, blocking unauthorized or inactive calls from both Streamlit and SQL Developer. |
| `PKG_GYM_OPERATIONS` | Implements `book_class` (enforces capacity limit `ORA-20004`, prevents duplicate active bookings `ORA-20006`, checks booking windows, deducts credits) and `mark_attendance` (records attendance/no-shows and updates member streaks). |
| `PKG_GYM_ANALYTICS` | Implements `predict_no_show_risk` (PL/SQL predictive risk scoring) and `ask_system_question` (grounded read-only natural-language BI queries). |
| **Database Triggers** | Automatically update `BOOKED_COUNT`, deduct/refund credits, maintain reliability scores/streaks, fire `ATTENDANCE_ALERTS` / `EQUIPMENT_ALERTS`, and write immutable audit trails to `BOOKING_AUDIT_LOG` and `AUDIT_LOGS`. |
| **Read-Only BI Views** | Views such as `VW_AI_DAILY_EXECUTIVE_BRIEF` supply real-time branch utilization, category demand, and retention metrics without exposing base tables to modification. |

---

## 5. Web Portal Features & Live UI Screenshots (`app/streamlit_app.py`)
1. **Sidebar — Oracle Connection & PL/SQL Role Gate:** Connects to `FITCLUB_29591` on `XEPDB1` and lets evaluators switch the acting user (`mgr_claire`, `trn_jean`–`trn_david`, `member_1`, `mem_inactive`) to verify live PL/SQL access control.
2. **Tab 1 — Book a Class (Member):** Displays live schedule availability and invokes `pkg_gym_operations.book_class`, surfacing custom PL/SQL rule blocks (`ORA-20004`, `ORA-20006`) clearly in the UI.
![Tab 1 Class Booking and PL/SQL Rule Enforcement](screenshots/test_tab1_proof.png)

3. **Tab 2 — Mark Attendance (Trainer):** Allows `TRAINER` and `MANAGER` accounts to invoke `pkg_gym_operations.mark_attendance` (`1 — ATTENDED` or `0 — LATE_NO_SHOW`) while blocking `MEMBER` and inactive roles.
![Tab 2 Trainer Attendance Recording](screenshots/test_tab2_proof.png)

4. **Tab 3 — Live Analytics & Audit Log:** Displays `VW_AI_DAILY_EXECUTIVE_BRIEF`, branch/category utilization, member retention segments, and the live `BOOKING_AUDIT_LOG` trigger trail.
![Tab 3 Live Analytics Overview](screenshots/Screenshot%202026-12-12%20110700.png)
![Live Booking Audit Log](screenshots/LIVE_BOOKING_AUDIT_LOG.png)

5. **Tab 4 — Grounded AI Q&A & Risk Predictor:** Runs `pkg_gym_analytics.predict_no_show_risk` and `pkg_gym_analytics.ask_system_question` strictly against verified read-only views.
![Tab 4 Grounded AI Q&A and Risk Predictor](screenshots/Screenshot%202026-12-12%20111032.png)

---

## 6. Analytics, Machine Learning & Key Findings
The Jupyter notebook (`notebooks/fitclub_analytics_and_ml.ipynb`) and final report (`FitClub_Kigali_Final_Report_29591.pdf`) evaluate branch utilization, attendance patterns, and comparative no-show prediction models:

#### Branch & Category Performance
![Branch and Category Performance](screenshots/chart1_branch_category_performance.png)

#### Lead Time & Member Segments
![Lead Time and Segments](screenshots/chart2_leadtime_and_segments.png)

#### Predictive Model Comparison
![Model Comparison](screenshots/chart3_model_comparison.png)

* **Lead-Time & No-Show Correlation:** Bookings made with longer advance lead times (`DAYS_BEFORE`) exhibit higher late no-show risk unless reinforced by attendance streak incentives.
* **Peak Branch & Category Demand:** Strength and HIIT sessions during morning (`AM`) and evening (`PM`) slots at Remera Arena Studio and Kimihurura Performance Lab drive peak capacity utilization.
* **Reliability Segmentation:** Members with higher consecutive attendance streaks maintain significantly stronger retention and lower credit waste than members with repeated `LATE_NO_SHOW` alerts.

---

## 7. How to Run Locally

### Prerequisites
* Oracle Database 21c Express Edition (`XEPDB1`) with schema `FITCLUB_29591` deployed
* Python 3.10+ with `oracledb`, `streamlit`, `pandas`, `matplotlib`, and `seaborn`

### Launch the Web Application
```bash
cd Final_Project
python -m streamlit run app/streamlit_app.py
eof
