 Assignment 4: The AUCA Registrar Module (INSY 8311)

Names: Rwigamba Irakoze Corban  | ID: 20251SEN254
This README explains how the Registrar Module is organised and how all proccesses are done

  Requirements
. Oracle Database XE (XEPDB1)
. Oracle SQL Developer
. Git Bash
. GitHub account

i already had a database from the last assignments so i had not do the connection again also 
the repository from the earlier assignments

How the Module Is Organised
All files are in the ASSIGNMENT  folder and must run in this order:
 01_setup_and_baseline.sql:  REGISTRAR_LOG table, sequence, three baseline queries 
 02_functions.sql : fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll 
 03_procedures.sql : pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa 
 04_batch_and_reports.sql : pr_recalculate_all_gpas, pr_course_report 
 05_registration_day_test.sql : The full Registration Day test, ending in ROLLBACK 


  How to Run It
. Open each file in SQL Developer, connected as lecturer
. Run them with Run Script (F5), in the order 01 to 05.
. Turn on output with SET SERVEROUTPUT ON (it is at the top of the files that print).
. Fix any errors and rerun. Take a screenshot of each output for the PDF.

Design Decisions
i used varchar2 instead of boolean because sql has no boolean so a bolean canot be used in select statement so 
ihad to use varchar2 that works in sql and carries what a boolean could carry so when you try putting bolean it
returns invalid datatype
I left commit and rollback out of every function and procedure so the program that calls them decides whether to save or undo the work, as rule R9 says. This is what let my Phase 4 test run all its steps and then roll everything back, so the database returned to its original state.
 
 what i learned 
 is that before i did not know how to apply the rules stated in this assignment4 from r1 to r9 know  i learnt how to apply them using the procedures and functions we applied and i learnt how different modes of parameters are used in the either functions or procedures and also how commit and rollback workout functions and procedure.

Challenges I Faced

so the challanges i met is that some procedures and functions where had to write and understand and handling errors 
was a bit complictated but i managed to fix them  and finally made to the submission  and some of the test where not matching

so the results that i tested and i used the registration_day_.sql to run te the test all the functions work so i got these results from the test
so i did the tests but some of the tests did not match due to the data i had 75 enrollments, no test rows in the log	ENROLLMENTS_AFTER_ROLLBACK 70, LOG_ROWS_AFTER_ROLLBACK 0 because i had 70 enrollments before so according to the data for me this was correct 75 enrollments,Rejected, score unchanged	Rejected: score must be between 0 and 100 this is not an error the 
diffrence it was only wording but both they were rejected but all other tests matched

lastly i saved my work checked each file by file where i did a commit at a time  then my work is done
 

