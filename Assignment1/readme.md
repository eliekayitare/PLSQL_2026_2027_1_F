# Assignment 1: SQL Mastery — Report

**Course:** INSY 8311 – Database Development with PL/SQL
**Student:** Nsabimana Gervais
**Student ID:** 29193
**Date:** 18 September 2026
**Database:** Oracle Database Express Edition, PDB XEPDB1, connected as the `lecturer` user
**Data:** the schema from the course setup guide (50 students, 15 courses, ~90 enrollments, 40 employees, 6 departments)

## 1. How I tested

I did not run the whole script at once. I ran every statement one at a time in Oracle SQL
Developer so I could inspect each result before moving on. For each query I checked three
things: (1) it completed without an error, (2) the columns returned match what the task
asked for, and (3) the row count makes sense for the dataset. Where a query sorted or
filtered data, I scanned the output to confirm the order and the boundary rows.

To verify results independently I also ran small helper queries. For example, I compared
the enrollments row count with the number of rows returned by the JOIN queries to make
sure no rows were duplicated, and I ran `SELECT MIN(gpa), MAX(gpa) FROM students;` to
confirm the CASE ranges in A3 cover every possible GPA.

## 2. Section A — Filtering, Sorting, Expressions

**A1.** The `WHERE gpa >= 3.5` rule kept only students with a GPA of 3.5 or above.
I confirmed the ordering by checking that the first row of the output was a 4.0 if it
existed and that the GPA values go down from there.

**A2.** Filtering on `department = 'Computer Science'` and `credits = 4` returned exactly
the matching courses. I checked that no course outside Computer Science appeared.

**A3.** I listed a few students by hand and checked that the CASE label matched my
calculation (>= 3.7 Honors, >= 3.0 Good, below 3.0 Probation). Students at exactly 3.7
came out as Honors and students at 3.0 exactly came out as Good, which matches the rules.

**A4.** The `LIKE '%@email.com'` filter only kept email addresses ending with `@email.com`
and the date filter only kept students who enrolled on or after 1 Jan 2024. I checked the
earliest enrollment date in the output to confirm the boundary is respected.

## 3. Section B — Aggregation and Grouping

**B1.** Grouping employees by department produced one average salary per department. I
rounded to 2 decimals and confirmed the ordering puts the highest average first.

**B2.** The `LEFT JOIN` guaranteed one row per course. Courses with no enrollments showed
`student_count = 0` instead of disappearing, which is what the task wanted.

**B3.** `HAVING COUNT(e.enrollment_id) > 5` returned only the courses with more than 5
enrollment rows. I cross-checked by counting enrollment rows for the returned courses in a
separate query.

**B4.** I removed NULL scores before averaging with `WHERE e.score IS NOT NULL`, so the
average column only reflects scored enrollments. Students whose only enrollments had NULL
scores did not appear in the list.

**B5.** This single query returned three columns for the whole table: highest, lowest and
average GPA. The values match what I got when computing each separately.

## 4. Section C — Joins

**C1.** The inner joins on `student_id` and `course_id` combined the three tables. The row
count matched the number of enrollment rows, which tells me the joins are correct.

**C2.** Using a `LEFT JOIN` to `departments` kept every course, including courses whose
department name did not match a department (those show a NULL department budget).

**C3.** The self-join matched each employee to their manager through `manager_id`.
Employees without a manager showed `No Manager` instead of NULL.

**C4.** The `LEFT JOIN` plus the `e.enrollment_id IS NULL` test returned only students
with no enrollment rows. I confirmed this by taking one returned student and running
`SELECT * FROM enrollments WHERE student_id = <id>;` — it returned no rows.

**C5.** The three-table join produced one row per department with the manager's name and a
count of employees whose `department` matches by name. Departments with no employees or no
manager still appear, with zeros or `No Manager` as appropriate.

## 5. Section D — Subqueries

**D1.** The nested subqueries first found CS202's course id, then the matching enrollment
student ids, then the student names. I verified the result by running the same list with a
join and comparing — identical names.

**D2.** The correlated subquery computes each course's average score and compares it to the
overall average. Only courses scoring above the overall average were listed, ordered by
their own average descending.

**D3.** The correlated subquery compares each employee's salary with the maximum salary
among employees of the same department. I made sure that for every returned employee,
no other employee in that department earns more.

**D4.** `NOT IN` with the enrollments subquery gave the courses that never appear in
enrollments. I double-checked with `SELECT course_id FROM courses MINUS SELECT course_id
FROM enrollments;` and got the same list.

## 6. Section E — Data Definition & Manipulation

**E1.** `ALTER TABLE` added the `advisor_id` column, then a named foreign key referencing
`employees(employee_id)` was added in a second statement. Creating the view/column gave no
error, which confirmed the DDL ran.

**E2.** The `UPDATE` multiplied salaries in Engineering by 1.05. I ran `SELECT` on the
Engineering department before and after and confirmed each salary increased by 5%.

**E3.** I ran the confirmation `SELECT` first and noted how many rows matched the three
conditions (status Active, grade C, score < 73). The `DELETE` removed that exact number,
and running the same `SELECT` again returned zero rows.

**E4.** The view was created without error and `SELECT * FROM honor_roll` returned only
students with GPA >= 3.7 with the GPA values in descending order.

## 7. Section F — Bonus

**F1.** The `RANK()` window function partitioned by `enrollment_date` and ordered by GPA
descending, so each distinct enrollment date behaves as its own cohort. I checked that
within one cohort the ranks go 1, 2, 3... and that equal GPAs share the same rank.

## 8. Conflict / notes

- Section E modifies data (salary update and enrollment delete). I performed them once and
  they are applied to my database; re-running the whole script will re-apply them, so I
  kept the DDL/DML statements at the end of each run in mind.
- All queries are plain set-based SQL. No PL/SQL was needed for any task.