MoMo-Guard: Real-Time Mobile Money Fraud & Anomaly Detection System

Student: Guy Nkubana (`29056`)  
Course: Database Programming with PL/SQL (Final Project)  
Environment: Oracle Database (`XEPDB1` / `momo_guard` schema), Oracle SQL Developer, Python 3.12 (`oracledb`, `pandas`, `scikit-learn`, `matplotlib`)

---

1. Project Overview
MoMo-Guard is an automated, database-centric mobile money fraud detection and compliance governance platform modeled on East African mobile money operations. Using real PaySim financial transaction data, the system enforces real-time transaction guardrails inside Oracle Database via compound triggers, role-based PL/SQL packages, immutable audit logging, window-function analytics, Random Forest spike forecasting, and a read-only natural-language AI query assistant.

---

2. Repository Structure
```text
PLSQL_2026_2027_1_F/
├── data/                           # Local PaySim CSV staging directory (excluded via .gitignore)
├── docs/                           # Project proposal, ERD, and final PDF report
├── python/
│   ├── load_staging.py             # Loads 200,000+ PaySim rows + dirty test cases into STG_PAYSIM_RAW
│   ├── forecast_fraud_spikes.py    # Trains Random Forest model & writes 12-hr forecasts to FRAUD_FORECASTS
│   └── ai_fraud_assistant.py       # Read-only NL-to-SQL assistant restricted to VW_* analytical views
├── screenshots/                    # Execution proofs & fraud_spike_forecast.png chart
├── sql/
│   ├── 01_schema_ddl.sql           # 13 normalized tables, constraints, indexes, and seed data
│   ├── 02_etl_cleaning.sql         # BULK COLLECT & FORALL ETL validation, quarantine & normalization
│   ├── 03_triggers_audit.sql       # Compound fraud trigger, forecast spike trigger & immutable audit log
│   ├── 04_packages_rbac.sql        # RBAC security package, dynamic risk scoring & operational procedures
│   ├── 05_analytics_views.sql      # 6 analytical views using LAG, RANK, DENSE_RANK & RATIO_TO_REPORT
│   └── 06_master_verification_demo.sql # End-to-end live defense & verification script
└── README.md