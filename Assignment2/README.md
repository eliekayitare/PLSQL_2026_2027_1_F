# INSY 8311 – Assignment 2: PL/SQL Fundamentals (Variables, Conditions, Loops)

**Student Name:** Munezero Sandra
**Student ID:** 28759

**Date:** 02nd/10/2026

##

## **Approach used**

I first used plain SQL in section A to review the department data and calculate employee and salary summaries

For the PL/SQL sections I used blocks with DBMS_OUTPUT.PUT_LINE to display the results

I used %TYPE and %ROWTYPE when working with values from table columns and IF/ELSIF/ELSE and CASE statements for decision making and different loops for repetitions

Specifically, for E2 I used an explicit cursor with a WHILE loop to process the Computer Science employees one at a time and the loop calculated the total salary, average salary, number of high earners, number of low earners and highest paid employee

For question G1, I used one plain SQL query with aggregate functions and conditional aggregation to produce the same salary report as question E2

## **Lessons Learned**

- **PL/SQL extends SQL by adding features such as variables, conditions and loops**
- **%TYPE allows a variable to use the same data type as a table column**
- **%ROWTYPE can store an entire row from a table**
- **SELECT INTO is used to retrieve database values into PL/SQL variables**
- **An explicit cursor allows rows to be fetched and processed individually**
- **PL/SQL is useful when individual records need to be processed with procedural logic while plain SQL can be more direct for summary reports**

## **Challenges Faced**

**I initially fetched only once before the loop so cs_cursor%FOUND never changed and the loop kept repeating so I added a second FETCH at the end of the loop and fixed it**

**My salary and currency values initially printed as plain numbers so I used a format mask to add thousands separators and match the required output format**

## **Explanation on question A1(a)**

Joining EMPLOYEES and COURSES to DEPARTMENTS in the same query would give wrong counts because each employee row gets paired with every matching course row and multiplying the result set. So having the Computer Science department with has 15 employees and 10 courses would produce 15 × 10 = 150 rows instead of 15 meaning COUNT(employee_id) would wrongly report 150 employees and SUM(salary) would add each employee's salary 10 times. This is why Task A1(a) uses a correlated subquery, it keeps the employee count and salary totals accurate while still returning the correct course count for each department
