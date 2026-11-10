# readme file with .md extension 
#NAME: SEZERANO Pacific
#ID: 29732
#PL/SQL Assignment4 

#introduction and project description

this project implement a pl/sql registrar module to manage student courses enrollment, score recording, grade calculation and registrar activities logging. The module uses database function and procedures to apply the business rules instead of relying on direct table updates for normal registrar tasks.


objectives

apply pl/sql functions and procedures to manage student

record scores and aoutomatically assign latter grade

enforce enrollment rules such as student student status and course capacity

calculate and update student gpas

keep track of registrar activities using a logging table

#project structure

01_setup_and_baseline.sql - to create the loggong table and sequence and performs baseline check

02_functions.sql - contain the required helper function

03_procedures.sql - contain the procedures for enrollment,score recording logging, and gpa update

04_batch_and_reports_sql - contains batch gpa reculculation, and courses reports

05_registration_day_test.sql - contain the testing blocks of the sql file project

29732_sezerano_pacific_assignment4.pdf - contain the report of project with their screenshoot.


#testing results

the testing covered all project and all test were runed correctry with no errors so the all file in the project has runed well with no errors for every file and codes

#challenges

During this assignment, I faced many challenges with pl/sql syntax and debugging errors creating function and procedures. I also had difficulties testing enrollment rules handling duplicate registrations

#conclusion

This assignment helped me to understand how pl/sql functions, procedures and cursors work in real database system. I learned how to apply business rules, manage student enrollment, record scores, and calculate grades and gpas. Although I faced some errors and I corrected them, that improving my debugging skills.