# PL/SQL Assignment 2

- **Student:** Mark Rwabuneza
- **ID:** 28750
- **Database:** Oracle Database 21c XE (XEPDB1)
- **Tool:** Oracle SQL Developer (VS Code extension)

## Introduction

This assignment focused on the basic concepts of PL/SQL, including variables,
conditions, CASE statements, loops, cursors, %TYPE, %ROWTYPE, SELECT INTO,
and DBMS_OUTPUT.PUT_LINE.

I worked with the existing AUCA database schema containing Students, Courses,
Enrollments, Employees, and Departments. I tested the SQL and PL/SQL blocks
against my database and checked the output produced by each task.

### Required Tools to run the project
- Oracle Database (XE instance with pluggable database `XEPDB1`)
- SQL Client:
  - **Visual Studio Code** with the **Oracle Developer Tools for VS Code (SQL and PL/SQL)** extension, OR
  - **Oracle SQL Developer (Desktop)**

### Connection Parameters
- **Hostname:** `localhost`
- **Port:** `1521`
- **Service Name:** `XEPDB1`
- **Username:** `lecturer`
- **Password:** `AUCA2025`

---

### Step 1: Running the Assignment Script

#### Option A: Inside Visual Studio Code
1. Open the project folder in VS Code.
2. Ensure the Oracle Database Extension is connected to `XEPDB1` as user `lecturer`.
3. Open `Assignment2/28750_Mark_Rwabuneza_Assignment2.sql`.
4. Run queries selectively via `Ctrl + Enter` (Windows/Linux) or `Cmd + Enter` (macOS) to view live results in the Results Grid.

#### Option B: Inside Oracle SQL Developer
1. Launch SQL Developer and connect using the `lecturer_xepdb1` profile.
2. Select **File > Open** and load the `.sql` script.
3. Highlight any query block and press `Ctrl + Enter`.
4. To run all tasks continuously as a batch script, press `F5` (**Run Script**).

## Approach Used

### Section A — SQL Recap

**A1(a) — Department Summary**

Used a LEFT JOIN between DEPARTMENTS and EMPLOYEES so that departments
without employees could still appear in the results. I used aggregate
functions for employee numbers and another subquery to count the
courses offered by each department.

**A1(b) — Departments Over Budget**

Used GROUP BY and HAVING to compare each department's total salary bill with
its budget. The difference between the salary total and budget was used to
show the amount over budget.

---

### Section B — Variables, %TYPE, %ROWTYPE and DBMS_OUTPUT

**B1 — Variables and DBMS_OUTPUT**

Declared variables for a course name, credits, semester start date, and a
BOOLEAN value. The BOOLEAN was converted to TRUE/FALSE text before printing
because DBMS_OUTPUT.PUT_LINE cannot directly print a BOOLEAN.

**B2 — %TYPE and SELECT INTO**

Used variables based on the COURSES table columns with %TYPE and SELECT INTO
to get the details of course 110. I also checked the number of available
seats and displayed the limited-seats message when necessary.

**B3 — %ROWTYPE**

Used an EMPLOYEES %ROWTYPE variable to retrieve the complete record for
employee 22. I extracted the hire year and calculated the employee's
completed years of service.

---

### Section C — IF / ELSIF / ELSE

**C1 — Employee Commission Checker**

Retrieved employee 1 and used IF/ELSIF/ELSE conditions to classify the
employee according to salary and commission status. I also calculated the
employee's potential earnings using NVL so that a missing commission would
be treated as zero.

**C2 — Course Availability**

Retrieved course 103 and counted its current enrollments. I compared the
enrollment count with the course capacity using the 50%, 80%, and 100%
thresholds to determine its availability status.

**C3 — Student Age Check**

Calculated the age of student 1020 using MONTHS_BETWEEN and TRUNC. I then
used IF/ELSIF/ELSE to classify the student and a separate IF statement to
identify the enrollment cohort.

---

### Section D — CASE Statements

**D1 — Score to Grade**

Used a searched CASE statement to convert the score of enrollment 5 into a
letter grade. I handled NULL scores first and then compared the calculated
grade with the stored grade to check whether they matched.

**D2 — Department Building Codes**

Retrieved the Computer Science department and used a CASE statement to map
department names to their building codes. I also used a CASE expression
inside the output to classify the department budget.

**D3 — Job Title Rank**

Used a searched CASE statement to assign a rank and title based on the
employee's job title. I then used an IF statement to determine promotion
eligibility based on the assigned rank and salary.

---

### Section E — Loops

**E1 — Tuition Fee Calculator**

Used a basic LOOP to process courses starting from course 101. The loop
continued adding credits and calculating tuition until the total reached at
least 15 credits.

**E2 — Department Salary Report**

Used an explicit cursor together with a WHILE loop to process Computer
Science employees. During each iteration I calculated the salary total,
average, high and low earner counts, and tracked the highest-paid employee.

**E3 — Academic Performance Table**

Used a numeric FOR loop to process students 1001 to 1010. For each student,
I retrieved the GPA and enrollment count, assigned an academic performance
label, classified the course load, and maintained counters for each
performance category.

---

### Section F — Combined Challenge

**F1 — Employee Profile Report**

Combined several PL/SQL concepts into one block for employee 5. I used
%ROWTYPE for the employee record, IF/ELSIF for service classification, CASE
for the pay grade, an IF statement for the raise rule, and a FOR loop to
compare the employee with other employees in the same department.

---

### Section G — SQL

**G1 — E2 SQL Version**

Reproduced the E2 salary report using a single SQL query. I used conditional
aggregation to count high and low earners and an Oracle aggregate technique
to obtain the name of the highest-paid employee.

The SQL results were compared with the E2 procedural results to verify that
both approaches produced the same figures.

---

## Challenges Faced

- One challenge was understanding the difference between variables that
  store values and variables declared with %TYPE or %ROWTYPE.

- I initially had some problems with CASE ranges because overlapping
  boundaries such as 3.5–3.7 and 3.7–3.8 can cause unexpected results.
  I solved this by making the boundaries explicit.

- Another challenge was keeping track of variables inside loops, especially
  the enrollment count used to classify each student's course load.

- I also had to pay attention to the difference between `WHEN` in a CASE
  statement and `WHERE` in a SQL statement.

- I started the assignment before we had the CURSOR class and was challenged by it.

## What I Learned

- I learned how PL/SQL can combine normal SQL statements with programming
  logic.

- I learned how to declare variables using %TYPE and %ROWTYPE instead of
  manually choosing their data types.

- I became more comfortable using IF/ELSIF/ELSE and CASE statements for
  decision making.

- I learned how different loop types are used for different situations,
  including basic LOOP, WHILE, and FOR loops.

- I learned how cursors can be used to process several database records
  one at a time.

- I also learned that checking the output carefully is important because
  a PL/SQL block can run successfully while still producing logically
  incorrect results.

## Conclusion

This assignment helped me understand how PL/SQL can be used to process
database information procedurally. It also gave me practical experience
combining SQL queries with variables, conditions, CASE statements, loops,
cursors, and output formatting.