# Assignment 1: SQL Mastery

**Course:** INSY 8311 – Database Development with PL/SQL  
**Student Name:** Umuhire Sangwa Thania 
**Student ID:** 29314
**Branch Name:** 29314\_Umuhire\_Sangwa\_Thania\_assignment1

\---



## Project Overview

This repository contains the plain SQL solutions for **Assignment 1 (SQL Mastery)** . The purpose of this project is to demonstrate advanced core SQL capabilities including multi-table joins, complex aggregations, conditional filters, and subqueries using the university database schema.

\---



## Environment Prerequisites

Before running the queries, ensure your local environment matches the following specifications from the setup guide \[cite: 0.1.1, 0.1.2, 0.1.4]:

* **Database Engine:** Oracle Database 21c Express Edition (XE) 
* **Pluggable Database (PDB):** `XEPDB1` 
* **Client Tool:** Oracle SQL Developer (Version 26.2) 
* **Database Schema User:** `lecturer` (Ensure this user has been granted necessary schema privileges) 

\---

#### &#x20;**Step-by-Step Execution Guide**

Follow these sequential steps to safely run and verify the SQL scripts:

### Step 1: Clone and Navigate to your Branch

Ensure you are working inside your dedicated local branch and navigate to the project directory according to the Git Workflow instructions

\--open git bash



git clone https://github.com/eliekayitare/PLSQL\_2026\_2027\_1\_F.git

cd PLSQL\_2026\_2027\_1\_F/

git branch 29314\_Umuhire\_Sangwa\_Thania\_assignment1

git branch
git checkout 29314\_Umuhire\_Sangwa\_Thania\_assignment1 
cd Assignment1

git add

git status

git commit -m "submission of Assignment1"

git push orgin 29314\_Umuhire\_Sangwa\_Thania\_assignment1
```

### Step 2: Establish the Database Connection

1. Open **Oracle SQL Developer** \[cite: 0.1.2].
2. Create or open the connection pointing to your `XEPDB1` container \[cite: 0.1.5].
3. Use the following credentials as configured in the setup phase \[cite: 0.1.4, 0.1.5]:

   * **Username:** `lecturer` 
   * **Password:** AUCA2025
   * **Hostname:** `localhost` 
   * **Port:** `1521` 
   * **SID / Service Name:** `XE` / `XEPDB1` 

### Step 3: Run the Script

1. Open your customized `.sql` file inside SQL Developer 
2. Select all text (`Ctrl + A` or `Cmd + A`).
3. Click the **Run Script (F5)** icon to execute the entire batch, or run individual queries step-by-step using **Execute Statement (Ctrl + Enter)**

\---

## &#x20;Query Testing \& Verification Process

*All queries have been validated against the standard class schema baseline containing 50 students, 15 courses, 90 enrollments, 40 employees, and 6 departments* 

Below is the testing and verification process used to confirm the accuracy of the queries 

### 1\. DDL \& Schema Consistency Checks

* **E1 (Table Alteration):** Verified by running `DESCRIBE students;` to confirm `advisor\_id` successfully appends as a foreign key constraint referencing `employees(employee\_id)` 
* **E4 (View Creation):** The view `honor\_roll` was tested using an independent isolation check to ensure it extracts students with a GPA of 3.7 or above in descending order

```sql
  SELECT \* FROM honor\_roll;
  ```

### 2\. DML Impact Validations

* **E2 (Salary Update):** Verified the 5% raise in the Engineering department by running a control select query before and after execution to isolate salary differences

```sql
  SELECT employee\_id, salary FROM employees WHERE department = 'Engineering';
  ```

* **E3 (Data Purge/Delete):** Adhered to ground rules by running the select query first to accurately confirm affected records before executing the delete statement on active records with a grade of 'C' and score under 73 

### 3\. Edge-Case Evaluations

* **B2 \& C4 (Outer Join Check):** Verified that courses with 0 enrollments successfully surface with a count of `0` instead of dropping out of the record stream entirely
* **C3 (Self-Join Fallbacks):** Verified that team members without a supervisor display `'No Manager'` cleanly instead of returning an empty or `NULL` row field

