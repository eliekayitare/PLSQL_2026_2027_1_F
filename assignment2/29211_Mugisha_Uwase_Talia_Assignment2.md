# INSY 8311 – Database Development with PL/SQL

## Assignment 2 – PL/SQL Fundamentals

**Name:** Mugisha Uwase Talia
**Student ID:** 29211
**Course:** INSY 8311 – Database Development with PL/SQL
**Assignment:** Assignment 2
**Database:** Oracle Database
**Branch:** `29211_Mugisha_Uwase_Talia_assignment2`

---

## 1. Introduction

This assignment focuses on PL/SQL fundamentals, including variables, `%TYPE`, `%ROWTYPE`, `SELECT INTO`, conditional statements, `CASE` statements, loops, and `DBMS_OUTPUT`.

The work was completed and tested against the university database schema containing students, courses, enrollments, employees, and departments.

---

## 2. Approach

### Section A – SQL Recap

For A1(a), I used a `LEFT JOIN` between `DEPARTMENTS` and `EMPLOYEES` so that departments without employees would still appear. I used a correlated subquery to count courses for each department and ordered the results by total salary bill in descending order.

For A1(b), I grouped employees by department and used `HAVING` to return only departments whose total salary bill was greater than their budget.

Joining `EMPLOYEES` and `COURSES` directly can create multiple combinations of employees and courses within the same department. This can cause aggregate functions such as `COUNT` and `SUM` to count duplicated rows and produce incorrect results.

### Section B – Variables, `%TYPE`, `%ROWTYPE` and `DBMS_OUTPUT`

For B1, I declared variables for the course name, credits, semester start date, and Boolean value. The Boolean value was converted to text before being displayed.

For B2, I used `SELECT INTO` with `%TYPE` variables to retrieve the required information for course 110 and checked whether the course had limited seats.

For B3, I used `employees%ROWTYPE` to retrieve the complete employee record for employee 22. I extracted the hire year and calculated the complete years of service.

### Section C – IF / ELSIF / ELSE

For C1, I retrieved employee 1 and used conditional statements to classify the employee based on salary and commission status. I also calculated total potential earnings.

For C2, I retrieved course 103, counted its enrollments, and used `IF/ELSIF` conditions to determine its availability.

For C3, I calculated the student's age using `MONTHS_BETWEEN` and classified the student according to the required age range. I also checked the enrollment year separately.

### Section D – CASE Statements and Expressions

For D1, I used a searched `CASE` statement to convert the enrollment score into a letter grade and compared the result with the stored grade.

For D2, I used a simple `CASE` statement to assign the department building code and another `CASE` expression to determine the budget status.

For D3, I used a searched `CASE` statement to assign the employee's rank number and rank title based on the job title. An `IF` statement was then used to determine promotion eligibility.

### Section E – Loops

For E1, I used a basic `LOOP` to process courses starting from course ID 101. I maintained running totals for credits and tuition and stopped when the total reached at least 15 credits.

For E2, I used a `WHILE` loop to process employees in the Computer Science department. I calculated the total salary, average salary, number of high earners, number of low earners, and highest-paid employee.

For E3, I used a numeric `FOR` loop for student IDs 1001 through 1010. I retrieved each student's GPA and enrollment count and used `CASE` statements to determine academic performance and course load.

### Section F – Combined Challenge

For F1, I combined several PL/SQL concepts into one employee profile report. I used `%ROWTYPE` to retrieve the employee record, calculated years of service, classified service status, assigned a salary pay grade, evaluated the raise condition, and used a `FOR` loop to summarize the employee's department.

### Section G – SQL Verification

For G1, I used a plain SQL query to calculate the same Computer Science salary statistics produced by E2. I compared the SQL results with the PL/SQL results to verify that the calculations agreed.

---

## 3. What I Learned

Through this assignment, I improved my understanding of PL/SQL anonymous blocks and learned how to use variables, `%TYPE`, `%ROWTYPE`, and `SELECT INTO`.

I also learned how to use `IF/ELSIF/ELSE`, `CASE`, and different loop structures to process database records. In addition, I learned the importance of avoiding incorrect joins when calculating aggregate values.

---

## 4. Challenges

One challenge was working with PL/SQL data types and ensuring that variables were compatible with the database columns.

Another challenge was handling Boolean values because `DBMS_OUTPUT.PUT_LINE` cannot directly print a Boolean variable.

I also had to carefully manage loop conditions, aggregate calculations, and formatting of salary and date values.

---

## 5. Testing

I tested the SQL and PL/SQL blocks using my Oracle database instance.

The testing included checking that:

* All required departments were returned in Section A.
* Departments without employees or courses were handled correctly.
* The required `SELECT INTO` statements executed successfully.
* Conditional statements returned the appropriate classifications.
* CASE statements produced the required results.
* Loop calculations produced the expected totals.
* The E2 Computer Science salary report agreed with A1(a).
* The G1 SQL results agreed with the E2 PL/SQL results.

I also checked the blocks for compilation errors and corrected issues encountered during testing.

---

## 6. Errors and Improvements

During testing, I corrected issues related to variable declarations, SQL queries, conditional logic, and loop processing.

An improvement for future database programming work would be to test each block independently before combining multiple PL/SQL concepts into a larger program. This makes errors easier to identify and makes it easier to verify each calculation.

---

## 7. Conclusion

This assignment improved my practical understanding of PL/SQL and demonstrated how SQL and procedural programming can be used together to process database information.

It also helped me understand the importance of testing database programs against actual data and verifying results using more than one approach.
