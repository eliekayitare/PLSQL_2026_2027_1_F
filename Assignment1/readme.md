# Assignment 1 
Student: Nyange Arnold | ID: 23094 | Branch: 23094_nyange_arnold_assignment1

## How I tested my work
I ran every query in Oracle SQL Developer while connected to XEPDB1 as the
lecturer user. For each question I typed the query in a SQL worksheet and ran
it with CTRL+ENTER. I checked the number of rows returned, confirmed the
columns matched what the question asked, and read through the output to make
sure the values made sense. Whenever a question asked for a specific
technique (join, subquery, HAVING), I made sure I used that technique.

## Results I observed

### Section A - Filtering, Sorting and Expressions
- A1: I filtered students by GPA with the WHERE clause and sorted with ORDER BY
  gpa DESC. I got 25 rows and the students with GPA 3.9 appeared first.
- A2: I filtered courses with two conditions using AND. I got 5 rows, all from
  Computer Science with 4 credits (CS201, CS301, CS401, CS404, CS501).
- A3: I used CASE to build the standing column. All 50 students appeared, and
  I checked some examples manually: Emma Davis showed Honors, Bob Smith Good,
  and David Green Probation.
- A4: I used LIKE to find the email.com domain and a date to keep enrollments
  from 01-JAN-2024 onwards. I got 25 rows and noticed the students who enrolled
  in 2023 were correctly left out.

### Section B - Aggregation and Grouping
- B1: I grouped employees by department and took AVG(salary). I got 5 rows and
  Mathematics had the highest average salary (82500) because departments with
  no employees like English were not shown.
- B2: I used a LEFT JOIN so every course appeared even with zero enrollments.
  I got 15 rows and English Composition showed 0 enrollments.
- B3: I added HAVING to keep only courses with more than 5 enrollments. That
  reduced the 15 rows from B2 down to 6 rows.
- B4: I joined students to enrollments, removed rows with NULL scores using
  WHERE, and rounded the average to 1 decimal. All 50 students appeared.
- B5: One row with three columns. I got highest 3.9, lowest 2.7 and average
  GPA 3.39.

### Section C - Joins
- C1: I joined enrollments to students and courses. I got 75 rows, one for
  each enrollment, each with the student's full name, course name and grade.
- C2: I used a LEFT JOIN between courses and departments. I got 15 rows and
  every course had a budget.
- C3: I joined employees to itself using manager_id. I got 40 rows and the
  department heads showed "No Manager".
- C4: I used a LEFT JOIN and filtered for NULL student_id to find students
  with no enrollments. The result was empty (0 rows) because all 50 students
  have at least one enrollment.
- C5: I joined departments twice, once for the manager and once to count
  employees. I got 6 rows, one per department. English had no manager and 0
  employees.

### Section D - Subqueries
- D1: I used two subqueries to find the CS202 course id, then the students
  enrolled in it. I got 10 rows and no JOIN was used.
- D2: I used a correlated subquery to compare each course's average score to
  the overall average. I got 9 rows.
- D3: I compared each employee's salary to the max salary of their own
  department with a correlated subquery. I got 5 rows, one top earner per
  department.
- D4: I used NOT IN with a subquery. The result was empty (0 rows) because
  every course has at least one enrollment.

### Section E - Data Definition and Manipulation
- E1: ALTER TABLE added the advisor_id column linked to employees. The output
  said "Table altered".
- E2: UPDATE multiplied the salary by 1.05 for Engineering only. It said "6
  rows updated".
- E3: I ran the SELECT first and saw the 5 rows that would be affected
  (enrollment ids 8, 20, 26, 50, 70). Then I ran the DELETE and it said
  "5 rows deleted".
- E4: I created the honor_roll view with students who have GPA >= 3.7. I then
  ran SELECT * FROM honor_roll and got 17 rows sorted by GPA descending.

### Section F - Bonus
- F1: I used RANK() with PARTITION BY enrollment_date to rank students inside
  each enrollment cohort. I got 50 rows and noticed the ranking restarted at 1
  for every different enrollment date.