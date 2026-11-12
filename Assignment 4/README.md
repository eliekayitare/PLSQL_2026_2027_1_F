#Assignment 4: THE AUCA registrar module     
**Course: INSY 8311 Database Development with PL/SQL    
Names: Iribagiza Benitha Laura     
Student ID: 29594
Branch: 29594_benitha_laura_iribagiza_assignment4

## Module Organisation
The project is inside the 'Assignment 4' folder and contains 5 sql files together with a readme and pdf file.     
*** '01_setup_and_baseline.sql'**: This was the Phase 0 setup script that created the 'Registrar_LOG' audit table and its primary sequence. It checks constraints for allowed actions like ENROLL,ENROLL_REJECTED,SCORE,SCORE_REJECTED,GPA_UPDATE and queries for capacity, GPA discrepancies and ungraded courses.     
*** '02_functions.sql'**: This was phase 1 helper functions. It's purpose was to create functions 'fn_letter_grade','fn_student_name','fn_seats_left', 'fn_student_average' and 'fn_can_enroll'. This are for ensuring business rules are followed without changing data.    
*** '03_procedures.sql'**: This was the phase 2 core transactional procedures. It's role was to handle data changes and audit loging safely by using different procedures including 'pr_log_action','pr_round_score','pr_enroll_student','pr_scored_score' and 'pr_recalculate_gpa'.   
*** '04_batch_and_reports.sql'**: This is the third phase batch processing and reporting. It includes two procedures that used nested cursors and conditional checks.     
*** '05_regitration_day_test.sql'**: Phase 4 of integration test suite. It was used to run a big test on evrything in order to know whether our procedures and functions are working efficiently. Finally the changes were rolled back.      
## Key design Decisions     
### The reason why 'fn_can_enroll' returns VARCHAR2 instead of Boolean:
