# AUCA REGISTRAR

Name: Uwase Cynthia

ID: 29582

Branch: 29582_cynthia_uwase_asssignment4

# Project overview

I developed the AUCA Registrar Module as a modular PL/SQL  built on top of the university's academic schema (STUDENTS, 
I developed the AUCA Registrar Module as a modular PL/SQL  built on top of the university's academic schema (STUDENTS, COURSES, ENROLLMENTS, EMPLOYEES, and DEPARTMENTS). It is designed to prevent the problems in the assignment scenario, including duplicate enrolments, courses exceeding capacity, invalid scores such as 105, and GPA changes without an audit record.This repository implements L/SQL procedures nd triggers to automate registrar operations.

# Objectives
The main goal of this project was to replace manual database updates with a secure, rule-enforcing PL/SQL module for the AUCA registrar. I built functions and procedures to validate student eligibility, enforce course capacities, improve score rounding and GPA calculations, and automatically record every action in an audit log while leaving transaction control strictly to the caller.

# Key design decisions

I designed fn_can_enroll to return a VARCHAR2 message instead of a BOOLEAN so it can run directly inside SQL queries and provide clear rejection reasons. For score rounding, I used the formula ROUND(p_score * 2) / 2 to snap values to the nearest 0.5. I also used SQL%ROWCOUNT = 0 in pr_record_score to detect missing enrollments without extra queries, and calculated letter grades dynamically inside pr_course_report to avoid stale table data

# Testing process

I organized the project into five sequential scripts (01_setup_and_baseline.sql through 05_registration_day_test.sql) and tested each phase progressively. After verifying individual functions and batch reports, I ran the full Registration Day integration script (T1 through T15) inside a single transaction block, ending with a ROLLBACK to verify that the database cleanly returned to its original 75 enrollment rows.

# Notes and challenges

During development, I resolved an ORA-00904 error by updating pr_course_report to reference max_students instead of capacity, and fixed a check constraint failure by enforcing strict uppercase action codes in pr_log_action. I also adjusted the validation order in pr_enroll_student so missing courses return 'COURSE NOT FOUND' rather than throwing an unhandled exception.






