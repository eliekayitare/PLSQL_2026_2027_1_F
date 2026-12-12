# Rwanda Farm Rainfall Risk Advisor (INSY 8311 Final Project)

- **Student Name:** IRADUKUNDA Diane
- **Student ID:** 20251SEN123
- **Group:** Group F
- **Course:** INSY 8311 — Database Development with PL/SQL
- **Institution:** Adventist University of Central Africa (AUCA)
- **Git Branch:** `20251SEN123_diane_iradukunda_project`

---

## 1. Project Overview & Problem Statement

Smallholder farmers across Rwanda depend heavily on seasonal rainfall, yet they often lack timely, district-level warnings regarding prolonged dry spells (drought) or extreme heavy rainfall (flood risk). Agricultural extension officers face a parallel challenge when monitoring multiple districts and communicating actionable advice to farmers—particularly smallholder farmers who do not own smartphones or use digital applications.

**Rwanda Farm Rainfall Risk Advisor** is an Oracle PL/SQL decision-support and outreach database system built on multi-decade subnational rainfall and satellite vegetation (NDVI) datasets. Rather than replacing Meteo Rwanda daily weather forecasts, the system serves as a complementary historical decision-support and audit engine that structures district-level dekadal (10-day) records, enforces 7 business rules via PL/SQL triggers and packages, flags anomalous rainfall patterns automatically, and enables extension officers to disseminate advisories across both offline and digital channels.

---

## 2. Addressing Proposal Defense Feedback

1. **Agricultural Extension Officers as the Main Bridge Across the Digital Divide:**
  - Because many farmers in Rwanda lack smartphones (`has_smartphone = 'N'` in `USERS`), the system is designed primarily as a decision-support tool for **Agricultural Extension Officers**.
  - The `OFFICER_DISTRICTS` table binds officers to their assigned districts, and the `ADVISORIES` table logs dissemination channels (`COOPERATIVE_MEETING`, `COMMUNITY_MEETING`, `RADIO_ANNOUNCEMENT`, `SMS_BROADCAST_QUEUE`, and `IN_APP`) alongside `estimated_farmers_reached`.
2. **Rule-Based Threshold Alerts vs. Meteorological Weather Prediction:**
  - System thresholds (`drought_anomaly_pct = 75%`, `consecutive_periods_n = 3`, `heavy_rain_mm = 95 mm`) act as reactive anomaly triggers enforced by a PL/SQL compound trigger (`trg_check_rainfall_risk`), flagging emerging risk patterns rather than predicting exact future rain dates.
3. **Complementary Role to Meteo Rwanda:**
  - Organizes 45+ years of historical district rainfall and NDVI vegetation indicators into a normalized, auditable Oracle schema to guide planting, mulching, drainage, and irrigation decisions alongside Meteo Rwanda forecasts.

---

## 3. Repository Structure
20251SEN123_diane_iradukunda_project/
├── 01_schema_ddl.sql                         # 12 core tables, 3 staging tables, sequences & constraints
├── 02_seed_lookup_and_etl.sql                # Roles, 30 districts, users, thresholds & CSV ETL procedure
├── 02b_unstructured_etl_cleaning.sql         # Unstructured SMS regex cleaning, BULK COLLECT & v_ai_district_risk
├── 03_triggers_and_rules.sql                 # Compound rainfall risk trigger, security & audit triggers
├── 04_advisor_packages.sql                   # pkg_advisor_security, pkg_outreach_advisor, pkg_rainfall_analytics
├── 05_project_test_and_demo.sql              # End-to-end verification and test suite
├── records.sql                               # Record count & automated alert summary query
├── rwanda_rainfall_advisor_web.html          # Interactive browser portal (Option A UI)
├── rwa-rainfall-unstructured-raw.csv         # Raw dirty/unstructured dataset (11,580 rows)
├── rwa-rainfall-cleaned-final.csv            # Cleaned & standardized district rainfall (10,699 rows)
├── rwa-rainfall-rejected-log.csv             # Rejected rows preserved with reasons (881 rows)
├── Project_Screenshots/                      # ERD, analytical charts, SQL Developer & web portal screenshots
├── README.md                                 # Project documentation & execution summary
└── 20251SEN123_diane_iradukunda_project.pdf  # Final formatted PDF report with embedded screenshots
---

## 4. Data Sources, Cleaning Decisions & ETL Load Report

