# Assignment 1 

## 1. Overview

This folder contains the SQL solutions for **INSY 8311 – Database Development with PL/SQL, Assignment 1: SQL Mastery**.

The assignment uses the existing Oracle **XEPDB1** database schema containing:

- `STUDENTS`
- `COURSES`
- `ENROLLMENTS`
- `EMPLOYEES`
- `DEPARTMENTS`

The SQL file contains Sections **A–F**, including filtering, aggregation, joins, subqueries, DDL/DML, and the bonus window-function query.

> **Important:** The assignment requires the README to describe your own testing process. Before submitting, replace/add the testing observations below with what you actually observed when running the queries on your database.

---

## 2. Requirements

Before running the SQL file, make sure you have:

1. Oracle Database installed and running.
2. The `XEPDB1` pluggable database available.
3. The assignment database schema already installed.
4. Access to the lecturer/schema user containing the five assignment tables.
5. Oracle SQL Developer, SQL*Plus, or another Oracle-compatible SQL client.

The expected assignment schema contains approximately:

- 50 students
- 15 courses
- 90 enrollments
- 40 employees
- 6 departments

---

## 3. Connect to the Database

Open **Oracle SQL Developer**.

Create or select a connection using the credentials supplied for the assignment.

Use:

```text
Username: <your database username>
Password: <your database password>
Hostname: <your database host>
Port: 1521
Service Name: XEPDB1
```

> Replace the placeholders with the actual credentials and connection details provided by your lecturer.

After connecting, confirm that the correct schema is selected.

---

## 4. Verify the Tables

Before running the assignment queries, check that the required tables exist.

Run:

```sql
SELECT table_name
FROM user_tables
WHERE table_name IN (
    'STUDENTS',
    'COURSES',
    'ENROLLMENTS',
    'EMPLOYEES',
    'DEPARTMENTS'
)
ORDER BY table_name;
```

You should see the five required tables.

You can also check the approximate number of records:

```sql
SELECT COUNT(*) AS student_count FROM students;

SELECT COUNT(*) AS course_count FROM courses;

SELECT COUNT(*) AS enrollment_count FROM enrollments;

SELECT COUNT(*) AS employee_count FROM employees;

SELECT COUNT(*) AS department_count FROM departments;
```

The results should correspond approximately to the assignment's expected dataset.

---

## 5. Open the SQL File

Open the `.sql` file supplied in this assignment folder.

The queries are organized in the same order as the assignment:

```text
SECTION A – Filtering, Sorting, and Expressions
SECTION B – Aggregation and Grouping
SECTION C – Joins
SECTION D – Subqueries
SECTION E – Data Definition & Manipulation
SECTION F – Bonus
```

Each query should be run against the same Oracle database connection.

---

## 6. Run Sections A–D

Sections A through D mainly contain `SELECT` statements.

In SQL Developer:

1. Open the SQL file.
2. Select the required query or section.
3. Press **F9** to run the selected statement, or use **Run Statement**.
4. Check the results in the query result window.
5. Confirm that the returned columns and ordering match the assignment question.

You can test the queries individually instead of running the entire file at once.

This makes it easier to identify which query produces an error.

---

## 7. Run Section E Carefully

Section E contains statements that modify the database.

These include:

- `ALTER TABLE`
- `UPDATE`
- `SELECT` for checking rows before deletion
- `DELETE`
- `CREATE VIEW`
- `SELECT * FROM honor_roll`
- `COMMIT`

### E1 – Add `advisor_id`

Run the `ALTER TABLE` statement once:

```sql
ALTER TABLE students
ADD advisor_id NUMBER REFERENCES employees(employee_id);
```

Do **not** execute this statement repeatedly.

If the column already exists, Oracle will return an error because the column has already been added.

### E2 – Update Engineering salaries

The query increases Engineering salaries by 5%.

Before committing, verify the affected rows if desired:

```sql
SELECT first_name, last_name, department, salary
FROM employees
WHERE department = 'Engineering';
```

Then run the assignment's `UPDATE` statement.

### E3 – Check before deleting

The assignment specifically requires the `SELECT` equivalent to be run before the `DELETE`.

First run:

```sql
SELECT enrollment_id, student_id, course_id, grade, score, status
FROM enrollments
WHERE status = 'Active'
AND grade = 'C'
AND score < 73;
```

