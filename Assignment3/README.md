# README: REPORT

## Introduction

In this assignment, we worked together to write and test SQL and PL/SQL solutions for tasks A1 to G1 using Oracle SQL Developer. We used the database tables STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS. This README explains the steps we followed to prepare the database, write the queries and PL/SQL blocks, and run the script to check the results.

## Section A: Recap of Previous Chapters

**A1:** The query returned 28 students.

**A2:**the loop runs two SELECT INTO queries on every pass, and SELECT INTO fetches only one row, so every course needs its own queries (about 30 for 15 courses). An explicit cursor (C1) or a cursor FOR loop (D1) over one joined query with GROUP BY would do the same work in a single pass.

## 1. Getting Ready

Before writing the solutions, we opened Oracle SQL Developer and connected to our database. We enabled DBMS Output by going to **View > DBMS Output**, clicking the green **+**, and selecting our database connection. This allowed us to see the messages printed by the PL/SQL blocks.

We checked whether the main tables contained data by running these queries:

```sql
SELECT COUNT(*) FROM students;
SELECT COUNT(*) FROM courses;
SELECT COUNT(*) FROM enrollments;
SELECT COUNT(*) FROM employees;
SELECT COUNT(*) FROM departments;
```

We also checked the column names we needed for the assignment. For example, we used `first_name`, `last_name`, `gpa`, and `enrollment_date` from STUDENTS; `course_code`, `credits`, `department`, `instructor`, and `max_students` from COURSES; `score`, `grade`, and `status` from ENROLLMENTS; and salary and department information from EMPLOYEES.

## 2. How We Structured the PL/SQL Blocks

For the PL/SQL tasks, we followed the normal structure of an anonymous PL/SQL block:

1. We used `SET SERVEROUTPUT ON` to display messages printed by the blocks.
2. We used `DECLARE` to define the variables and cursors needed for each task.
3. We used `BEGIN` to write the statements that performed the required operations.
4. We ended each block with `END;` followed by `/` on a separate line.
5. We used `NUMBER` for counters and calculations, and `%TYPE` or `%ROWTYPE` when variables needed to match a database column or row.
6. For tasks that changed data, B1, B2, and F1, we used `ROLLBACK` to undo the changes after testing.

## 3. Steps We Followed to Write Each Task

### A1: SQL Query

For A1, we wrote a normal SQL query without a PL/SQL block.

1. We combined the student's first and last names to display the full name.
2. We used `COUNT(score)`, `ROUND(AVG(score), 1)`, and `MAX(score)` to calculate the number of graded courses, average score rounded to one decimal place, and highest score.
3. We joined STUDENTS and ENROLLMENTS using `student_id`.
4. We used `WHERE score IS NOT NULL` so that only graded enrollments were counted.
5. We grouped the results by student ID and name.
6. We used `HAVING AVG(score) >= 85` to keep students whose average score was at least 85.
7. We used `RANK() OVER (ORDER BY AVG(score) DESC)` to rank students according to their average scores.
8. We ordered the results by rank and checked how many students the query returned.

### A2: PL/SQL Fundamentals Without Cursors

For A2, we used a numeric `FOR` loop to process course IDs from 101 to 115. We did not use an explicit cursor or cursor FOR loop in this task.

1. We declared variables for the course code, credits, maximum capacity, number of enrolled students, fill rate, demand label, and counters.
2. We used `%TYPE` for variables that corresponded to columns in the COURSES table.
3. We wrote `FOR i IN 101..115 LOOP` to process the course IDs.
4. Inside the loop, we used `SELECT INTO` to retrieve the course details.
5. We used a second `SELECT COUNT(*) INTO` statement to count the enrollments for each course.
6. We calculated the fill rate by dividing the number of enrolled students by the maximum capacity, multiplying by 100, and rounding to one decimal place.
7. We used a `CASE` statement to classify each course as Low Demand, Moderate Demand, or High Demand.
8. We used `IF`, `ELSIF`, and `ELSE` statements to increase the appropriate demand counter.
9. We handled missing courses using `NO_DATA_FOUND` so the loop could continue.
10. We printed the details for each course and displayed the three demand totals after the loop.

### B1: Implicit Cursor and UPDATE

For B1, we wrote an `UPDATE` statement to mark graded enrollments in Mathematics courses as completed.

We used a subquery on the COURSES table to identify the Mathematics courses instead of typing the course IDs manually. Immediately after the update, we checked `SQL%FOUND` and `SQL%ROWCOUNT` to determine whether any rows were updated and to display the number of affected enrollments. We then used `ROLLBACK` and printed a message confirming that the changes had been rolled back.

### B2: Implicit Cursor and DELETE

For B2, we declared variables for the student ID and course ID and used them in a `DELETE` statement.

We checked `SQL%NOTFOUND` to determine whether a matching enrollment was deleted. Depending on the result, the block printed the appropriate message. We also included an explanation of why `SQL%ISOPEN` always returns FALSE for an implicit cursor: Oracle manages the implicit cursor automatically and closes it when the statement finishes. We used `ROLLBACK` after each test.

