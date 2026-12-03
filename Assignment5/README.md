
# AUCA Registrar Module – PL/SQL

## Student Information
- **Name:**  Mugisha Uwase Talia 
- **Student ID:**  ID: 29211
- **Course:** INSY 8311 – Database Development with PL/SQL
- **Project:** AUCA Registrar Module

## Project Description
The AUCA Registrar Module is a database application developed
using Oracle PL/SQL. It supports student registration,
course enrollment, score management, GPA calculation,
and academic reporting.

## Project Objectives
- Manage student enrollment in courses.
- Validate enrollment requests.
- Prevent duplicate course enrollment.
- Record student scores and assign letter grades.
- Recalculate student GPA.
- Generate tuition and academic reports.
- Maintain registrar activity logs.
- Organize PL/SQL code using packages.

## Database Objects
The project uses the following tables:

- STUDENTS
- COURSES
- ENROLLMENTS
- EMPLOYEES
- DEPARTMENTS
- REGISTRAR_LOG

## PL/SQL Packages

### REG_CONSTANTS_PKG
Stores shared constants used by the registrar application,
including tuition and enrollment-related values.

### REG_UTIL_PKG
Provides reusable utility functions such as:
- Letter grade calculation
- Score rounding
- Student name retrieval
- Available course seats
- Rwandan Franc formatting

### REGISTRAR_PKG
Provides registrar operations such as:
- Enrolling students in courses
- Recording scores
- Recalculating student GPA
- Printing session summaries
- Resetting session statistics

### REPORT_PKG
Provides reporting functions and procedures such as:
- Tuition calculation for a student
- Tuition calculation based on credits
- Student transcript
- Course report

## Project Files

| File | Description |
|---|---|
| 01_setup_and_baseline.sql | Setup and baseline checks |
| 02_reg_constants_pkg.sql | Constants package |
| 03_reg_util_pkg.sql | Utility package |
| 04_registrar_pkg.sql | Registrar package |
| 05_report_pkg.sql | Reporting package |
| 06_integration_test.sql | Integration testing script |
| 07_package_management.sql | Package management and verification |

## Requirements
- Oracle Database
- Oracle SQL Developer
- Access to the AUCA Registrar database schema

## How to Use
1. Connect to the correct Oracle database schema.
2. Run the setup and baseline script if required.
3. Create the package specifications and package bodies.
4. Run the integration test script after all packages compile.
5. Review package status and compilation errors.
6. Review the generated reports and registrar logs.


## REG_UTIL_PKG – Shared Functions and Overloading

The REG_UTIL_PKG package provides seven reusable functions for the Registrar Module. These functions do not modify database records and can be called from SQL SELECT statements.
The package implements:
1.	letter_grade – Converts a numeric score into a letter grade.
2.	round_score – Rounds a score to the nearest 0.5.
3.	student_name – Returns a student's full name using either a student ID or first and last names.
4.	seats_left – Calculates available course seats using either a course ID or course code.
5.	format_rwf – Formats an amount in Rwandan francs.
Overloading Explanation
Oracle selects an overloaded function based on the number and datatypes of its parameters.
 For example, student_name(NUMBER) is different from student_name(VARCHAR2, VARCHAR2). 
 Similarly, seats_left(NUMBER) is different from seats_left(VARCHAR2).
Two functions with identical names and identical parameter signatures cannot be overloaded because Oracle would not be able to distinguish which function to execute.
Testing Results
The package specification and body compiled successfully with VALID status. A SELECT query using real student, course, and enrollment records successfully tested all seven functions. 
The tests confirmed correct student names, letter grades, rounded scores, available seats, and RWF formatting.

## Testing
The project includes tests for:
- Utility functions
- Enrollment procedures
- Duplicate enrollment validation
- Score recording
- GPA recalculation
- Tuition calculations
- Student transcript
- Course reports
- Session summary

## Author
 Names :Mugisha Uwase Talia
Student ID: 29211
