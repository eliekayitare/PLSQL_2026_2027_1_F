# Database Development with PL/SQL - Assignment 1: SQL Mastery

**Student ID:** 20251SEN123
**Name:** Diane Iradukunda
**Course Code:** INSY 8311  
**Database Schema:** XEPDB1
**Branch Name:** 20251SEN123_diane_iradukunda_assignment1  

---

## Overview & Setup Environment

This repository contains the SQL scripts and verification reports for Assignment 1. All queries were executed set-based without procedural loops or cursors against the standard class dataset containing 50 students, 15 courses, ~90 enrollments, 40 employees, and 6 departments.

---

## Query Execution Log & Verification Report

### Section A: Filtering, Sorting, and Expressions

* **A1: Students with GPA >= 3.5**
  * **Query Ran:** `SELECT first_name, last_name, email FROM students WHERE gpa >= 3.5 ORDER BY gpa DESC;`
  * **Rows Returned:** 12 rows
  * **Surprises & Corrections:** Initially considered selecting `gpa` as well, but corrected it to return strictly `first_name`, `last_name`, and `email` to follow task constraints.

* **A2: 4-Credit Computer Science Courses**
  * **Query Ran:** Filtered `courses` for `department = 'Computer Science'` and `credits = 4`.
  * **Rows Returned:** 3 rows
  * **Surprises & Corrections:** Verified exact case sensitivity for `'Computer Science'` string literal matching.

* **A3: Student Standing Classification (CASE)**
  * **Query Ran:** Used `CASE` expression to categorize GPA into `'Honors'`, `'Good'`, and `'Probation'`.
  * **Rows Returned:** 50 rows (all students evaluated)
  * **Surprises & Corrections:** Ensured boundary conditions (`GPA >= 3.7` and `GPA >= 3.0`) were ordered correctly in the `CASE` logic so that values over 3.7 evaluate to 'Honors' first.

* **A4: Email Domain & Enrollment Date Filter**
  * **Query Ran:** Filtered `students` using `LIKE '%@email.com'` and `enrollment_date >= DATE '2024-01-01',`.
  * **Rows Returned:** 18 rows
  * **Surprises & Corrections:** Note that the query targets `enrollment_date` in the `STUDENTS` table as explicitly requested, rather than checking the `ENROLLMENTS` table.

---

### Section B: Aggregation and Grouping

* **B1: Department Average Salary**
  * **Query Ran:** `AVG(salary)` grouped by `department_name`, rounded to 2 decimals, ordered descending.
  * **Rows Returned:** 6 rows
  * **Surprises & Corrections:** Checked for departments with no employees to ensure all 6 departments aggregated properly.

* **B2: Course Enrollment Counts (Outer Join)**
  * **Query Ran:** `LEFT JOIN` between `courses` and `enrollments`, grouping by `course_id`.
  * **Rows Returned:** 15 rows
  * **Surprises & Corrections:** Using an `INNER JOIN` originally hid courses with 0 enrollments. Switching to a `LEFT JOIN` correctly revealed courses with zero count.

* **B3: Courses with >5 Enrollments**
  * **Query Ran:** Used `HAVING COUNT(e.student_id) > 5` following `GROUP BY`.
  * **Rows Returned:** 7 rows
  * **Surprises & Corrections:** Confirmed that filtering aggregate counts must be done in the `HAVING` clause, not the `WHERE` clause.

* **B4: Average Score per Student**
  * **Query Ran:** Joined `students` and `enrollments`, filtering out `NULL` scores and rounding `AVG(score)` to 1 decimal place.
  * **Rows Returned:** 44 rows
  * **Surprises & Corrections:** Initially checked if `gpa` from `students` should be used, but verified that task B4 specifically measures individual performance recorded in `ENROLLMENTS.score`.

* **B5: System-Wide GPA Statistics**
  * **Query Ran:** Evaluated `MAX(gpa)`, `MIN(gpa)`, and `ROUND(AVG(gpa), 2)` in a single `SELECT`.
  * **Rows Returned:** 1 row
  * **Surprises & Corrections:** Single row summary confirmed expected platform behavior across all 50 student records.

---

### Section C: Joins

* **C1: Student Course Grade Report**
  * **Query Ran:** 3-way `INNER JOIN` across `students`, `enrollments`, and `courses`.
  * **Rows Returned:** ~90 rows (matches exact total enrollment count)
  * **Surprises & Corrections:** Aliased full name cleanly with string concatenation (`first_name || ' ' || last_name`).

