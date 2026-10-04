# INSY 8311: Database Development with PL/SQL

**Assignment 2: PL/SQL fundamentals (variables, conditions and loops)**

- **Student:** HIRWA KAYIHURA Kevin
- **ID:** 29019
- **Database:** Oracle Database 21c XE (XEPDB1)
- **Tool:** Oracle SQL Developer (VS Code extension)

## Files in this submission

| File                                         | Content                                                                                                      |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------ |
| `29019_hirwa_kayihura_kevin_assignment2.sql` | All queries (tasks A1 to G1), each starting with the required comment header followed by a short explanation |
| `29019_hirwa_kayihura_kevin_assignment2.pdf`  | Every query and block with a screenshot of its output                                                        |
| `README.md`                                  | This file: approach, lessons learned and challenges                                                          |

As per the instructions in the assignment pdf. As well I only put `set serveroutput on`, only once as it propagates through out the whole file. SO yeah.

## How to run

1. Download oracle 21 from official websites.
1. Connect to the XEPDB1 pluggable database with the sql starter file provided by the lecturer from the install/config guide (50 students, 15 courses, 75 enrollments, 40 employees, 6 departments). While making sure the right credentials are used to connect
1. Run `SET SERVEROUTPUT ON` once per session so `DBMS_OUTPUT.PUT_LINE` results are displayed.
1. Run the script block by block. Each anonymous block ends with `/`.

## Approach

### Section A: SQL recap

- **A1(a):** I started from `DEPARTMENTS` and used a `LEFT JOIN` to `EMPLOYEES` so that departments without employees still appear. `NVL` turns the missing totals into 0. The number of courses is a correlated subquery that compares `courses.department` with `departments.department_name`. The result is ordered by the total salary bill, highest first. I kept this output to check my E2 answer.
- **A1(b):** I used `GROUP BY` with `HAVING sum(salary) > budget` to keep only the departments that spend more than their budget, and I show the amount over budget as the difference.

**Why joining `EMPLOYEES` and `COURSES` to `DEPARTMENTS` in the same query gives wrong counts:**
One department has many employees and also many courses, and the two tables are not related to each other. Joining both to the same department row pairs every employee with every course of that department, so each employee row is repeated once per course (and each course row once per employee). `COUNT` and `SUM` then count the same rows several times and give inflated totals. Using a correlated subquery for the courses avoids this because the course count is calculated on its own.

### Section B: variables, %TYPE, %ROWTYPE and DBMS_OUTPUT

- **B1:** Declared variables for a course name, credits, a date and a boolean. The boolean is set after the `SELECT INTO`, once the credits are known. Because `DBMS_OUTPUT` cannot print a `BOOLEAN`, an `IF` converts it to the text TRUE or FALSE.
- **B2:** Used `SELECT INTO` with `%TYPE` variables for course 110 and an `IF` to print the limited seats warning.
- **B3:** Used an `employees%ROWTYPE` record for employee 22, `EXTRACT(YEAR FROM ...)` for the hire year and `TRUNC(MONTHS_BETWEEN(...) / 12)` for complete years of service.

### Section C: IF / ELSIF / ELSE

- **C1:** An `IF / ELSIF / ELSE` chain checks commission and salary in order so that exactly one message is printed. `NVL` handles the missing commission in the earnings formula.
- **C2:** Counted the enrollments of course 103 with `COUNT`, then compared the count with 50% and 80% of the capacity.
- **C3:** Calculated the age with `TRUNC(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12)`, then used one `IF` for the age group and a separate `IF` for the enrollment cohort.

### Section D: CASE

- **D1:** A searched `CASE` converts the score to a letter grade, and the computed grade is compared with the stored grade.
- **D2:** A simple `CASE` on `department_name` assigns the building code, and a `CASE` expression inside `PUT_LINE` prints the budget status.
- **D3:** A searched `CASE` on `job_title` assigns the rank number and title, followed by an `IF` for promotion eligibility.

### Section E: loops

- **E1:** A basic `LOOP ... EXIT WHEN ... END LOOP` adds one course per iteration from course 101 and stops at 15 credits or more.
- **E2:** An explicit cursor and a `WHILE emp_cursor%FOUND` loop go through the Computer Science employees. The first `FETCH` is before the loop and the second at the end of the loop body. I compared the totals with the Computer Science row of A1(a).
- **E3:** A numeric `FOR` loop over student IDs 1001 to 1010 with two `CASE` constructs (performance label and course load) and counters for each label.

### Section F: combined challenge

- **F1:** One block for employee 5 combining `%ROWTYPE`, `IF / ELSIF / ELSE`, `CASE` and a `FOR` loop, following the four steps of the task (profile, salary analysis, department summary, report). The pay grade ranges are documented in a comment above the `CASE`.

### Section G: plain SQL

- **G1:** One query returns the same figures as E2, using aggregate functions, `COUNT` over a `CASE` for the earner groups and `KEEP (DENSE_RANK FIRST ORDER BY salary DESC)` for the highest-paid employee. In practice I would use the one I used in E2, as explaining the logic is easier if you have a background in programming, and one can easily understand just by reading it.

## Lessons learned

- A variable can only be used after it has a value: a `BOOLEAN` computed in the `DECLARE` section would be evaluated before the `SELECT INTO`, so such conditions belong in the executable section.
- `%TYPE` and `%ROWTYPE` keep variables in line with the table columns, so the code does not break when a column type changes.
- The order of branches matters in `IF / ELSIF` and searched `CASE`: the first true branch wins, and `NULL` values should be handled explicitly.
- Cursor `WHILE` loops need a `FETCH` before the loop and another at the end of the loop body; forgetting the second one creates an infinite loop.
- Counting or summing in SQL (the G1 query) is simpler than doing it row by row in PL/SQL.
- Joining two one-to-many tables to the same parent multiplies rows, so one of the counts should be done in a subquery.
- As well PL is way easier than generic SQL.

## Challenges faced

- Making sure the E2 totals matched the Computer Science row of A1(A).
- Choosing and documenting the pay grade ranges in F1, and applying the raise rule on years of service and salary.
- Writing the GPA and enrollment ranges in the E3 `CASE` without leaving gaps basically imitating the exact spec from the question.

## Notes

- All values that can be derived are taken from the tables with SQL; only the IDs given in the task statements are written directly in the code.
- Screenshots of every output are going to be in the report.
