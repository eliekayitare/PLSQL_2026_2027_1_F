Assignment 4 (Project): The AUCA Registrar Module – Procedures and Functions

Name:HABYARIMANA NSHUTI Remy
Student id:20252SEN075
course:DATABASE DEVELOPMENT PL/SQL

Project Overview
The AUCA Registrar Module is a database application created with Oracle PL/SQL. It was designed for the purpose of managing student enrollment, registering courses, processing examination scores, and computing GPA.

Tools Used
Oracle Database
PL/SQL
SQL Plus
Git and GitHub
Question Overview

Phase 0:
The basis of the project is laid down by making a registrar log table and sequence and conducting an analysis of course capacities, GPAs, and non-credited enrollments.
Ran some baseline SQL queries to check course capacities, student GPAs, and students enrolled but awaiting grades.

Phase1:Functions
Five helper methods created:
FN_LETTEPR_GRADE
FN_STUDENT_NAME
FN_SEATS_LEFT
FN_STUDENT_AVERAGE
FN_CAN_ENROLL
These methods implement generic code for calculating grades, accessing student data, assessing seat availability, computing averages, and validating enrollment eligibility.
Phase 2:Procedures
Five stored procedures were created to automate the following primary registrar functions:
PR_LOG_ACTION
PR_ROUND_SCORE
PR_ENROLL_STUDENT
PR_RECORD_SCORE
PR_RECALCULATE_GPA
These processes take care of logging of activities, rounding off of scores, students' enrolment, validation and logging of scores, and recalculation of GPA. These processes ensure adherence to business rules of the university.
Phase 3:
PR_RECALCULATE_ALL_GPAs: Calculates GPAs of eligible students and determines the number of GPAs that have been changed and not changed.
PR_COURSE_REPORT: Prepares a course report that includes enrollment details, vacant seats, average score, and grades.
Cursor for loops, explicit cursors, and parameterized cursors were used in this phase.
Phase 4:
Integration test script was created for simulating the registration process.
The test involves testing enrollment request, recording scores, recalculating GPA, reporting on courses, and registrar log. 
The test script is concluded with ROLLBACK command to restore the database.
Challenges Faced
the course of developing this project, the following challenges were experienced during implementation of PL/SQL functions, procedures and business rules. The problems include:
 Understanding and implementing business rules.
 Handling data validation and enrollment restrictions.
 Working with PL/SQL functions, procedures, and parameters.
 Calculating student GPAs and processing records using cursors.
 Debugging compilation errors and testing different scenarios.

Lesson learned
I acquired include the use of PL/SQL functions, procedures, and business rules for data validation, automating registrar processes, and ensuring accurate student informationthat 
include:
Gained practical skills in writing and executing PL/SQL functions and procedures.
Improved understanding of cursors, loops, and procedure parameters.
Learned how to calculate student averages, assign grades, and recalculate GPAs.
Improved debugging, problem-solving, and database testing skills.

































