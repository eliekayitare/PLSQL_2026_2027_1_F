# Assignment 1: SQL Mastery - Course INSY 8311

## Overview
This repository folder contains the complete SQL solutions for Assignment 1 of **INSY 8311 - Database Development with PL/SQL** at the Adventist University of Central Africa (AUCA).

This assignment validates core relational database concepts—including set-based SQL querying, multi-table joins, aggregations, correlated subqueries, DDL, and DML operations—prior to advancing into PL/SQL stored procedures and packages.

---

## Prerequisites & Database Setup
To execute the queries in this repository, you need an active Oracle Database Express Edition (XE) instance configured with the course schema.

1. **Oracle Database XE**: Installed directly on host OS or running via Docker container (`gvenzl/oracle-xe` or official Oracle XE container image).
2. **Database Service / PDB**: Connected to the `XEPDB1` pluggable database under the lecturer schema.
3. **Client GUI**: Oracle SQL Developer or VS Code with Oracle SQL Developer extension.
4. **Tables Present**: `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS`.

---

## How to Execute the SQL Script

### Option 1: Running in Oracle SQL Developer
1. Launch **Oracle SQL Developer**.
2. Connect to your `XEPDB1` connection.
3. Open the main assignment SQL file:
   `20251SEN247_Umunyehirwe_Jehovah_Jireh_Amina_ASSIGNMENT_1.sql`
4. To run all queries sequentially as a script, click **Run Script** (or press `F5`).
5. To execute individual queries line-by-line, highlight the specific query and click **Execute Statement** (or press `Ctrl + Enter` / `Cmd + Enter`).

### Option 2: Running via SQL*Plus or SQLcl
1. Open terminal or command line.
2. Connect to the PDB:
   ```bash
   sqlplus lecture/AUCA2025@localhost:1521/XEPDB1