Review the rows returned.

Then run the corresponding `DELETE` statement.

### E4 – Create and test the view

Run the `CREATE VIEW honor_roll` statement.

Then check it using:

```sql
SELECT * FROM honor_roll;
```

If the view already exists from an earlier test, do not blindly run `CREATE VIEW` again. Remove/recreate the existing view only when appropriate for your testing environment.

---

## 8. Run Section F – Bonus

The final query uses the `RANK()` window function.

Run it after the other sections:

```sql
SELECT first_name || ' ' || last_name AS full_name,
       enrollment_date,
       gpa,
       RANK() OVER (
           PARTITION BY enrollment_date
           ORDER BY gpa DESC
       ) AS gpa_rank
FROM students
ORDER BY enrollment_date, gpa_rank;
```

The ranking restarts for every distinct `enrollment_date`.

---

## 9. Important Execution Order

For a clean first-time execution, use this order:

```text
1. Connect to XEPDB1
2. Verify the five tables
3. Run Section A
4. Run Section B
5. Run Section C
6. Run Section D
7. Run Section E1
8. Run Section E2
9. Run the E3 SELECT
10. Run the E3 DELETE
11. Run Section E4
12. Check the honor_roll view
13. Run Section F
14. COMMIT the Section E changes
```

Sections A–D and F are read-only queries. Section E changes the database.

---

## 10. Running the Whole SQL Script

If the complete SQL file is ready and you understand that Section E modifies the database:

1. Connect to the correct Oracle schema.
2. Open the `.sql` file in SQL Developer.
3. Use **Run Script (F5)** if you want to execute the script as a script.
4. Review the Script Output for errors.
5. Check the result sets and object-creation messages.
6. Confirm that the final `COMMIT` executes successfully.

For safer testing, execute the statements section-by-section first.

---

## 11. Common Problems

### ORA-00942: table or view does not exist

The connection is probably using the wrong schema, or the assignment tables have not been installed.

Check:

```sql
SELECT USER FROM dual;
```

Then confirm the required tables exist.

### ORA-01430: column being added already exists

The `advisor_id` column was already created.

Check:

```sql
SELECT column_name
FROM user_tab_columns
WHERE table_name = 'STUDENTS'
AND column_name = 'ADVISOR_ID';
```

Do not execute the `ALTER TABLE` statement again if the column already exists.

### View already exists

If `HONOR_ROLL` already exists because it was created during an earlier test, check the existing view before recreating it.

```sql
SELECT view_name
FROM user_views
WHERE view_name = 'HONOR_ROLL';
```

### Unexpected results

Check that:

- You are connected to `XEPDB1`.
- You are using the correct schema.
- The original assignment data has not been unintentionally modified.
- Section E has not already been executed.
- The query was executed exactly as intended.

---

## 12. My Testing Record

Complete this section **after actually testing the SQL on your own database**.

### Environment

```text
Oracle version: __________________________
SQL client: ______________________________
Database/service: XEPDB1
Schema/user: _____________________________
Date tested: _____________________________
```

### Testing observations

Record what you actually observed:

```text
Section A:
____________________________________________________________

Section B:
____________________________________________________________

Section C:
____________________________________________________________

Section D:
____________________________________________________________

Section E:
____________________________________________________________

Section F:
____________________________________________________________
```

### Errors encountered and how I resolved them

```text
Error:
____________________________________________________________

Resolution:
____________________________________________________________
```

### Final verification

```text
All required tables were available:  YES / NO

Sections A–D executed successfully:   YES / NO

Section E tested successfully:        YES / NO

Section F executed successfully:      YES / NO

Final commit completed:               YES / NO
```

---

## 13. Submission Checklist

Before pushing the assignment branch, confirm that the `Assignment1` folder contains:

```text
Assignment1/
├── <student_id_firstname_lastname_assignment1>.sql
├── readme.md
└── <student_id_firstname_lastname_assignment1>.pdf
```

Also confirm:

- The SQL file contains comments explaining the queries.
- The queries were actually tested against the assignment database.
- The README contains your own actual testing observations.
- The PDF report is included.
- The branch follows the required naming convention.
- The work is pushed to the dedicated assignment branch.
- Nothing is pushed directly to `main`.
