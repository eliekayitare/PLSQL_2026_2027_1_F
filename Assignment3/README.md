# INSY 8311 - Assignment 3: Cursors and Advanced Data Processing

Group: Umuhire Sangwa Thania (29314) & MUYANGO HIRWA Herve (29276)
Branch: `29314_29276_assignment3` 

## How to run the .sql file
1. Open SQL Developer and connect as the **lecturer** user on `XEPDB1` (schema from the install guide).
2. Open `29314_29276_assignment3.sql`.
3. Run `SET SERVEROUTPUT ON` (it is already the first line of every block).
4. Run each block on its own with **F5 (Run Script)**, one task at a time, so each output appears in the Script Output tab. Take a screenshot of each output for the PDF.
5. B1, B2 and F1 end with `ROLLBACK`, so the data stays identical to the lab setup. Blocks E1 are provided four times, one per report type (HONOURS, PROBATION, NEW_INTAKE, unknown).

## Column assumptions (check with `DESC <table>` if a block fails)
- STUDENTS(student_id, first_name, last_name, email, gpa, enrollment_date)
- COURSES(course_id, course_code, course_name, credits, department, instructor, max_students)
- ENROLLMENTS(enrollment_id, student_id, course_id, score, grade, status)
- EMPLOYEES(employee_id, first_name, last_name, department_id, salary)
- DEPARTMENTS(department_id, department_name)

If your names differ (for example a single `full_name` column), edit the matching lines only.

## A1: number of students returned
Run A1 and write the number of rows here: **28 rows**

## A2: why one query per course
The numeric FOR loop with SELECT INTO sends two separate queries to the database for every course (15 courses means 30 queries), because SELECT INTO can only fetch a single row at a time. An explicit cursor (or a cursor FOR loop) over one joined, grouped query would fetch all the courses and their enrollment counts in a single pass, which is more efficient.

## Approach
Each task uses exactly the cursor technique the question names: implicit cursor attributes for B, OPEN-FETCH-CLOSE for C and G (outer), cursor FOR loops with parameters for D and G (inner), SYS_REFCURSOR for E, and FOR UPDATE with WHERE CURRENT OF for F. Fetched rows go into %ROWTYPE records or %TYPE variables, every explicit cursor is closed (also in the EXCEPTION section), and values such as averages are calculated, not typed.

## Lessons learned
- Implicit cursor attributes must be read immediately after the DML statement.
- %ROWCOUNT counts rows fetched so far, not rows in the table.
- A cursor FOR loop opens, fetches and closes automatically, so it is safer than manual handling.
- FOR UPDATE locks rows until COMMIT or ROLLBACK, not until the cursor closes.
- One REF CURSOR variable can serve several queries when the columns match.

## Challenges faced
- Handling NULL scores (ORDER BY ... NULLS LAST, and skipping NULLs in averages).
- G1 needs figures before it can list below-average students, so the inner cursor is run in two passes.
- Making sure every task that changes data finishes with ROLLBACK.

## Submission (Git Bash)
```
cd ~/PLSQL_2026_2027_1_F
git checkout -b 29314_29276_assignment3
# copy the Assignment3 folder into the repo
git add Assignment3
git commit -m "Assignment 3: cursors and advanced data processing"
git push -u origin 29314_29276_assignment3
```
Never push to main and do not open a pull request.