### C1: Explicit Cursor

For C1, we created an explicit cursor to retrieve students whose enrollment date was `2024-09-01`, ordered by GPA from highest to lowest.

We declared a record using `c_cohort%ROWTYPE`, opened the cursor, fetched the rows inside a basic loop, and stopped when `%NOTFOUND` indicated that no more rows were available. We counted the students, added their GPAs, and printed a numbered list containing each student's details. After processing the rows, we closed the cursor and displayed the total number of students and their average GPA.

--C2: Cursor Attributes

For C2, we created an explicit cursor over EMPLOYEES, ordered by salary from highest to lowest.

We used `%ISOPEN` to display whether the cursor was open or closed before opening it, after opening it, and after closing it. We fetched and displayed the top five earners, using `%ROWCOUNT` to number the rows and stop after five employees. We also explained in a code comment that `%ROWCOUNT` represents the number of rows fetched so far, not the total number of employees in the table.

--- D1: Parameterized Cursor and Course Roster

For D1, we created a cursor with the parameter `p_course_id` to retrieve the names, scores, and grades of students enrolled in a selected course.

We used an outer loop to process courses 101, 103, and 110. For each course, we displayed a heading and used a cursor FOR loop to print the student roster. We displayed “Not graded” for students whose scores were NULL. We also counted the total students and graded students, calculated the average of the graded scores, and displayed a message when a course had no enrolled students.

### D2: Staff Above Their Department Average

For D2, we used an outer cursor FOR loop to process the departments. For each department, we calculated the average salary and passed the department and average salary to a parameterized cursor.

We displayed employees earning more than their department's average salary, including their salary and how far it was above the average. If a department had no staff, the block printed “No staff in this department”. At the end, we displayed the total number of employees listed across all departments.

### E1: REF CURSOR

For E1, we declared a `SYS_REFCURSOR` variable and used conditional statements to select a report based on the value of `v_report`.

We implemented three report options:

- `HONOURS`: students with a GPA of 3.7 or above, ordered from highest GPA to lowest.
- `PROBATION`: students with a GPA below 3.0, ordered from lowest GPA to highest.
- `NEW_INTAKE`: students whose enrollment date was on or after `2024-09-01`, ordered from the most recent date.

We made sure the queries returned the same columns in the same order so that one common loop could fetch and print their results. We also handled an unrecognized report type by printing “Unknown report type” without opening the cursor. We tested all four cases and checked the corresponding output.

### F1: FOR UPDATE and WHERE CURRENT OF

For F1, we created a cursor over graded enrollments in course 101 with scores below 80. We used `FOR UPDATE OF score, grade` to allow the selected rows to be updated through the cursor.

Inside the cursor FOR loop, we increased each score by three points without allowing it to exceed 100. We used a `CASE` statement to calculate the new letter grade and `WHERE CURRENT OF` to update the current row. We printed each score change and counted the enrollments processed. Finally, we used `ROLLBACK` to undo the updates after testing.

### G1: Computer Science Course Performance Report

For G1, we wrote an explicit outer cursor to retrieve Computer Science courses in course-code order and an inner parameterized cursor to retrieve the students and scores for each course.

For every course, we reset the relevant variables, counted enrolled and graded students, calculated the score totals, and tracked the minimum and maximum scores. We calculated the average and used a `CASE` statement to assign the required performance label.

After calculating the average, we processed the students again to identify those whose scores were below the course average. We printed the required details for each course and then displayed a summary showing the number of courses processed, the course with the highest average, and the total number of students below their course averages.

## 4. How We Ran and Checked the Script

We followed these steps to run the combined SQL script in Oracle SQL Developer:

1. We opened the `.sql` script in SQL Developer.
2. We checked that the correct database connection was selected.
3. We pressed **F5 (Run Script)** to execute the script.
4. We checked the **Script Output** tab for the A1 query results and the **DBMS Output** window for messages printed by the PL/SQL blocks.
5. We reviewed the output to check whether each task produced the expected results.
6. We captured screenshots of the relevant outputs for the PDF report.

For B2, we tested the block twice: first with student 1050 and course 999, and then with student 1050 and course 105.

For E1, we tested the four report-type values: `HONOURS`, `PROBATION`, `NEW_INTAKE`, and `XYZ`. We checked that each valid value produced its corresponding report and that `XYZ` produced the message “Unknown report type”.

We ran the tasks in order from A1 to G1. For the tasks that changed data, we used `ROLLBACK` so that the test changes would not remain saved in the database.

## Conclusion

Through this assignment, we practised writing SQL queries and PL/SQL blocks using variables, conditions, loops, implicit and explicit cursors, cursor attributes, parameterized cursors, REF CURSORs, and updates with `FOR UPDATE` and `WHERE CURRENT OF`. Working together also helped us review our approach, test the solutions, and understand how different cursor techniques can be used to process database records.
