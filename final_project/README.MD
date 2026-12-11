# KU_WAD — Kigali & Urban Waste Collection & Drainage Protection System

**Student:** Paccy [Your Last Name] (`29732`)  
**Git Branch:** `29732_Paccy_[Lastname]_project`  
**Stack:** Oracle Database 21c (PL/SQL) • PHP 8.x (OCI8 / XAMPP) • Local Ollama LLM (`llama3.2:1b`) • HTML/CSS

---

## Overview

**KU_WAD** is an end-to-end urban waste collection and stormwater drainage protection platform built for Kigali City (Gasabo, Kicukiro, and Nyarugenge). It connects unauthenticated public citizen reporting with role-based administrator dispatch, field officer task completion, predictive risk analytics, and a local Ollama AI operations assistant grounded in live Oracle 21c metrics.

---

## System Architecture

* **Database & PL/SQL Layer (Oracle 21c):**
  * **Spatial & Baseline Tables:** `DISTRICTS`, `SECTORS`, `CELLS`, and `EICV7_HH_BASELINES`.
  * **Operational & Governance Tables:** `USERS` (100+ active accounts across `ADMIN`, `OFFICER`, and `CITIZEN`), `WASTE_REPORTS`, `COLLECTION_TASKS`, `STG_WASTE_REPORTS`, `REJECTED_WASTE_REPORTS`, `WASTE_PREDICTIONS`, `ALERT_LOGS`, and `AUDIT_LOGS`.
  * **Core Logic & Views:** `KUWAD_CORE` PL/SQL package (`SUBMIT_REPORT`, `ASSIGN_TASK`, `COMPLETE_TASK`, `PROCESS_STAGING_BATCH`) plus analytical views `VW_REPORT_OPERATIONS` and `VW_OFFICER_PERFORMANCE`.
* **Web Application Layer (PHP / XAMPP):**
  * `user_dashboard.php` — Public citizen reporting portal with cascading District → Sector → Cell dropdowns.
  * `login.php` & `logout.php` — Role-based authentication enforcing `IS_ACTIVE = 'Y'` and session guards.
  * `admin.php` & `officer.php` — Single-page operational dashboards with dynamic `?view=` routing.
* **Local AI Assistant (`ai_assistant.php` + Ollama):**
  * Queries real-time Oracle 21c aggregations and passes verified facts to a local **Ollama** instance (`http://localhost:11434/api/chat`, `llama3.2:1b`) to generate natural-language answers alongside live HTML/CSS bar charts.

### Architecture & Database Overview Screenshots
* **Database Schema & PL/SQL Object
![alt text](image.png)



---

## Project Structure

```text
ku_wad/
├── sql/
│   ├── 01_ku_wad_schema_and_logic.sql
│   ├── 03_plsql_objects.sql
│   ├── 02_data__cleaning_and_staging.sql
│   ├── load_waste_reports.sql
│   ├── 04_views_and_analytics.sql
│   └── 05_big_data_and_predictions.sql
├── config/
│   └── db.php
├── user_dashboard.php
├── login.php
├── logout.php
├── index.php
├── officer.php
├── ai_assistant.php
├── screenshots/
│   ├── oracle_schema_and_kuwad_core
![alt text](image-1.png)
│   ├── citizen_portal_submit_report
![alt text](image-2.png)
![alt text](image-3.png)
│   ├── staff_login_screen
![alt text](image-4.png)
│   ├── admin_dashboard_task_assignment
![alt text](image-5.png)
│   ├── officer_dashboard_task_completion
![alt text](image-6.png)
│   └── ![alt text](image-7.png)
│   ├── notebooks
![alt text](image-8.png)
![alt text](image-9.png)
![alt text](image-10.png)
![alt text](image-11.png)
├── report.pdf
└── README.md