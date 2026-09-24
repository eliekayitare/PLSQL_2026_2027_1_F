# Assignment1
## Names: Niyokwizigirwa Carmel
## ID: 29559
## My Branch name: 29559_Carmel_Niyokwizigirwa_Assignment1

Let me begin with my Submission files check which is below

## 1. Submission Files Check

The following are the files that are inside the Assignment1

### README.md 
### 29559_Carmel_Niyokwizigirwa_Assignment1.sql 
### 29559_Carmel_Niyokwizigirwa_Assignment1.pdf 

## 2. Project Overview and Summary

This repository contains the solution for Assignment 1: SQL Mastery. The objective of this assignment is to demonstrate proficiency in core SQL concepts using set-based operations before advancing into PL/SQL programming constructs (such as procedures, triggers, and cursors). 

The assignment covers operations across five relational schema tables (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS):

### Section A (Filtering, Sorting, and Expressions): 
Practicing WHERE, ORDER BY, CASE conditional expressions, and string/date filters.
### Section B (Aggregation and Grouping): 
Executing multi-row summary queries using GROUP BY, aggregate functions (AVG, COUNT, MAX, MIN), ROUND, and HAVING.

### Section C (Joins):
 Connecting relational structures using INNER JOIN, LEFT JOIN, multi-table joins, self-joins, and missing-side anti-joins.

### Section D (Subqueries): 
Crafting nested SQL queries using non-correlated subqueries, correlated subqueries, and set membership checks (IN).

### Section E (Data Definition & Manipulation):
 Modifying schema definitions using ALTER TABLE, executing conditional updates (UPDATE), verifying rows prior to deletion (DELETE), and creating database views (CREATE VIEW).

### Section F (Bonus):
 Advanced analytical queries using window functions (RANK() / DENSE_RANK() OVER (...)).

 ## 3. Testing and Verification 
 Below is a detailed record describing how each section and query was executed and verified 
 ### Section A: Filtering, Sorting, and Expressions
 #### A1 (GPA Filtering): 
 I was selecting the names of the students and their emails according to those with 3.5 gpa and higher using desc
 #### A2 (Department Filter): 
 i was selecting course names,course code and instructor where department = 'Computer Science' and credits = 4. 
 #### A3 (CASE): 
 i was using CASE to classify students according to their GPA
 #### A4 (Date ): 
 i used filters for email LIKE '%@email.com' and enrollment_date >= TO_DATE('2024-01-01', 'YYYY-MM-DD'). 
 ### Section B: Aggregation and Grouping
 #### B1 (Department Average Salary):
  i wanted to display the average salary of the employees using ORDER BY as well and rounding it off to 2 decimal points
  #### B2 (Course Enrollment Counts): 
  i selected the courses name and shown all the students in it as well
  #### B3 (Group Filtering with HAVING): 
  I used HAVING and i shown all the courses that have more than 5 enrollments.
  #### B4 (Student Score Averages): 
  i calculated ROUND(AVG(score), 1) grouped by student name, and ensuring that  score IS NOT NULL was evaluated.
  #### B5 ( GPA ): 
  I calculated MAX(GPA), MIN(GPA), and AVG(GPA) across the entire STUDENTS table in a single in one query
  ### Section C: Relational Joins
  #### C1 (Three-Table Inner Join): 
I connected STUDENTS, ENROLLMENTS, and COURSES using Alias returning full student names, course titles, and assigned grades.
  #### C2 (Outer Join with Department Budget): 
  I joined COURSES to DEPARTMENTS on department name using a LEFT JOIN to guarantee course listings were retained even if matching department budget records were absent.
  #### C3 (Self-Join for Manager Hierarchy): 
  I joined EMPLOYEES to EMPLOYEESon and Wrapped manager names in NVL() 
  #### C4 (Anti-Join for Unenrolled Students): 
  i used a LEFT JOIN from STUDENTS to ENROLLMENTS and displayed all students who have no enrollments at all.
  #### C5 (Department Summary Join):
  I joined DEPARTMENTS to EMPLOYEES on manager_id and performed count aggregation on employee rosters to display manager names alongside total staff count per department.
   ### Section D: Subqueries
   #### D1 (Single-Column Subquery):
   I evaluated student_id  using IN  to retrieve names without explicit table join syntax.
  #### D2 (Average Score Subquery):
   I wrote a correlated subquery comparing each course's average score against (SELECT AVG(score) FROM ENROLLMENTS) to filter above-average performing courses.
  #### D3 ( Maximum Salary Subquery):
   I implemented a subquery checking salary  to identify those who earners alot per department.
  #### D4 ( NOT IN):
  I used course_id NOT IN (SELECT course_id FROM ENROLLMENTS) to return courses that currently have no registered student
   ### Section E: Data Definition & Manipulation (DDL/DML)
   #### E1 (Alter Table ): 
   I executed ALTER TABLE STUDENTS and it run.
   #### E2 (Updating my tables):
  I executed UPDATE EMPLOYEES SET salary = salary * 1.05 WHERE department = 'Engineering';. and verified updated row count.
  #### E3 ( Verification and Deletion ):
    I ran confirmation SELECT and i executed matching DELETE statement after verifying candidate rows.
#### E4 (View Creation and Inspection):
 I created view honor_roll for students with GPA >= 3.7 ordered by GPA and verified execution using SELECT * FROM honor_roll
 ### Section F: Bonus Window Functions
 #### F1 :
  I used RANK() OVER (PARTITION BY enrollment_date ORDER BY GPA DESC) to dynamically rank student academic performance relative to their enrollment date cohort.

  ## Pushing the work
 git branch
 git add -A
 git commit -m " Comment"
 git push origin 29559_Carmel_Niyokwizigirwa_Assignment1