# Rwanda Coffee & Tea Climate Advisor (Oracle 21c PL/SQL + Local AI)

**Course:** INSY 8311 — Database Development with PL/SQL  
**Student:** Mark Rwabuneza (ID: `28750`)  
**Database Engine:** Oracle Database 21c Express Edition (`XEPDB1`)  
**Local AI & UI Stack:** Python 3, `oracledb`, Streamlit, Ollama (`qwen2.5-coder:3b`)

---

## 1. Overview & Problem Solved

Sudden heat waves and intense rainfall events in Rwanda's coffee- and tea-growing zones frequently damage yields before cooperative leads and agronomists can respond. The **Rwanda Coffee & Tea Climate Advisor** automates end-to-end climate risk monitoring directly inside Oracle 21c PL/SQL:

1. **Mixed-Format ETL & Hygiene (`pkg_load`, `pkg_rules`):** Ingests structured cooperative site metadata alongside 20 unstructured Open-Meteo Archive JSON payloads (`2020-01-01` to `2025-12-31`, ~43,840 daily observations), normalizing European comma decimals and mixed date strings while quarantining corrupt records into `REJECTED_ROWS`.
2. **Real-Time Threshold Alerts & Escalation (`pkg_alerts`, `pkg_alert_flow`):** Evaluates incoming daily weather against crop-specific `WATCH`, `WARNING`, and `CRITICAL` thresholds, automatically creating cooperative phone tasks and escalating overdue responses.
3. **Role-Enforced Advisory Workflow (`pkg_security`, `pkg_advice`, `pkg_thresholds`):** Restricts privileged operations to active `ADMIN`, `AGRONOMIST`, and `COOP_MANAGER` accounts and enforces a strict `DRAFT -> APPROVED -> PUBLISHED` advisory lifecycle.
4. **Immutable Row-Level Auditing (`10_audit.sql`):** Captures `INSERT`, `UPDATE`, and `DELETE` events across 6 operational tables into `AUDIT_LOG` with user identity, timestamp, and `OLD_VALUE` / `NEW_VALUE` snapshots.
5. **Backtested Weekly Forecasting (`pkg_forecast`):** Benchmarks `SEASONAL_AVG` against a 4-week `MOVING_AVG` across 2025 using Mean Absolute Error (MAE) and uses the winning model per variable to forecast next week and raise proactive `PREDICTED` heat alerts.
6. **Least-Privilege Local AI Assistant (`AI_READER` + Ollama):** Translates plain-English questions into `SELECT`-only Oracle queries under `SET TRANSACTION READ ONLY` with zero access to `APP_USERS`, credentials, or write operations.

---

## 2. Repository Structure

```text
final_project/
├── ai/
│   └── ask_system.py                 # Standalone CLI text-to-SQL assistant (Ollama + AI_READER)
├── app/
│   ├── requirements.txt              # Python dependencies (streamlit, oracledb, pandas, requests)
│   └── streamlit_app.py              # Interactive role-enforced UI, 2025 charts & AI chat desk
├── docs/
│   ├── dirt_log.csv                  # Log of intentional anomalies injected into weather JSONs
│   ├── er_diagram.md                 # Entity-Relationship diagram of all 23 normalized tables
│   └── table_justification.md        # 3NF design rationale for every table
├── sql/
│   ├── 00_admin_setup.sql            # Schema creation & directory privileges (run as SYSTEM)
│   ├── 01_tables.sql                 # 23 normalized tables with PK, FK, UNIQUE, and CHECK rules
│   ├── 02_staging_external.sql       # External and JSON/raw staging tables
│   ├── 03_pkg_security.sql           # Active-user & role verification (pkg_security)
│   ├── 04_pkg_rules.sql              # Date/number parsing and validation rules (pkg_rules)
│   ├── 05_pkg_load.sql               # Mixed structured/unstructured ETL loader (pkg_load)
│   ├── 06_seed_reference.sql         # Reference geography, crops, thresholds, sites, and users
│   ├── 07_alerts.sql                 # Automated threshold breach detection & task triggers
│   ├── 08_alert_flow.sql             # Forward-only alert state transitions & escalation
│   ├── 09_advisories_thresholds.sql  # Advisory approval lifecycle & threshold-order validation
│   ├── 10_audit.sql                  # 6 row-level audit triggers & v_audit_log
│   ├── 11_documentation.sql          # Data dictionary comments, v_table_overview & v_constraints_report
│   ├── 12_analytics.sql              # 2020–2025 climate & alert response analytical views
│   ├── 13_prediction.sql             # Rolling 2025 MAE backtest & weekly forecast engine
│   ├── 14_ai_reader.sql              # Read-only AI_READER user, v_ai_* views & synonyms
│   ├── 15_interface.sql              # Native PL/SQL operator dashboard & CLI menu (pkg_cli)
│   ├── 99_reset.sql                  # Safety-guarded schema cleanup script
│   └── demo/                         # Verification & business-rule test scripts
├── Rwanda_Climate_Advisor_Final_Report.pdf
└── README.md
```

---

## 3. Setup & Execution Guide

### Step 1: Build the Oracle Schema (`sql/00` – `sql/15`)
1. Connect to `XEPDB1` as `SYSTEM` and run `sql/00_admin_setup.sql`.
2. Connect as `CLIMATE_DEV` (or `CLIMATE_CLASS`) and execute `sql/01_tables.sql` through `sql/13_prediction.sql` in numeric order using **F5 (Run Script)**.
3. Execute `sql/14_ai_reader.sql` (Part A as `SYSTEM`, Part B as `CLIMATE_DEV`, Part C as `AI_READER`).
4. Execute `sql/15_interface.sql` as `CLIMATE_DEV` to compile `pkg_cli` and view the live system status dashboard.

### Step 2: Launch the Interactive Web UI & Local AI Assistant
Ensure Ollama is running locally with `qwen2.5-coder:3b` pulled (`ollama pull qwen2.5-coder:3b`), then run:

```bash
py -m pip install -r app/requirements.txt
export ORA_DSN="localhost:1521/XEPDB1"
export ORA_APP_USER="climate_dev"
export ORA_APP_PASS="ChangeMe_Dev_1"
py -m streamlit run app/streamlit_app.py
```

---

## 4. Verification Highlights

- **Schema & Constraints:** 23 tables, 9 packages, 12 triggers, and 11 views compile with zero invalid objects (`v_constraints_report`).
- **Custom Business Rule Enforcement (`ORA-20xxx`):** Attempting to set a `WATCH` threshold above `WARNING` (`pkg_thresholds.change_threshold`), publish an unapproved `DRAFT` advisory (`trg_advisory_guard`), or invoke privileged procedures as an inactive or unauthorized user (`pkg_security`) raises explicit custom `ORA-20xxx` errors.
- **Read-Only AI Isolation:** `AI_READER` cannot read `APP_USERS` (`ORA-00942`) or execute DML (`ORA-01031`), and refuses credential or out-of-context prompts cleanly.
```

---