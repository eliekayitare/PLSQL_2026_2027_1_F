# INSY 8311 - Assignment 1: SQL Mastery Report

**Student:** Kevin Kayihura Hirwa  
**Student ID:** 29019  
**Branch:** `29019_hirwa_kayihura_kevin_assignment1`

---

## Prerequisites

Before running anything, make sure you have the following:

- Oracle Database 21c XE installed and running on your machine
- The pluggable database `XEPDB1` is accessible
- Either Oracle SQL Developer (standalone) or the Oracle SQL Developer extension inside VS Code
- The starter tables already created and populated. The setup scripts come from the course starter PDF. Without those tables the queries in this file will not work.

The tables this file depends on are:

- `STUDENTS`
- `COURSES`
- `ENROLLMENTS`
- `EMPLOYEES`
- `DEPARTMENTS`

---

## Connecting to the Database

1. Open Oracle SQL Developer or VS Code with the Oracle SQL Developer extension.
2. Create a new connection with the following details:

   | Field       | Value              |
   |-------------|--------------------|
   | Host        | localhost          |
   | Port        | 1521               |
   | Service Name| XEPDB1             |
   | Username    | lecturer           |
   | Password    | AUCA2025           |

3. Test the connection and connect.

---

## How to Run the SQL File

1. Open `29019_hirwa_kayihura_kevin_assignment1.sql` in SQL Developer or VS Code.
2. Make sure your active connection is pointing to `XEPDB1` and the correct schema.
3. You can run the entire file at once or highlight and run individual queries section by section.

**Running in SQL Developer:**  
Use `Ctrl + Enter` to run the statement your cursor is on, or `F5` to run the entire script.

**Running in VS Code (Oracle extension):**  
Right-click inside the editor and select "Execute SQL" or use the run button in the toolbar.

---

## File Structure

The file is divided into six sections:

| Section | Topic |
|---------|-------|
| A | Filtering, sorting, and expressions |
| B | Aggregation and grouping |
| C | Joins |
| D | Subqueries |
| E | DDL and DML |
| F | Window functions (bonus) |

---

## Important Notes

**Section E contains statements that modify the database:**

- `E1` runs an `ALTER TABLE` that adds a column to `STUDENTS`. Running it a second time will throw an error because the column already exists.
- `E2` runs an `UPDATE` that raises Engineering salaries by 5%. Running it multiple times will keep compounding the increase.
- `E3` runs a `DELETE`. Once the rows are gone they are gone unless you roll back or re-populate.
- `E4` runs a `CREATE VIEW`. Running it again will fail with a "name already used" error unless you drop the view first with `DROP VIEW honor_roll;`.

It is recommended to run Section E statements one at a time and read the comment above each one before executing.

---

## Re-running the File from Scratch

If you need to reset and re-run everything cleanly, drop all tables and sequences and re-run the starter population script from the course PDF before opening this file again.
