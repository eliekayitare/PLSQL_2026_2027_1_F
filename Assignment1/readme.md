# INSY 8311 – Assignment 1: SQL Mastery

**Name:** Muyango Hirwa Herve
**ID:** 29276
**Branch:** `29276_muyango_hirwa_herve_assignment1`
**Course:** INSY 8311 – Database Development with PL/SQL
**Database:** Oracle XEPDB1

## 1. Overview

This repository contains my individual SQL solutions and testing workflow for Assignment 1.
The assignment covers data filtering, aggregation, table joins, subqueries, and DDL/DML operations against the `STUDENTS`, `COURSES`, `ENROLLMENTS`, `EMPLOYEES`, and `DEPARTMENTS` schema

---

## 2. Environment & Prerequisites

To execute and verify my queries, I used the following setup:
* **Database:** Oracle Database XE running the `XEPDB1` pluggable database.
* **Schema Owner:** `lecturer` user account containing the populated assignment tables.
* **IDE:** Oracle SQL Developer connected to `XEPDB1` as `lecturer`.
* **Version Control:** Git on branch `29276_muyango_hirwa_herve_assignment1`.
---

## 3. Cloning and Branch Setup

```bash
git clone <class-repo-url>
cd <class-repo-folder>
git checkout -b 29276_muyango_hirwa_herve_assignment1
```

> Do not fork the repository and do not create a separate repository for
> this assignment. All work is done on this branch only.

## 4. Repository Structure

```
Assignment1/
├── 29276_muyango_hirwa_herve_assignment1.sql   # all SQL solutions
├── 29276_muyango_hirwa_herve_assignment1.pdf   # My written report
└── README.md                                   # this file
```

## 5. How to Run my SQL File

1. Open **Oracle SQL Developer**.
2. Open your connection to **XEPDB1** as the `lecturer` user.
3. Open `29276_muyango_hirwa_herve_assignment1.sql` (**File → Open**).
4. Run the full script sequentially using **Run Script (F5)** (avoid      using `Ctrl+Enter` for the entire file so that all sections execute in proper chronological order).
5. Review the **Script Output** window to verify successful execution without syntax errors.

---

## 6. My Personal Testing & Verification Workflow

During development, I tested each query independently to ensure both technical accuracy and logical correctness:

1. **Individual Query Execution:**
   * Highlighted each specific query block in SQL Developer.
   * Executed using **Ctrl + Enter** (or **F9**) to view results in the **Query Result** grid.

2. **Result Verification Strategy:**
   
  **Filtering & Sorting (Section A):** Inspected boundary values (e.g., verifying `GPA >= 3.5` contained no lower scores) and checked ordering directions.
   
  **Aggregations & Grouping (Section B):** Verified `NULL` score handling in `AVG()` calculations and confirmed that `HAVING` correctly filtered groups post-aggregation.
  
 **Joins (Section C):** Tested `LEFT JOIN` queries against `INNER JOIN` outputs to confirm zero-enrollment courses and unassigned students were explicitly retained rather than dropped.
   
 **Subqueries (Section D):** Tested inner subqueries independently first to verify returned value sets before wrapping them in main query conditions.
   
  **DDL / DML State Verification (Section E):** Executed `SELECT` queries **before** and **after** running `UPDATE` and `DELETE` statements to verify that only the target records were modified. Executed `COMMIT;` after verifying DML changes.


## 7. Submission Checklist

- [ ] Work committed only on `29276_muyango_hirwa_herve_assignment1`
- [ ] No commits/pushes to `main`
- [ ] `.sql` file, `README.md`, and `.pdf` report all present in `Assignment1/`
- [ ] `.sql` file and `.pdf` report follow the required naming convention
- [ ] Every query preceded by a comment explaining its intent
- [ ] Tested and verified script execution end-to-end in Oracle SQL Developer
