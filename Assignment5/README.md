 Assignment 5
Registrar Module 2.0 – PL/SQL Packages

Name: Ismael Mugisha  
ID: 20251SEN180

 Project Overview and File Access

This assignment implements Registrar Module 2.0 using four Oracle PL/SQL packages: `REG_CONSTANTS_PKG`, `REG_UTIL_PKG`, `REGISTRAR_PKG`, and
`REPORT_PKG`. The packages centralize system constants, utility functions, student enrollment operations, score validation,
GPA calculations, tuition calculations, and academic reports. All project files are located in the `Assignment5/` folder. 
To access the implementation, open the numbered SQL scripts in SQL Developer and execute them in order, starting with `01_setup_and_baseline.sql` 
and ending with `07_package_management.sql`. The folder also contains this README and the assignment PDF report.


 Implementation and Testing

The packages were developed and compiled in Oracle SQL Developer using the `LECTURER@XEPDB1` connection. Their functionality was verified 
through integration tests P1–P15, covering enrollment rules, duplicate prevention, course capacity, GPA requirements, score validation and 
rounding, GPA recalculation, tuition calculations, session counters, package privacy, and transaction rollback. All 15 tests passed. 
Package dependencies, compilation status, and source objects were also checked. Finally, the old standalone Assignment 4 procedures and functions 
were removed after confirming that the new packages did not depend on them.

 Challenges and Solutions

During testing, we encountered differences between the existing database data and some expected test conditions. For example, student 1049 was 
initially Active and already enrolled, while ENG101 had available seats. We temporarily changed the student's status to Inactive and reduced 
ENG101's capacity to create the required P4 and P5 test conditions. We also corrected an initial grade distribution query because the `COURSES` 
table uses a `DEPARTMENT` column rather than `DEPARTMENT_ID`. After testing, we executed `ROLLBACK` and verified that the original database state 
was restored, with 75 enrollments, zero test log entries, student 1049 Active, and ENG101 capacity restored to 35.

