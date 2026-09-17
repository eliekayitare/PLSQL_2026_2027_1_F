# INSY 8311 - Database Development with PL/SQL

## Assignment 1: SQL Mastery Report

- **Student Name:** Kevin Kayihura Hirwa - 29019
- **Branch:** 29019_hirwa_kayihura_kevin_assignment1
- **Database Instance:** Oracle Database 21c XE (`XEPDB1`)
- **Tool Used:** Oracle SQL Developer extension through vs cdoe.

---

### 1. 

Brief summary of the setup:


- I first populated the data provided in the starter pdf, the row counts were: 50 students, 15 courses, 75 enrollments, 40 employees, 6 departments.

---

### 2. Testing & Verification Methodology

 Before attempting to write any query, I first run these 5 commands( not all of them but where that table is relevant) to understand the columns I'm dealing with. 
-select * as  from departments;
-select * as  from COURSES;
-select * as  from students;
-select * as  from employees;
-select * as  from enrollments;

#### Section A: Filtering, Sorting, and Expressions

- **A1**: Tested GPA `>= 3.5`. Verified that top GPA is 3.9 and bottom is 3.5. Sorted in descending order. Made sure I selected the expected columns correctly as well.

- **A2**: Filtered `Computer Science` with `credits = 4`. Confirmed 4 courses returned (CS201, CS301, CS401, CS404).

- **A3**: Verified `CASE` logic with boundary values (e.g. 3.7 = Honors, 3.0 = Good, 2.9 = Probation). Checked that no student receives NULL (they will receive probation).

- **A4**: Tested date filtering using `DATE '2024-01-01'`. Checked that all returned enrollment dates work well with all the dates after 1 Jan 2024 with `email.com`.

#### Section B: Aggregation and Grouping

- **B1**: Verified rounding to 2 decimal places. 
- **B2**: Checked LEFT JOIN behavior. 

- **B3**: Checked `HAVING COUNT(...) > 5`. Verified only those courses appear.

- **B4**: Tested non-NULL score condition. Confirmed students who only had pending grades (`score IS NULL`) are not shown.

- **B5**: Single row output showing MAX (3.90), MIN (2.70), and AVG (3.386).

#### Section C: Joins

- **C1**: 3-table join. Verified each record has student name, course name, and letter grade.

- **C2**: Checked out.

- **C3**: Confirmed employees with `manager_id IS NULL` display `'No Manager'` instead of blank or NULL.


- **C4**: Returns 3 records, 

- **C5**: Resolved table alias ambiguity by using `mgr` and `emp`. Confirmed departments with 0 employees (English) display count 0.

#### Section D: Subqueries

- **D1**: Verified it works great.
- **D2**: Checks out. 

- **D3**: Correlated subquery for max salary per department.
- **D4**: `NOT IN` subquery identifying the courses with no enrollment.

#### Section E: DDL & DML

- **E1**: Verified `ALTER TABLE` using `DESCRIBE students;` to confirm `ADVISOR_ID` column exists and references `EMPLOYEES`.

- **E2**: Verified salary before update for Engineering employees, ran `UPDATE ... salary * 1.05`, and verified a true 5% increase.

- **E3**: Ran SELECT check first (observed affected rows, e.g. student 1004 in CS202 with score 72.0), then executed DELETE, and re-verified 0 matching rows remain.

- **E4**: Created `honor_roll` view and executed `SELECT * FROM honor_roll;` to verify only GPAs >= 3.7 appear.

#### Section F: Bonus Window Function

- **F1**: Analyzed `DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC)`. Verified that rank restarts at 1 for each distinct cohort date.

---

### 3. Challenges & Lessons Learned
- `DATE 'YYYY-MM-DD'` is the correct way to define a date in Oracle, not just typing it.
- Handling Oracle's space concatenation trap with `NVL`.
- Avoiding hardcoded IDs by utilizing nested subqueries.
- Distinguishing cohort dates in `STUDENTS` from registration dates in `ENROLLMENTS`.
- Issues with populated data not making sense. Rerun the populated data script after dropping all tables and sequences.
