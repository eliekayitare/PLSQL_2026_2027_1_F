#Assignment 4: THE AUCA registrar module     
**Course: INSY 8311 Database Development with PL/SQL    
Names: Iribagiza Benitha Laura     
Student ID: 29594
Branch: 29594_benitha_laura_iribagiza_assignment4

## Module Organisation
The project is inside the 'Assignment 4' folder and contains 5 sql files together with a readme and pdf file.     
'01_setup_and_baseline.sql': This was the Phase 0 setup script that created the 'Registrar_LOG' audit table and its primary sequence. It checks constraints for allowed actions like ENROLL,ENROLL_REJECTED,SCORE,SCORE_REJECTED,GPA_UPDATE and queries for capacity, GPA discrepancies and ungraded courses.     
'02_functions.sql': This was phase 1 helper functions. It's purpose was to create functions 'fn_letter_grade','fn_student_name','fn_seats_left', 'fn_student_average' and 'fn_can_enroll'. This are for ensuring business rules are followed without changing data.    
 '03_procedures.sql': This was the phase 2 core transactional procedures. It's role was to handle data changes and audit loging safely by using different procedures including 'pr_log_action','pr_round_score','pr_enroll_student','pr_scored_score' and 'pr_recalculate_gpa'.   
 '04_batch_and_reports.sql'  This is the third phase batch processing and reporting. It includes two procedures that used nested cursors and conditional checks.     
 '05_regitration_day_test.sql'  Phase 4 of integration test suite. It was used to run a big test on evrything in order to know whether our procedures and functions are working efficiently. Finally the changes were rolled back.      
## Key design Decisions     
### The reason why 'fn_can_enroll' returns VARCHAR2 instead of Boolean:
fn_can_enroll returns a 'OK' when a student is allowed to enroll(varchar2) instead of true (boolean) and 'student not active','already enrolled' and 'course full' instead of False. It is important because the user needs to know whether they are allowed to enroll and if not the reason why. Instead of just getting true or false. If the answer is ok a student is put in the enrollments table and if not the student is not put in the enrollment table and the reason is put in the log and returned in the message.    

### A Boolean function in a select.    
Boolean functions can be easily used in a procedural block but they definitely can not be used in normal select, displayed or queried inside sql statements. Instead you can use a helper function that can be called directly from the sql statement returning a varchar2 allowing to query the results directly.     

### Comparison between PHASE 0 and PHASE 3 GPA check:     
In phase 0 it checked for the student whose difference between the stored GPA and the R7 GPA is more than 0.5 and the output was one student with their stored GPA and an R7 GPA as well.     
Where as on Phase 3 the batch only checks if the new GPA is at all different to the old GPA even for the slightest difference of 0.01.     

## Lessons and Challenges.     
I learned that Boolean can be returned in a function but not callws from a normal SQL statement.     
I also learned that functions and procedures simplify the codes because once a function or procedure is compiled well then you won't have to rewrite it again in case you want to use it.     

Some of the challenges I kept facing was using lowercase for example instead of CS501 I use cs501 and no student would come. Or where I used lowercase 'a,b,c' in a case condition but used uppercase when testing for it.