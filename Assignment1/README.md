ASSIGNMENT 1 — SQL Mastery (Database Development with PL/SQL)

Inema Sentama Laure
ID: 28954
Course: INSY 8311 – Database Development with PL/SQL
Database: Oracle Database (XEPDB1 Pluggable Database)

---

## Introduction

This is my SQL script for Assignment 1. I worked in Oracle SQL Developer using the XEPDB1 pluggable database, with five tables: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS. The assignment moved from basic filtering all the way to joins, subqueries, data manipulation, a view, and a window function, so it covers pretty much everything we've done so far in the course.

The tables I worked with:
* STUDENTS – student info, GPA, enrollment dates
* COURSES – course catalog, department, credits
* ENROLLMENTS – links students to courses, has grades and scores
* EMPLOYEES – staff info, salary, manager, department
* DEPARTMENTS – department names, manager, budget

---

## How to run it

I ran everything in Oracle SQL Developer.

1. Open SQL Developer and connect to the database:
   * Connection name: Oracle_XEPDB1
   * Username: lecturer (or whichever user you were given)
   * Password: your own password
   * Connection type: Basic
   * Hostname: localhost
   * Port: 1521
   * Service name: XEPDB1
2. Click Test, then Connect once it succeeds.
3. Open the .sql file (File > Open).
4. Make sure Oracle_XEPDB1 is selected in the connection dropdown at the top right of the worksheet.
5. To run the whole script at once, press F5. To run just one query, highlight it and press Ctrl+Enter (Cmd+Enter on Mac).

You can also run it from the command line with SQL*Plus:
```bash
sqlplus lecturer/your_password@localhost:1521/XEPDB1
```

---

## Section A – Filtering, Sorting, Expressions

**A1** – Students with GPA >= 3.5, ordered highest to lowest.

**A2** – Computer Science courses that are worth 4 credits.

**A3** – Used a CASE expression to sort students into Honors, Good, or Probation based on GPA.

**A4** – Students whose email ends in email.com and who enrolled on or after Jan 1, 2024.

What I learned here: how to filter with WHERE, stack conditions with AND, sort with ORDER BY, and build categories with CASE. Also got more comfortable with Oracle's DATE literal syntax.

Challenge: getting the AND conditions right in A4 took a couple of tries — I kept forgetting that both conditions need to be true at the same time for a row to show up.

## Section B – Aggregation and Grouping

**B1** – Average salary per department (AVG + ROUND), ordered by average salary.

**B2** – Enrollment count per course using LEFT JOIN + COUNT, including courses with zero enrollments.

**B3** – GROUP BY + HAVING to find courses with more than 5 enrollments.

**B4** – Average enrollment score per student, rounded to 1 decimal.

**B5** – MAX, MIN, and AVG GPA across all students.

What I learned: the difference between WHERE and HAVING — WHERE filters rows before grouping, HAVING filters the groups afterward. Also why LEFT JOIN matters when you don't want to lose rows that have no match.

Challenge: B2 confused me at first because I didn't realize the grouping happens on the course first, and then COUNT is calculated per group — once that clicked it made more sense.

## Section C – Joins

**C1** – INNER JOIN across STUDENTS, ENROLLMENTS, COURSES to show student name, course, and grade.

**C2** – LEFT JOIN so every course shows up with its department's budget, even if there's no matching department.

**C3** – Self join on EMPLOYEES to pair each employee with their manager, using NVL() to show "No Manager" instead of a blank.

**C4** – LEFT JOIN to find students with no enrollment records at all.

**C5** – LEFT JOINs to show each department, its manager, and how many employees are in it.

What I learned: joins let you pull related info from different tables, and a self join works when a table has a relationship with itself (employee → manager).

Challenge: C3 was the trickiest — using the same table twice with two aliases (emp and em) and keeping track of which one meant "employee" and which one meant "manager" took some getting used to.

## Section D – Subqueries

**D1** – Subquery to find students enrolled in CS202 (PL/SQL Programming).

**D2** – Correlated subquery comparing each course's average score to the overall average.

**D3** – Correlated subquery to find the top-paid employee in each department.

**D4** – NOT IN subquery to find courses that have never had an enrollment.

What I learned: the difference between a regular subquery and a correlated one — a correlated subquery re-runs for every row of the outer query because it references that row.

Challenge: D3 was hard to wrap my head around at first, since the inner query keeps referring back to the outer row (e.g. comparing ep.department to emp.department). I had to slow down and trace through it manually before it made sense.

## Section E – Data Definition and Manipulation

**E1** – ALTER TABLE to add an advisor_id column to STUDENTS, with a foreign key to EMPLOYEES(employee_id).

**E2** – UPDATE to give every Engineering employee a 5% raise.

**E3** – Checked what would be deleted first with a SELECT using the same conditions, then ran the DELETE on those enrollment records.

**E4** – Created the honor_roll view for students with GPA >= 3.7, then queried it with SELECT * FROM honor_roll.

What I learned: how foreign keys enforce referential integrity, and that a view basically saves a query so you can treat it like a table later.

Challenge: I was honestly a bit nervous running UPDATE and DELETE since they change real data — that's why I got in the habit of running the SELECT version first to double check exactly which rows would be affected before deleting anything.

## Section F – Bonus (Window Functions)

**F1** – Used RANK() to rank students by GPA within each enrollment-date cohort, partitioning by enrollment_date and ordering by GPA descending.

What I learned: window functions let you calculate things across a group of rows without collapsing them into one row the way GROUP BY does — so you still see every student, just with a rank attached.

---

## Testing

I ran everything section by section in SQL Developer using the lecturer login on XEPDB1, checking the output after each query. For the SELECT queries I checked that filtering, sorting, grouping, and joins actually matched what the question was asking for. For E2 and E3, I ran a SELECT with the same WHERE conditions first so I could see exactly which rows would be changed or deleted before actually running UPDATE or DELETE.

## Conclusion

Overall this assignment helped me get a lot more comfortable with SQL and gave me a good base for PL/SQL later on. I went from basic SELECT/WHERE/ORDER BY to joins, subqueries, correlated subqueries, data manipulation, a view, and a window function. The biggest lesson for me was learning to slow down with correlated subqueries and self joins, and to always double-check with SELECT before running UPDATE or DELETE.