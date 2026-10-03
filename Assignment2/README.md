# Assignment 2 Review
***Names: Elissa Tuyumvire***

***Student ID: 29736***

***Group: F***

***Branch name: 29736_E Elissa_Tuyumvire_Assignment2***


## Directory Structure
Assignment2/

29736_Elissa_Tuyumvire_Assignment2.sql

29736_Elissa_Tuyumvire_Assignment2.pdf

README.md


## Introduction and Environment

Oracle SQL Developer connected to the local XEPDB1 pluggable database instance as the lecturer user.

Built and tested against the required core tables: STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS.


### Purpose of these queries and PL/SQL blocks
Designed to demonstrate thorough command of core set-based SQL recap and PL/SQL programming blocks.

### Completed Tasks

## SECTION A: SQL Recap

This section emphasizes on the sql recap to the core basics of ***PL/SQL programming blocks*** using select, joins, sum, count, round, group by and having. 

### Question to answer
 explain in two or three sentences why joining EMPLOYEES and COURSES to DEPARTMENTS in the same query would give wrong counts.

### Answer:
It is because SQL creates a Cartesian product (multiplication) of rows between employees and courses for that department. For example, if a department has 5 employees and 4 courses, the join would produce 20 rows, causing COUNT() aggregate functions to heavily inflate the numbers. Using a LEFT JOIN for employees and a correlated subquery for the course count avoids this fan-out issue.


SECTION B: 