MOMO-GUARD: REAL-TIME MOBILE MONEY FRAUD & ANOMALY DETECTION SYSTEM
==================================================================

Student: Guy Nkubana (ID: 29056)
Course: INSY 8311 Database Development with PL/SQL
Instructor: Elie Kayitare
Environment: Oracle Database (XEPDB1 / momo_guard schema), Oracle SQL Developer, Python 3.12

1. PROJECT OVERVIEW
-------------------
MoMo-Guard is an automated, database-centric mobile money fraud detection and compliance governance platform modeled on East African mobile money operations. Using real PaySim financial transaction data, the system enforces real-time transaction guardrails inside Oracle Database via compound triggers, role-based PL/SQL packages, immutable audit logging, window-function analytics, two-method ML spike forecasting, and a read-only natural-language AI query assistant.

2. REPOSITORY STRUCTURE
-----------------------
```text
PLSQL_2026_2027_1_F/
|-- data/                               # Local PaySim CSV staging directory (excluded via .gitignore)
|-- docs/                               # Project proposal and MoMo_Guard_Final_Report.pdf
|-- python/
|   |-- load_staging.py                 # Loads 200,000+ PaySim rows + dirty test cases into STG_PAYSIM_RAW
|   |-- forecast_fraud_spikes.py        # Compares Random Forest vs. Ridge Regression & writes forecasts
|   |-- ai_fraud_assistant.py           # Read-only NL-to-SQL assistant restricted to VW_* views
|   `-- generate_report_pdf.py          # Compiles the final PDF report from live Oracle metrics
|-- screenshots/                        # Execution proofs & fraud_spike_forecast.png chart
|-- sql/
|   |-- 01_schema_ddl.sql               # 13 normalized tables, constraints, indexes, and seed data
|   |-- 02_etl_cleaning.sql             # BULK COLLECT & FORALL ETL validation, quarantine & normalization
|   |-- 03_triggers_audit.sql           # Compound fraud trigger, forecast spike trigger & immutable audit log
|   |-- 04_packages_rbac.sql            # RBAC security package, risk scoring, ops & Option B UI package
|   |-- 05_analytics_views.sql          # 6 analytical views using LAG, RANK, DENSE_RANK & RATIO_TO_REPORT
|   `-- 06_master_verification_demo.sql # End-to-end live defense & verification script
`-- README.md
```bash
cat << 'EOF' >> README.md

3. NORMALIZED DATABASE ARCHITECTURE (13 TABLES)
-----------------------------------------------
- Access & Governance: ROLES, STAFF_USERS, VELOCITY_RULES, COMPLIANCE_AUDIT_LOG (immutable)
- Core Entities: WALLETS, MERCHANTS, AGENTS
- Transactions & Case Management: TRANSACTIONS, FRAUD_ALERTS, DISPUTE_CASES
- ETL & Predictive Analytics: STG_PAYSIM_RAW, ETL_ERROR_LOG, FRAUD_FORECASTS

4. EXECUTION ORDER
------------------
1. Schema Setup: Run sql/01_schema_ddl.sql in Oracle SQL Developer (momo_guard user on XEPDB1).
2. Staging Import: Place the PaySim CSV in data/ and run: py -3 python/load_staging.py
3. PL/SQL ETL Cleaning: Run sql/02_etl_cleaning.sql (BULK COLLECT + FORALL) to quarantine dirty rows into ETL_ERROR_LOG and populate WALLETS, MERCHANTS, and TRANSACTIONS.
4. Triggers & Audit Trail: Run sql/03_triggers_audit.sql to deploy trg_txn_guard_compound (DRAIN_90_PCT, CASHOUT_VELOCITY, MULE_ACCOUNT), forecast spike alerts, and trg_immutable_audit_log.
5. PL/SQL Packages & RBAC: Run sql/04_packages_rbac.sql to compile pkg_momo_guard_security, pkg_momo_guard_ops, and pkg_momo_guard_ui.
6. Analytical Views: Run sql/05_analytics_views.sql to create the 6 VW_* analytical views.
7. ML Forecasting & AI Assistant: Run py -3 python/forecast_fraud_spikes.py and py -3 python/ai_fraud_assistant.py
8. End-to-End Verification: Run sql/06_master_verification_demo.sql in SQL Developer.

5. KEY DATA FINDINGS & TWO-METHOD PREDICTION CHART
--------------------------------------------------
1. Channel Concentration: TRANSFER (50.32% of fraud loss; 4,097 fraud txns) and CASH-OUT (49.68% of fraud loss; 4,100 fraud txns) account for 100% of confirmed PaySim fraud losses (PAYMENT, CASH-IN, and DEBIT show 0% fraud).
2. Account Drain Signature: Fraudulent transfers consistently deplete >= 90% of the sender wallet balance in a single transaction, triggering the DRAIN_90_PCT real-time auto-freeze rule.
3. Temporal Surge Clustering: Fraud spikes cluster in distinct simulation hours (VW_HOURLY_FRAUD_TRENDS), enabling 12-hour proactive warnings via FRAUD_FORECASTS.
4. Two-Method Forecast Validation: Comparing Random Forest Regressor (MAE = 1.003, RMSE = 1.511) against Ridge Linear Regression (MAE = 0.018, RMSE = 0.023) on an 80/20 time-series split confirmed Ridge Regression as the lower-error production forecaster.

![Two-Method Fraud Spike Forecast](screenshots/fraud_spike_forecast.png)
