
Assignment 6 

 ID: 20251SEN180  
 Name:MUGISHA Ismael

In this assignment, I worked with Oracle database triggers to improve data validation and maintain data consistency. 
I created triggers to validate student information, check enrollment requirements, calculate grades, and prevent course 
capacity problems. I also created audit triggers to keep track of changes made to enrollment records and updated the `REPORT_PKG` 
to generate audit reports.

I tested the triggers using normal SQL INSERT, UPDATE, and DELETE statements in SQL Developer. The tests covered 
invalid student information, GPA restrictions, course capacity, score validation, automatic status changes, and maintenance mode. 
All 18 Go-Live checks passed. I also tested disabling the audit trigger and confirmed that no audit record was created while it was disabled. 
After the test, I rolled back the changes and enabled the trigger again.

At the end, I checked all triggers and packages to make sure they were ENABLED and VALID. No compilation errors were found. 
The original database records were restored after rollback, with 13 grade mismatches, zero course capacity violations, 
zero student formatting violations, and zero audit records remaining. This assignment helped me understand how triggers can protect 
database data even when users execute SQL statements directly.
