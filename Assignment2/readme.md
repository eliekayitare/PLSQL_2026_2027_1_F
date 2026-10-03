# Assignment 2 – PL/SQL Fundamentals

**Student:** Inema Sentama Laure  
**Student ID:** 28954  
**Course:** INSY 8311 – Database Development with PL/SQL

## 1. Introduction

This assignment focuses on PL/SQL fundamentals, including variables,
conditions, CASE statements, loops, and the use of SQL inside PL/SQL
anonymous blocks.

I completed the tasks using the Oracle XEPDB1 database and tested my
queries and PL/SQL blocks against the provided database schema.

## 2. Approach

I first verified that my Oracle database connection was working and
confirmed that the required tables were available.

For Section A, I used plain SQL to review the department data. For A1(a),
I used a LEFT JOIN between DEPARTMENTS and EMPLOYEES so that departments
without employees could still appear in the results. I also used a
correlated subquery to count the courses offered by each department.

For A1(b), I used GROUP BY to calculate the total salary for each
department and HAVING to display only departments whose total salary bill
was greater than their budget.

In B, C and D I used %TYPE for single columns and %ROWTYPE when I needed the whole row. For the CASE in D1 I check for NULL first, otherwise a missing score would not be handled properly. In C2 I check from "full" downwards so the ranges don't overlap.

E1 is a basic LOOP with EXIT WHEN. E2 is a cursor with a WHILE loop. E3 is a FOR loop from 1001 to 1010. F1 puts most of it together in one block, and the pay grade ranges are my own, they are in a comment in the code. G1 is one SQL query that should give the same numbers as E2.

## 3. Testing

I tested the queries using my LECTURER connection to the XEPDB1 database.
The queries executed successfully and produced results from my own
database.

For A1(a), I checked the department summary, including employee counts,
salary totals, average salaries, and course counts.

For A1(b), I checked the departments whose total salary bill was greater
than their budget.

## 4. Lessons Learned

I learned how LEFT JOIN can be used to keep departments in the result
even when they do not have matching employees. I also learned the
difference between WHERE and HAVING and how GROUP BY is used when
calculating aggregate values such as SUM and COUNT.

## 5. Challenges

One challenge was understanding why a department could appear with a
zero salary total. I learned that the LEFT JOIN keeps the department in
the result even when there are no matching employees, and NVL can be
used to display zero instead of NULL.
And also my terminal was not inside the repo folder, so git said "not a git repository" and I could not add or commit. I had to find the right folder and switch to my branch first

## 6. Improvements

I will improve my understanding of PL/SQL anonymous blocks, variables,
conditions, CASE statements, and loops as I complete the remaining
sections of the assignment.