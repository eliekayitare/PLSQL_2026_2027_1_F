# Assignment 1: SQL Mastery — Lorie Altessa UGANJE (28820)

<!--
Fill in every section below yourself, in your own words. For each query:
- What the query does and why you wrote it that way (which clause/technique
  you used and why it fits the task).
- What you actually ran it against and what you actually saw in the output
  (a sample row or two is enough — you don't need the full result set).
- Any mistake you made along the way and how you caught/fixed it, if any.

Delete this comment block before submitting.
-->

**Student Name:** UGANJE Lorie Altessa — 28820
**Branch:** 28820_UGANJE_Lorie_Altessa_assignment1
**Database Instance:** Oracle Database 21c XE (XEPDB1)
**Tool Used:** Oracle SQL Developer extension through VS Code

## Setup Summary

I first populated the data provided in the starter PDF. The row counts were: 50 students, 15 courses, 75 enrollments, 40 employees, 6 departments.

## Section A: Filtering, Sorting, and Expressions

### A1
Selects `first_nam`, `last_name`, and `email` for students with a GPA of 3.5 or higher, using `WHERE` to filter and `ORDER BY gpa DESC` to list the highest achievers first.

[what you ran / what you saw]

### A2
Selects course details for courses in the Computer Science department that are worth 4 credits, combining two conditions with `AND` in the `WHERE` clause.

[what you ran / what you saw]

### A3
Uses a `CASE` expression to classify each student's academic standing as 'Honors', 'Good', or 'Probation' based on GPA thresholds.

[what you ran / what you saw]

### A4
Filters students whose email ends in `@email.com` (using `LIKE`) and who enrolled on or after 2024-01-01, combining both conditions with `AND` and sorting by enrollment date.

[what you ran / what you saw]

## Section B: Aggregation and Grouping

### B1
Groups employees by `department` and computes the average salary with `AVG`, rounded to 2 decimal places, ordered from highest to lowest average.

[what you ran / what you saw]

### B2
Uses a `LEFT JOIN` from courses to enrollments so that courses with zero enrollments are still included, then counts enrollments per course with `GROUP BY` and `COUNT`.

[what you ran / what you saw]

### B3
Uses an inner `JOIN` between courses and enrollments, groups by course, and applies `HAVING COUNT(e.enrollment_id) > 5` to keep only courses with more than 5 enrollments — `HAVING` is needed here because the filter is on an aggregated value.

[what you ran / what you saw]

### B4
Joins students to enrollments to compute each student's average score, using `HAVING COUNT(e.score) > 0` to exclude students with no recorded scores.

[what you ran / what you saw]

### B5
Computes the highest, lowest, and average GPA across all students in a single row, using `MAX`, `MIN`, and `AVG` with no `GROUP BY` since the aggregation applies to the whole table.

[what you ran / what you saw]

## Section C: Joins

### C1
Uses inner `JOIN`s across enrollments, students, and courses to list each enrollment's student name, course name, and grade together.

[what you ran / what you saw]

### C2
Uses a `LEFT JOIN` from courses to departments (matched on department name) so every course appears even if its department has no matching budget record.

[what you ran / what you saw]

### C3
Self-joins the `employees` table to itself (`LEFT JOIN`) to pair each employee with their manager, using `COALESCE` to display 'No Manager' when `manager_id` is `NULL`.

[what you ran / what you saw]

### C4
An anti-join pattern: `LEFT JOIN`s students to enrollments, then filters `WHERE e.enrollment_id IS NULL` to find students who have never enrolled in any course.

[what you ran / what you saw]

### C5
Uses two `LEFT JOIN`s from departments to employees (once for the manager, once for staff counts), grouping by department to show each department's manager (via `COALESCE`) alongside its employee count.

[what you ran / what you saw]

## Section D: Subqueries

### D1
Uses an `IN` subquery that first finds the `student_id`s enrolled in course code 'CS202', then selects the matching students' names in the outer query.

[what you ran / what you saw]

### D2
Compares each course's average score (a correlated-style scalar subquery per course) against the overall average score (a second scalar subquery) to find courses performing above average.

[what you ran / what you saw]

### D3
A correlated subquery that compares each employee's salary to the maximum salary within their own department, returning the top earner(s) per department.

[what you ran / what you saw]

### D4
Uses a `NOT IN` subquery to find courses whose `course_id` never appears in the enrollments table, i.e. courses with no enrollments at all.

[what you ran / what you saw]

## Section E: Data Definition & Manipulation

### E1
Uses `ALTER TABLE ... ADD` to add a new `advisor_id` column to `students`, together with a `FOREIGN KEY` constraint referencing `employees(employee_id)`.

[what you ran / what you saw]

### E2
Uses `UPDATE` to give every employee in the Engineering department a 5% raise by multiplying their current salary by 1.05.

[what you ran / what you saw]

### E3
Runs a `SELECT` first with the exact same filter as the upcoming `DELETE` (Active enrollments with grade 'C' and score under 73) to preview which rows will be removed, then runs the `DELETE` with the identical `WHERE` clause once the preview is confirmed correct.

[what you ran / what you saw — include how you confirmed the SELECT preview matched the rows the DELETE removed]

### E4
Uses `CREATE OR REPLACE VIEW` to define a reusable `honor_roll` view listing students with GPA ≥ 3.7, then queries the view directly to confirm it returns the expected rows.

[what you ran / what you saw]

## Section F: Bonus

### F1
Uses the `RANK()` analytic (window) function, partitioned by `enrollment_date` and ordered by `gpa DESC`, to rank students by GPA within each enrollment-date cohort.

[what you ran / what you saw]
