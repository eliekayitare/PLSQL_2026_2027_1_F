# Assignment 2

Name:  Uwase Cynthia

Student ID: 29582

Branch:29582_Cynthia_Uwase_Assignment2

# Introduction

This assignment was on PL/SQL fundamentals including variables, conditions, CASE statements, loops, and the use of SQL inside PL/SQL anonymous blocks.
I completed the tasks using the Oracle XEPDB1 database and tested my queries and PL/SQL blocks against the provided database schema.

# Approach

I first verified that my Oracle database connection was working and confirmed that the required tables were available.
For Section A, I used plain SQL to review the department data. For A1(a), I used a LEFT JOIN between DEPARTMENTS and EMPLOYEES so that departments without employees could still appear in the results. I also used a correlated subquery to count the courses offered by each department.
For A1(b), I used GROUP BY to calculate the total salary for each department and HAVING to display only departments whose total salary bill was greater than their budget.
In B, C and D I used %TYPE for single columns and %ROWTYPE when I needed the whole row. For the CASE in D1 I check for NULL first, otherwise a missing score would not be handled properly. In C2 I check from "full" downwards so the ranges don't overlap.
E1 is a basic LOOP with EXIT WHEN. E2 is a cursor with a WHILE loop. E3 is a FOR loop from 1001 to 1010. F1 puts most of it together in one block, and the pay grade ranges are my own, they are in a comment in the code. G1 is one SQL query that should give the same numbers as E2.

# Testing

I ran and validated every script and query  inside Oracle SQL Developer, making sure to enable server output beforehand to monitor console feedback. Each execution was checked against my local schema tables to verify that numerical computations, formatting and visual layouts matched the expected results without runtime errors.

# Lessons Learned

I learned how a LEFT JOIN keeps departments in the list even if they don't have employees yet. I also learned how to use %TYPE and %ROWTYPE so my code stays safe if the database columns change, and how to write clear conditional statements.

# Challenge

A key challenge was understanding why departments had zero salary totals until it was resolved using LEFT JOIN and NVL.
I also resolved initial Git terminal path errors by navigating to the repository folder and switching to my assignment branch.




