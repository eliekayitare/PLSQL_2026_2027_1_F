# PL/SQL Assignment 2

## What is inside the assignment

**Section A (SQL queries):** A1 shows a report for every department with its employee count, total salary, average salary and number of courses. A2 lists only the departments whose salary total is higher than their budget.

**Section B (variables):** B1 declares and prints a course name, credits, a date and a Boolean value. B2 fetches the Machine Learning course using `%TYPE`. B3 fetches an employee using `%ROWTYPE` and works out her years of service.

**Section C (IF / ELSIF / ELSE):** C1 checks an employee's commission and total earnings. C2 checks how full a course is. C3 checks a student's age and the year he enrolled.

**Section D (CASE):** D1 converts a score into a letter grade. D2 gives a department a building code and a budget status. D3 gives an employee a rank from their job title.

**Section E (loops):** E1 uses a basic LOOP to add courses until 15 credits are reached and calculates tuition. E2 uses a WHILE loop to make a salary report for Computer Science. E3 uses a FOR loop to show the performance of students 1001 to 1010.

**Section F (employee profile report):** One block that prints a full report for Tom Engineer. It shows his years of service, pay grade, raise decision and how he compares with his department colleagues.

**Section G (SQL vs PL/SQL):** The E2 report is rebuilt with one plain SQL query. Plain SQL is preferred for reporting because it is faster than looping row by row. Joining employees and courses in one query also gives wrong totals, because every employee row gets repeated for every course.

##  step on how to run

1. Open Oracle SQL Developer and connect to the `Lecturer` schema.
2. Run `SET SERVEROUTPUT ON;` so the printed output shows.
3. Run each query or block in the worksheet.
4. Read the results in the Script Output panel.


- `20251SEN247_Umunyehirwe_Jehovah_jireh_aminah_assignment2.pdf`: the full assignment
