I.. Project Overview

For this assignment I aimed to design, build and test a database‑stored procedural module for the AUCA Registrar’s Office 
using Oracle PL/SQL. My main goal was to replace manual INSERT and UPDATE statements on core database tables such as students,
 courses, enrollments and departments with well‑structured functions, procedures and dynamic cursors.

To keep the institution’s standards tight and the database stable I built my system around three core principles:

Rule Enforcement: I put in place boundary checks, such as score rounding limits on capacity checks for eligibility 
and automatic recalculation of GPA.

Comprehensive Audit Logging: I made sure that every change or rejection in the database is automatically recorded in 
a REGISTRAR_LOG table complete with standard metadata, like USER and SYSDATE.
Non‑Destructive Development Workflow: I separated transaction control completely from compiled procedures letting the final 
COMMIT and ROLLBACK commands stay in test scripts so that production data stays clean and reproducible.

II. Environment Setup & Workspace Connection

Before I began writing any code I set up my local development environment and connected VS Code directly to my Oracle 
database:

Launching VS Code:
I opened Visual Studio Code and set the active workspace to the project directory that matches the Git branch structure
 (Assignment4/). This is part of Environment Setup. Ensures VS Code is ready for work.

Database Connection:
Using the Oracle Developer Tools extension in VS Code I established a connection to my pluggable database (XEPDB1) with my 
student database credentials. This connection to the Oracle database is now active.

Script Execution Strategy:
To avoid cross‑contamination and to keep compilation linear I organized my work into five SQL files (01 through 05). I ran 
each file block by block. Checked object validity in USER_OBJECTS, before proceeding. This strategy keeps the SQL files clean
 and the environment stable.

III. Phase-by-Phase Implementation & Technical Journey

Phase 0: Database Setup & Baseline Exploration (01_setup_and_baseline.sql)

In Phase 0 I set up the auditing system. Looked at the base database layout.

REGISTRAR_LOG. Sequence: I built the audit logging table that holds log_id, action, student_id, course_id, details, 
log_timestamp and logged_by. I also added an auto‑incrementing sequence, REGISTRAR_LOG_SEQ to create keys automatically.

Baseline Queries: I ran queries, on the existing students, courses, enrollments, departments and employees tables to count 
records and check schema limits.

Phase 1: Read-Only Helper Functions (02_functions.sql)

In Phase 1 I created PL/SQL functions to hold reusable calculations. To follow Rule R9 I made sure that all functions in this 
file do not change the database.

fn_letter_grade(p_score NUMBER): Turns scores into standard letter grades (

A≥90,

B≥80,

C≥70,

D≥60,

F<60).

fn_student_name(p_id NUMBER): Combines last names for clean output.

fn_seats_left(p_course_id NUMBER): Calculates remaining seats by subtracting enrollments from max_students.

fn_student_average(p_id NUMBER): Finds the numeric grade for a student across all completed courses.

fn_can_enroll(p_student_id NUMBER, p_course_id NUMBER): Checks student status, duplicate enrollments, prerequisites and seat 
availability.

Key Design Decision: I chose to have fn_can_enroll return a string such, as 'OK' 'ALREADY ENROLLED' 'STUDENT NOT ACTIVE' or 
'COURSE FULL' instead of a PL/SQL BOOLEAN. Because standard SQL cannot directly use BOOLEAN values returning string codes lets
 this logic be used easily in both PL/SQL blocks and standard SQL diagnostic scripts.

 Phase 2: Transactional Core Procedures (03_procedures.sql)

Phase 2 focused on creating the core procedures that handle data changes check boundaries and keep a record of actions.

Pr_log_action: A helper procedure that adds audit entries directly to REGISTRAR_LOG using REGISTRAR_LOG_SEQ.NEXTVAL.
Pr_round_score: This procedure takes an input and output parameter to round student scores to the 0.5.
Pr_enroll_student: This procedure checks if a student can enroll using fn_can_enroll. If the student is eligible it adds the
 enrollment. Records an ENROLL action. If not eligible it records an ENROLL_REJECTED action. Includes the exact reason for 
 rejection.
Pr_record_score: This procedure checks if the score is between 0 and 100. It calls pr_round_score calculates the letter grade
 with fn_letter_grade and updates the enrollment. If the enrollment ID is not found it catches the error with SQL%ROWCOUNT. 
 Records a SCORE_REJECTED event.
Pr_recalculate_gpa: This procedure calculates the GPA by dividing the graded average by 25 capping it at 4.00 and rounding to 
two decimal places. If the new GPA is different, from the one it updates students.gpa and records a GPA_UPDATE event.
Phase 3: Batch Processing & Departmental Reporting (04_batch_and_reports.sql)

In Phase 3 I expanded the module so it can run automated batch operations and provide reporting. The function
 pr_recalculate_all_gpas(p_min_graded NUMBER DEFAULT 1) iterates through all students using an explicit cursor FOR loop.
  It counts graded courses for each student and only calls pr_recalculate_gpa when the student has a number of graded courses
   that's equal to or greater than p_min_graded. I set up default parameter handling so that calling pr_recalculate_all_gpas()
    automatically uses p_min_graded = 1. If I pass a value such as p_min_graded => 3 the function will target only 
    upperclassmen. The function pr_course_report(p_dept_name VARCHAR2 DEFAULT NULL) generates formatted grade distribution 
    reports for each department. I designed this function with an outer cursor that fetches courses. If a department is 
    specified the cursor filters, by that department; if NULL it returns all departments. Inside an inner parameterized cursor
     called c_enrollments counts grades (A, B, C D, F) calculates averages and reports seat availability.

     Phase 4: Registration Day Integration Test (05_registration_day_test.sql) 
     
     To finish the module I made a master integration script that simulates a registration day.

Execution Workflow: The master integration script creates test conditions such as suspending student 1049 and capping 
course 115 capacity. The master integration script then loops through a set of enrollment requests with a cursor over 
UNION ALL data. The master integration script records scores, for both invalid enrollments recalculates student GPAs and
 triggers departmental reports.

Non‑Destructive Integrity: The entire test execution stays inside one block that ends with an explicit ROLLBACK. 
This guarantees that all edge‑case testing and log generation finish successfully while keeping base tables clean and 
reproducible.