### 4.1 Real Public Datasets Used
- **Rainfall Dataset:** Humanitarian Data Exchange (HDX) / WFP — *Rwanda: Rainfall Indicators at Subnational Level* (1981–2026, 10-day dekads across all 30 districts).
- **Vegetation Dataset:** Humanitarian Data Exchange (HDX) / WFP — *Rwanda: NDVI Indicators at Subnational Level* (2002–2026, 10-day dekads across all 30 districts).
- **Unstructured Field & SMS Logs:** Raw text logs (`STG_UNSTRUCTURED_REPORTS` & `rwa-rainfall-unstructured-raw.csv`) containing mixed date formats, inconsistent units (`mm` vs. `MM`), lowercase/invalid district codes, negative sensor readings, and malformed lines.

### 4.2 Data Problems Identified & Handling Decisions

| Data Problem Found | Example in Raw Data | PL/SQL Handling Decision | Justification |
| :--- | :--- | :--- | :--- |
| **Mixed Administrative Levels** | `adm_level = 1` (`RW1`–`RW5` provinces) mixed with `adm_level = 2` districts | **Reject & Log** into `REJECTED_RAINFALL_ROWS` | Prevents double-counting provincial aggregates alongside district records. |
| **Duplicate District-Period Keys** | `PCODE = RW36` (Rusizi) splits into two `adm_id` polygons (`1011443` & `1011471`), plus duplicate SMS | **Keep First, Reject Duplicate** with reason | Enforces `UNIQUE (district_id, period_date)` without halting batch execution. |
| **Wrong / Mixed Date Formats** | `2026-11-11`, `2026.11.11`, `11/11/2026`, `Nov 21, 2019` | **Standardize** to Oracle `DATE` (`YYYY-MM-DD`) | Guarantees chronological ordering for N-consecutive-dekad drought checks. |
| **Inconsistent Units & Casing** | `112.6MM`, `12.4 mm`, lowercase `rw52` | **Parse & Normalize** via `REGEXP_SUBSTR` and `UPPER(TRIM(...))` | Converts raw text measurements into `NUMBER(8,3)` millimeter values and canonical PCODEs. |
| **Negative Outliers & Missing Values** | `Rain=-15.2mm`, `ERR_NULL`, `RW99`, sensor timeouts | **Reject & Log** into `REJECTED_RAINFALL_ROWS` | Protects statistical baselines and prevents false alerts from faulty sensors. |

### 4.3 Final ETL Load & Rejection Summary

| Staging Source | Staged Rows | Clean Rows Loaded | Rejected / Skipped Rows | Rejection Breakdown |
| :--- | :---: | :---: | :---: | :--- |
| **`STG_RAINFALL_IMPORT` (CSV)** | 59,436 | **49,530** (`RAINFALL_RECORDS`) | **9,906** | 8,255 province-level (`adm_level = 1`); 1,651 duplicate `RW36` polygons |
| **`STG_NDVI_IMPORT` (CSV)** | 31,572 | **26,310** (`VEGETATION_READINGS`) | **5,262** (skipped) | 4,385 province-level (`adm_level = 1`); 877 duplicate `RW36` polygons |
| **`STG_UNSTRUCTURED_REPORTS` (SMS Logs)** | 10 | **6** (`RAINFALL_RECORDS`) | **4** | 1 unknown PCODE (`RW99`), 1 negative outlier (`-15.2 mm`), 1 missing fields, 1 duplicate |
| **Combined Database Totals** | **91,018** | **75,846** | **9,910** (logged in `REJECTED_RAINFALL_ROWS`) | **100% of bad rows preserved with explicit rejection reasons (Rule 6)** |

---

## 5. Database Design & PL/SQL Architecture

### 5.1 Entity-Relationship Diagram (12 Core Tables)
The relational schema consists of **12 normalized core tables** (`ROLES`, `DISTRICTS`, `USERS`, `OFFICER_DISTRICTS`, `THRESHOLDS`, `RAINFALL_RECORDS`, `VEGETATION_READINGS`, `ALERTS`, `ADVISORIES`, `FARMER_QUESTIONS`, `REJECTED_RAINFALL_ROWS`, `AUDIT_LOG`) plus **3 staging tables** (`STG_RAINFALL_IMPORT`, `STG_NDVI_IMPORT`, `STG_UNSTRUCTURED_REPORTS`). See `Project_Screenshots/erd_rwanda_rainfall_advisor.png` and Section 2 of the PDF report.

### 5.2 PL/SQL Constructs & Business Rules (Rules 1–7)
- **Compound Trigger (`trg_check_rainfall_risk`):** Uses `AFTER EACH ROW` collection and `AFTER STATEMENT` processing to avoid `ORA-04091` (mutating table error) when evaluating N = 3 consecutive dry dekads. Automatically generated **2,639 `DROUGHT` alerts** and **3,359 `FLOOD_RISK` alerts**.
- **Security Triggers & Package (`pkg_advisor_security`, `trg_enforce_advisory_security`, `trg_enforce_question_security`):** Enforces active account status (`ORA-20001`), farmer district isolation (`ORA-20006`), and extension officer district assignment checks (`ORA-20003`).
- **Audit Triggers (`trg_audit_thresholds`, `trg_audit_advisories`, `trg_audit_users`):** Records every threshold update, advisory publication, and account status change into `AUDIT_LOG` (Rule 7).
- **Bulk Processing (`pr_load_ndvi_bulk`):** Uses explicit cursors with `BULK COLLECT LIMIT 1000` and `FORALL` for high-speed batch loading.
- **Read-Only View Q&A (`v_ai_district_risk` & `pkg_outreach_advisor.pr_ask_system`):** Queries exclusively from the read-only view `v_ai_district_risk`, returning verified district metrics and refusing out-of-scope questions (such as crop market prices).

---

## 6. Key Analytical Findings & Prediction Comparison (Q1–Q5)

*(Visual charts are stored in `Project_Screenshots/rwanda_rainfall_analytics_charts_2.png` and `Project_Screenshots/rwanda_rainfall_q3_q5_charts.png`, and embedded in Section 5 of the PDF report.)*

1. **10-Year Drought Hotspots (Q1):** Between 2017 and 2026, **Gakenke (36 periods)**, **Nyarugenge (34)**, **Rulindo (33)**, and **Kicukiro (32)** recorded the highest frequency of 3-consecutive-dekad drought alerts under the <= 75% normal threshold.
2. **Provincial Seasonality (Q2):** Across all five provinces, **July** is consistently the driest month (ranging from **5.5 mm** in Eastern Province to **15.1 mm** in Western Province), while **April** is the wettest (**158.3 mm** in Eastern to **185.2 mm** in Southern Province).
3. **Rainy Season Onset Shift & Flood Hotspots (Q3 & Q4):** Season B onset analysis tracks decadal shifts in first dekads >= 35 mm (shifting from Dekad 5.12 in the 1980s to Dekad 6.08 in the 2020s), while latest 12-month flood hotspots identify **Nyaruguru (110.1 mm peak)** and **Musanze (104.7 mm peak)** as top heavy-rain alert districts.
4. **Next-Period Rainfall Baseline Comparison (Q5):** `pkg_rainfall_analytics.pr_predict_next_period` compares **Method 1 (10-Year Dekadal Moving Average)** against **Method 2 (45-Year Historical Dekadal Median)** (e.g., for Bugesera Dekad #32: **44.04 mm** vs. **34.46 mm** against **36.67 mm** LTA) to classify risk as a historical decision-support baseline.

---

## 7. Verification Proofs (`Project_Screenshots/`)

All SQL Developer execution screenshots, package compilation logs, trigger verification outputs, and web interface proofs are organized in `Project_Screenshots/` and embedded in `20251SEN123_diane_iradukunda_project.pdf`:
- `erd_rwanda_rainfall_advisor.png` — 12-table Entity-Relationship Diagram.
- `records_project.PNG` — Database record and automated drought/flood alert counts (`49,530` rainfall rows, `26,310` NDVI rows, `9,906` rejected rows).
- `packages_project.PNG` — Clean compilation of `PKG_RAINFALL_ANALYTICS` specification and body.
- `test_2000.PNG` & `test_query_2000.PNG` — `AUDIT_LOG` entries and security rule trigger verification.
- `test_script1_2000.PNG` through `test_script12.PNG` — Full end-to-end PL/SQL test suite execution outputs.
- `rwanda_rainfall_analytics_charts_2.png` & `rwanda_rainfall_q3_q5_charts.png` — Analytical charts for Q1–Q5.
- `web portal.PNG` — Interactive web portal (`rwanda_rainfall_advisor_web.html`).

---

## 8. Lessons Learned & Challenges Faced

- **Avoiding Mutating Table Errors (`ORA-04091`):** Checking N consecutive historical dekads inside a row-level `AFTER INSERT` trigger on `RAINFALL_RECORDS` causes `ORA-04091`. Converting `trg_check_rainfall_risk` into a **Compound Trigger** resolved this cleanly by buffering inserted keys per row and querying historical streaks in `AFTER STATEMENT`.
- **Compound Trigger `RETURN` Restriction (`PLS-00678`):** Oracle PL/SQL prohibits `RETURN;` inside compound trigger timing sections; wrapping logic in `IF g_new_rows.COUNT > 0 THEN ... END IF;` ensured clean compilation.
- **Parsing Heterogeneous Unstructured Logs:** Using `REGEXP_SUBSTR` with case-insensitive capture groups and `TO_DATE` branch handling allowed a single PL/SQL procedure (`pr_clean_unstructured_reports`) to normalize mixed delimiters, units, and date formats while routing corrupt rows to `REJECTED_RAINFALL_ROWS`.
