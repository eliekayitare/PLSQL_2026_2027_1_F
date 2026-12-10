# SmartTrade & Freight Logistics Risk Management System (STFL-RMS)

**Course:** INSY 8311 – Database Development with PL/SQL  
**Student:** Tuyumvire Elissa (Student ID: `29736`)  
**Git Branch:** `29736_Elissa_Tuyumvire_finalproject`  

---

## 1. Project Overview & Problem Solved

Commercial traders, sales merchants, and freight logistics dispatchers lose revenue and customer reliability when high-volume order and shipment operations lack real-time policy enforcement:
1. **Delivery SLA Breaches:** `First Class` shipments suffer a **95.26%** late-delivery rate (`9,602` of `10,080` shipments).
2. **Promotional Margin Erosion:** Uncontrolled discounts (`21%–25%`) reduce average per-item profit by **28.5%** (`$26.76` down to `$19.13`) and push orders into net financial loss.
3. **Fraud & Unpaid High-Value Leakage:** Suspected fraudulent `TRANSFER` orders (**8.24%** fraud rate) or unpaid orders exceeding `$1,500.00` risk advancing toward physical dispatch without compliance clearance.

**STFL-RMS** enforces all seven business rules directly inside **Oracle Database PL/SQL packages and triggers**, while providing historical analytics, two-method next-quarter demand forecasting, a read-only **"Ask Your System"** AI assistant, and a **Streamlit** web console.

---

## 2. Repository Structure & Setup Instructions

```text
PLSQL_2026_2027_1_F/
├── data/
│   └── DataCoSupplyChainDataset.csv               # Kaggle DataCo dataset (180,519 rows, 53 columns)
├── sql/
│   ├── 01_schema_tables.sql                       # Normalized tables, sequences, PK/FK/UQ/CK constraints
│   ├── 02_seed_reference_data.sql                 # Roles, permissions, 5 users, shipping SLAs, POLICY_CONFIG
│   ├── 03_staging_and_etl.sql                     # Staging/rejection tables + ETL_LOAD_PKG (BULK COLLECT + FORALL)
│   ├── 04_packages.sql                            # SECURITY_PKG, POLICY_PKG, ORDER_PKG, LOGISTICS_PKG, RISK_PKG, ANALYTICS_PKG
│   ├── 05_triggers.sql                            # Row-level BEFORE/AFTER triggers + AUDIT_LOG automation
│   ├── 06_test_suite.sql                          # Positive & negative test cases for Rules 1-7, roles & triggers
│   └── 07_views_and_security.sql                  # 7 WITH READ ONLY views (VW_AI_*) for analytics, forecast & AI
├── python/
│   ├── analytics_and_forecast.py                  # Answers Q1-Q5, generates 5 charts, evaluates MA-3 vs OLS
│   ├── ask_system_ai.py                           # Read-only AI Q&A with SQL firewall & anti-hallucination
│   ├── streamlit_app.py                           # Streamlit web interface calling PL/SQL packages directly
│   └── build_phase10_deliverables.py            # Generates executed Jupyter Notebook, PDF report & demo script
├── notebooks/
│   └── STFL_RMS_Analytics_Forecast_AI.ipynb       # Executed Jupyter Notebook for analytics, forecast & AI demo
├── docs/
│   └── STFL_RMS_Final_Report.pdf                  # 13-section project report
├── screenshots/                                   # Verification screenshots for schema, PL/SQL, charts & UI
└── README.md
### Database Entity-Relationship Architecture (16 Normalized + 3 Staging Tables)
![STFL-RMS Entity-Relationship Diagram](screenshots/00_er_diagram.png)

> For the interactive Mermaid diagram and full column-level constraint matrix, see [docs/ER_DIAGRAM.md](docs/ER_DIAGRAM.md).
