# 💊 Rwanda Pharmacy Locator & Medicine Reservation System
| **Student**  Melissa Fred 
| **Student ID**  20251SEN184 
 **Course** INSY 8311 – Database Development with PL/SQL 
 **Group**  F 
**Stack**  Oracle Database · PL/SQL · Python · Streamlit · Jupyter · Google Gemini API |

---

## 📑 Table of Contents
1. [Problem & Solution](#-1-problem--solution)
2. [Project Structure](#-2-project-structure)
3. [Database Design](#-3-database-design)
4. [Data Cleaning](#-4-data-cleaning)
5. [PL/SQL Logic](#️-5-plsql-logic)
6. [Triggers](#-6-triggers)
7. [Views & Haversine Distance](#-7-views--haversine-distance)
8. [Demand Prediction](#-8-demand-prediction)
9. [Website (Streamlit)](#-9-website-streamlit--option-a)
10. [Notebook: Charts & AI](#-10-notebook-charts--ai)
11. [How to Run](#-11-how-to-run)

---

## 🎯 1. Problem & Solution

**Problem:** In Rwanda, access to essential medicines remains a daily challenge for many citizens. Patients often spend hours traveling from one pharmacy to another, only to find that their prescribed medication is out of stock. There is no centralized, real-time system that allows a patient to check which pharmacy has their medicine, how far away it is, or whether they can reserve it before making the journey. This inefficiency leads to delayed treatment, wasted transport costs, and increased health risks.

**Solution:** An Oracle database that tracks real pharmacy locations and their medicine inventory or stock. Patients can:
- 📍 Find the **nearest pharmacy** that has the medicine in stock (Haversine distance).
- 📝 **Reserve** medicine, with stock checked and reduced automatically.
- 🚚 Request **delivery**, created automatically by a trigger.

---

## 📂 2. Project Structure

File  Purpose
 `01_tables.sql`  Schema: 13 related tables with PK, FK and CHECK constraints |
| `02_data_cleaning.sql` | Loads raw OpenStreetMap data; keeps 32 pharmacies, rejects 112 rows |
| `03_package.sql` | `pharmacy_pkg` package, function and low-stock procedure |
| `04_triggers.sql` | 4 triggers (audit, low stock, auto-delivery, block status) |
| `05_views.sql` | 4 views, including the Haversine distance view |
| `06_prediction.sql` | PL/SQL demand prediction (average vs linear regression) |
| `app.py` | Streamlit website |
| `Pharmacy_Project.ipynb` | Jupyter notebook: charts, ML prediction, AI |
| `Final_Report.pdf` | Written report |
| `screenshots/` | All screenshots used in this README |

---

## 🗄️ 3. Database Design

**Entity-Relationship Diagram**

![ER Diagram](screenshots/00_erd.png)

**All 13 tables created** — confirmed by querying `user_tables`:

| | | | |
|---|---|---|---|
| `AUDIT_LOG` | `DELIVERIES` | `DISTRICTS` | `INVENTORY` |
| `MEDICINES` | `PHARMACIES` | `PREDICTIONS` | `REJECTED_ROWS` |
| `RESERVATIONS` | `ROLES` | `STAGING_PHARMACIES` | `STOCK_ALERTS` |
| `USERS` | | | |

![Tables](screenshots/01_tables.png)

---

## 🧹 4. Data Cleaning

Raw data from **HDX OpenStreetMap** was loaded into `STAGING_PHARMACIES`. A PL/SQL block filtered it:

| Result | Count | Destination |
|---|---|---|
| ✅ Real pharmacies kept | **32** | `PHARMACIES` |
| ❌ Hospitals/clinics rejected | **112** | `REJECTED_ROWS` (reason: *"Not a pharmacy by name"*) |

**Pharmacies loaded:**

![Pharmacies Loaded](screenshots/02a_pharmacies_loaded.png)

**Rejected rows grouped by reason:**

![Pharmacies Rejected](screenshots/02b_pharmacies_rejected.png)

---

## ⚙️ 5. PL/SQL Logic

### 5.1 Package — `pharmacy_pkg`
The `reserve_medicine` procedure enforces business rules with custom exceptions. On any error it rolls back.

| Error Code | Exception | Message |
|---|---|---|
| `ORA-20015` | `e_inactive_user` | User account is inactive. |
| `ORA-20012` | `e_insufficient_stock` | Insufficient stock. Only *N* available. |
| `ORA-20099` | `OTHERS` | Error: *SQLERRM* |

![Package](screenshots/03a_package.png)

### 5.2 Function — `get_total_pharmacy_stock`
Takes a pharmacy ID and returns its total medicine quantity. Uses `NVL(SUM(quantity), 0)` so it returns **0** when the pharmacy has no stock.

![Function](screenshots/03b_function.png)

### 5.3 Procedure — `generate_low_stock_report`
Loops through inventory with an **explicit cursor**, prints every item with fewer than 10 units, and shows the total.

```sql
SET SERVEROUTPUT ON;
EXEC generate_low_stock_report;
```

Result: **6 low-stock items** found (e.g. Paracetamol at Amirah Pharmacy — only 1 left).

![Procedure Execution](screenshots/03c_procedure_execution.png)

---

## 🔔 6. Triggers

| # | Trigger | Fires | Action |
|---|---|---|---|
| 1 | `trg_audit_inventory` | Stock change | Logs every change to `AUDIT_LOG` |
| 2 | `trg_low_stock_alert` | Stock change | Adds to `STOCK_ALERTS` when stock < 10 |
| 3 | `trg_create_delivery` | New reservation | Creates a delivery when fulfilment type = `DELIVERY` |
| 4 | `trg_block_backward_status` | `BEFORE UPDATE OF status` | Blocks changes to `DELIVERED` (`ORA-20020`) or `CANCELLED` (`ORA-20021`) reservations |

![Triggers](screenshots/04_triggers.png)

---

## 👁️ 7. Views & Haversine Distance

| View | Used for |
|---|---|
| `v_medicine_stock_summary` | AI data source |
| `v_pharmacy_reservations` | Reservation listing |
| `v_low_stock_alerts` | Low-stock monitoring |
| `v_pharmacy_distances` | Nearest-pharmacy search (website) |

`v_pharmacy_distances` joins `pharmacies`, `inventory` and `medicines` (only `quantity > 0`) and computes distance in km:

```
distance_km = 6371 × ACOS( COS(lat₁)·COS(lat₂)·COS(lon₂ − lon₁) + SIN(lat₁)·SIN(lat₂) )
```

The reference point is Kigali (`-1.9441, 30.0619`).

**Step 1 — base join:**

![Base View](screenshots/05a_view_base.png)

**Step 2 — all four views created, with the Haversine calculation:**

![All Views](screenshots/05b_views_all.png)

---

## 📈 8. Demand Prediction

`06_prediction.sql` predicts next month's demand for a medicine with two methods:

| Method | Prediction |
|---|---|
| Simple Average | 20 units |
| **Linear Regression** (`y = mx + c`) | **35 units** ✅ saved |

Linear regression is saved to the `PREDICTIONS` table because it captures the upward trend.

![Prediction](screenshots/06_prediction.png)

---

## 💻 9. Website (Streamlit – Option A)

`app.py` connects to Oracle and calls `pharmacy_pkg` directly.

**Nearest pharmacy search** — top 3 closest pharmacies with the medicine in stock, with distance in km:

![Website Search](screenshots/07a_website_search.png)

**Successful reservation** — reservation inserted and stock reduced:

![Website Reservation](screenshots/07b_website_reservation.png)

**Business rule error** — reserving more than available shows `ORA-20012` on the page:

![Website Error](screenshots/07c_website_error.png)

---

## 📊 10. Notebook: Charts & AI

**Charts & prediction** — Moving Average vs Linear Regression; Linear Regression chosen.

![Notebook Chart](screenshots/08_notebook_chart.png)

**Ask Your System (AI)** — Google Gemini answers questions using **only** `v_medicine_stock_summary`, so it cannot invent data.

![AI Output](screenshots/09_ai.png)

---

## 🚀 11. How to Run

**Requirements:** Oracle Database + SQL Developer, Python 3, a Google Gemini API key.

1. **Database** — in SQL Developer, run the scripts in order:
   ```
   01_tables.sql → 02_data_cleaning.sql → 03_package.sql → 04_triggers.sql → 05_views.sql → 06_prediction.sql
   ```
2. **Notebook** — open `Pharmacy_Project.ipynb` in Jupyter and run all cells.
3. **Website** — from the project folder:
   ```bash
   streamlit run app.py
   ```
