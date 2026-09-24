# SQL Mastery — Assignment 1 Execution & Reference Guide

* **Student Name:** Inema Sentama Laure
* **Student ID:** 28954
* **Course:** INSY 8311 – Database Development with PL/SQL
* **Database:** Oracle Database (XEPDB1 Pluggable Database)

---

## 1. Project Overview

This repository contains the complete SQL script solution for Assignment 1 of INSY 8311. The objective of this assignment is to demonstrate practical SQL operations in an Oracle database environment, covering basic data retrieval, aggregated analytics, relational joins, subqueries, data definition/manipulation language (DDL/DML), and window functions.

### Database Tables Used
The queries interact with five core relational tables in the schema:
* `STUDENTS` — Contains student profiles, GPA, and enrollment dates.
* `COURSES` — Contains course catalog data, department affiliations, and credit values.
* `ENROLLMENTS` — Junction table linking students to courses, including grades and numerical scores.
* `EMPLOYEES` — Contains staff information, salaries, manager associations, and department assignments.
* `DEPARTMENTS` — Contains department names, manager foreign keys, and departmental budgets.

---

## 2. Prerequisites & Setup

Before running the queries, ensure your local or remote database environment meets the following requirements:

1. **Oracle Database:** Oracle 19c, 21c, or Oracle Express Edition (XE) with the `XEPDB1` pluggable database active.
2. **Client Tool:** Oracle SQL Developer, VS Code with Oracle Developer Tools extension, or SQL*Plus command-line interface.
3. **User Privileges:** Connection credentials for a schema user (e.g., `lecturer`) with read/write access to the required tables.

---

## 3. Step-by-Step Execution Guide

### Method A: Running via Oracle SQL Developer (Recommended)

1. **Launch SQL Developer** and establish a connection to your Oracle instance:
   * **Connection Name:** `Oracle_XEPDB1`
   * **Username:** `lecturer` (or your assigned database user)
   * **Password:** *(your user password)*
   * **Connection Type:** Basic
   * **Hostname:** `localhost` (or your server IP)
   * **Port:** `1521`
   * **Service Name:** `XEPDB1`
2. Click **Test** to ensure connection success, then click **Connect**.
3. Go to **File > Open** and open your assignment `.sql` script file.
4. Select `Oracle_XEPDB1` from the connection drop-down menu in the top-right corner of the worksheet.
5. **Execution Options:**
   * To execute the **entire script sequentially**, press **`F5`** (or click the *Run Script* icon).
   * To execute an **individual query**, highlight the specific statement and press **`Ctrl + Enter`** (or `Cmd + Enter` on macOS).

---

### Method B: Running via SQL*Plus (Command Line)

1. Open your Terminal (macOS/Linux) or Command Prompt (Windows).
2. Connect directly to the pluggable database:
   ```bash
   sqlplus lecturer/your_password@localhost:1521/XEPDB1