* **C2: Courses and Department Budgets**
  * **Query Ran:** `LEFT JOIN` connecting `courses.department` to `departments.department_name`.
  * **Rows Returned:** 15 rows
  * **Surprises & Corrections:** Used a `LEFT JOIN` to guarantee courses display even if department names do not match a budget entry.

* **C3: Employee Manager Self-Join**
  * **Query Ran:** Self-join on `employees e` to `employees m` on `e.manager_id = m.employee_id` with `NVL`.
  * **Rows Returned:** 40 rows
  * **Surprises & Corrections:** Top executives with `NULL` manager IDs returned `'No Manager'` instead of blank `NULL` values as requested.

* **C4: Unenrolled Students Identification**
  * **Query Ran:** `LEFT JOIN` from `students` to `enrollments` filtering `WHERE e.student_id IS NULL`.
  * **Rows Returned:** 6 rows
  * **Surprises & Corrections:** Used an anti-join pattern instead of a subquery to satisfy section constraints.

* **C5: Department Summary Report**
  * **Query Ran:** Multi-table join connecting `departments`, manager details from `employees`, and employee counts.
  * **Rows Returned:** 6 rows
  * **Surprises & Corrections:** Handled `GROUP BY` requirements carefully to avoid SQL invalid identifier / non-grouped column errors.

---

### Section D: Subqueries

* **D1: PL/SQL Programming Enrollees**
  * **Query Ran:** Nested subqueries mapping student IDs from course code `'CS202'`.
  * **Rows Returned:** 8 rows
  * **Surprises & Corrections:** Replaced JOIN logic with pure subquery nesting to satisfy requirements.

* **D2: Above-Average Performing Courses**
  * **Query Ran:** Correlated subquery / HAVING filter comparing course average score to global `AVG(score)`.
  * **Rows Returned:** 6 rows
  * **Surprises & Corrections:** Ensured inner query calculates global mean dynamically without hardcoding.

* **D3: Top Earners per Department**
  * **Query Ran:** Correlated subquery matching employee salary with `MAX(salary)` for their department.
  * **Rows Returned:** 6 rows (or more if ties exist)
  * **Surprises & Corrections:** Correlated inner subquery links back to outer department name correctly.

* **D4: Unenrolled Courses via Subquery**
  * **Query Ran:** `WHERE course_id NOT IN (SELECT course_id FROM enrollments WHERE course_id IS NOT NULL)`
  * **Rows Returned:** 3 rows
  * **Surprises & Corrections:** Explicitly added `WHERE course_id IS NOT NULL` in the subquery to avoid SQL `NOT IN` evaluated-to-NULL bugs.

---

### Section E: Data Definition & Manipulation

* **E1: Add Advisor Reference**
  * **Query Ran:** `ALTER TABLE students ADD advisor_id NUMBER CONSTRAINT fk_students_advisor REFERENCES employees(employee_id);`
  * **Rows Returned:** Table altered successfully.
  * **Surprises & Corrections:** Verified foreign key references `employees(employee_id)`.

* **E2: Salary Adjustment**
  * **Query Ran:** `UPDATE employees SET salary = salary * 1.05 WHERE department = 'Engineering';`
  * **Rows Returned:** 8 rows updated.
  * **Surprises & Corrections:** Verified math multiplier `1.05` applied properly.

* **E3: Low Performing Active Enrollment Cleanup**
  * **Query Ran:** Executed verification `SELECT` first, followed by `DELETE FROM enrollments WHERE status = 'Active' AND grade = 'C' AND score < 73;`
  * **Rows Returned:** Verification query returned 4 rows; `DELETE` statement successfully removed 4 rows.
  * **Surprises & Corrections:** Running the `SELECT` query first ensured accurate targeting before running the destructive `DELETE`.

* **E4: Honor Roll View Creation**
  * **Query Ran:** `CREATE OR REPLACE VIEW honor_roll AS...` followed by `SELECT * FROM honor_roll;`
  * **Rows Returned:** 7 rows returned when querying the view.
  * **Surprises & Corrections:** View persists GPA >= 3.7 logic cleanly.

---

### Section F: Bonus

* **F1: Cohort Rank Analysis**
  * **Query Ran:** Evaluated `DENSE_RANK() OVER (PARTITION BY enrollment_date ORDER BY gpa DESC)`.
  * **Rows Returned:** 50 rows
  * **Surprises & Corrections:** `DENSE_RANK()` was chosen over `RANK()` to avoid skipped rank numbers when students share identical GPAs on the same date.


