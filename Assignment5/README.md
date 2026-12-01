# Assignment 5: Registrar Module 2.0

**Name:** Aisha NIYODUSABA  
**Student ID:** 29557  
**Course:** INSY 8311 – Database Development with PL/SQL

## 1. Introduction

This project is about improving a university registrar system using Oracle PL/SQL. It helps manage student enrollment, scores, GPA calculations and academic reports.

## 2. Project Files

The project contains seven SQL files:

1. `01_setup_and_baseline.sql` – Creates the log table and displays the initial database results.
2. `02_reg_constants_pkg.sql` – Stores the constants used in the project.
3. `03_reg_util_pkg.sql` – Contains useful functions for students, grades and courses.
4. `04_registrar_pkg.sql` – Handles enrollment, scores and GPA updates.
5. `05_report_pkg.sql` – Generates tuition, transcript and course reports.
6. `06_integration_test.sql` – Tests the different package operations.
7. `07_package_management.sql` – Checks and manages the packages.

## 3. Database Tables

The project uses these tables:

- STUDENTS
- COURSES
- ENROLLMENTS
- DEPARTMENTS
- EMPLOYEES
- REGISTRAR_LOG

## 4. How to Run the Project

The SQL files should be executed in order, starting from `01_setup_and_baseline.sql` up to `07_package_management.sql`.

I used Oracle SQL Developer to write and execute the SQL and PL/SQL commands.

## 5. Testing

The project includes tests for student enrollment, score recording, GPA calculation, tuition fees, student transcripts and course reports.

The results are checked in Oracle SQL Developer.

## 6. Conclusion

Through this assignment, I learned how to create and use PL/SQL packages, write functions and procedures, handle errors and work with database transactions. I also learned how to organize database operations into different packages.