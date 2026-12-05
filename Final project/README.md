# Verified Property and Broker Registry (INSY 8311)

**Author:** Ineza Ange Promise (Student ID: 29803)
**Course:** Database Development with PL/SQL (INSY 8311)
**Dataset:** HM Land Registry Price Paid Data — West Midlands

---

## Database Design (ER Diagram)

![Database ER Diagram](https://file%2B.vscode-resource.vscode-cdn.net/c%3A/Users/User/.vscode/extensions/syncfusioninc.document-viewer-vscode-extensions-4.0.5/temp-images/img_3/ERDIAGRAM.png)

---

## 1. Problem Statement & Objectives

Real estate markets often suffer from unverified property listings, unlicensed brokers, missing title documentation, and suspiciously priced listings. This project implements a normalized Oracle PL/SQL backend paired with an analytical Python layer for a **Verified Property and Broker Registry** that:

- Ingests and cleans official HM Land Registry Price Paid records into a normalized schema (`LOCATIONS`, `PROPERTIES`, `SALES_HISTORY`).
- Quarantines malformed or duplicate staging records into `REJECTED_ROWS` with explicit rejection reasons.
- Enforces role-based security (`RAISE_APPLICATION_ERROR`), broker licensing, title document verification, price-outlier fraud alerts, automatic 3-strike broker suspension, and full audit logging via PL/SQL packages and triggers.
- Provides read-only SQL views, MAE-evaluated ML price forecasts (`PRICE_FORECASTS`), and a read-only natural language query assistant (`ask_system_ai.py`).

---

## 2. Database Architecture (15 Tables)

- **Core Registry & Historical Data:** `LOCATIONS`, `PROPERTY_TYPES`, `PROPERTIES`, `SALES_HISTORY`, `PRICE_FORECASTS`
- **Operations & Governance:** `ROLES`, `APP_USERS`, `BROKERS`, `LISTINGS`, `PROPERTY_DOCUMENTS`, `COMPLAINTS`, `NOTIFICATIONS`, `AUDIT_LOG`
- **ETL Staging & Error Quarantine:** `STG_SALES`, `REJECTED_ROWS`

## Repository Structure

| File | Purpose |
| :--- | :--- |
| 01_schema.sql | Creates all 15 normalized tables, primary/foreign keys, check constraints, unique active-listing index, and lookup seeds. |
| prepare_csv.py | Extracts 18,000 West Midlands records from HM Land Registry data and appends 5 intentional edge-case test rows. |
| 02_etl_loader.sql | PL/SQL ETL package (pkg_land_registry_etl) that validates STG_SALES, normalizes 17,962 valid records, and logs 43 rejected records into REJECTED_ROWS. |
| 03_seed_brokers_users.sql | Populates sample users across 4 roles (CLIENT, BROKER, GOVERNMENT_OFFICER, ADMIN), brokers, listings, title documents, complaints, and initial forecasts. |
| 04_business_logic_triggers.sql | Deploys automated triggers (trg_audit_listings, trg_listing_price_guard, trg_complaint_three_strikes) and business logic. |
| 05_test_and_demo.sql | End-to-end verification script testing broker approval, document verification & auto-publishing, and 3-strike suspension. |
| 06_views_and_ai_user.sql | Creates 6 read-only analytical and public search views (VW_Q1 through VW_Q5 and VW_PUBLIC_VERIFIED_LISTINGS). |
| 07_security_and_rules_patch.sql | Enforces central role/active-status checks (pkg_security) with custom ORA-20001–ORA-20020 exceptions and configurable rule constants. |
| forecast_and_charts.py | Compares 3-Month Moving Average vs. Linear Regression via MAE, merges 56 winning forecasts into Oracle PRICE_FORECASTS, and generates analytical charts. |
| ask_system_ai.py | Read-only natural language assistant restricted strictly to the 6 analytical Oracle views with out-of-scope refusal. |

---

## Analytical Findings & Visualizations

- **ETL & Data Quality:** Out of `18,005` staging rows, `17,962` clean transactions were normalized into `SALES_HISTORY` and `43` invalid/duplicate records were quarantined in `REJECTED_ROWS`.
- **ML Price Forecasting:** Across `56` town/property-type time series, **3-Month Moving Average** achieved lower MAE on `35` series while **Linear Regression** won `21` series; all 56 winning forecasts were merged into `PRICE_FORECASTS`.
- **Birmingham Market Benchmark:** `pkg_property_registry.get_town_avg_price('BIRMINGHAM')` returns `£309,376.46`.

![Top Towns by Average Sale Price](https://file%2B.vscode-resource.vscode-cdn.net/c%3A/Users/User/.vscode/extensions/syncfusioninc.document-viewer-vscode-extensions-4.0.5/temp-images/img_3/q1_top_towns_price.png) ![Monthly Property Price Trend](https://file%2B.vscode-resource.vscode-cdn.net/c%3A/Users/User/.vscode/extensions/syncfusioninc.document-viewer-vscode-extensions-4.0.5/temp-images/img_3/q2_monthly_trend.png) ![Sales Volume by Property Type](https://file%2B.vscode-resource.vscode-cdn.net/c%3A/Users/User/.vscode/extensions/syncfusioninc.document-viewer-vscode-extensions-4.0.5/temp-images/img_3/q3_property_types.png) ![New-Build Sales by Town](https://file%2B.vscode-resource.vscode-cdn.net/c%3A/Users/User/.vscode/extensions/syncfusioninc.document-viewer-vscode-extensions-4.0.5/temp-images/img_3/q5_new_builds_by_town.png)