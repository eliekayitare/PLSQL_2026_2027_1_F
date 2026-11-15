Assignment 4:The AUCA Registrar Module 
Student Name: Uwamariya Henriette
Student ID: 29585  
Branch: 29285_Henriette _Uwamariya_Assignment4
Course: INSY 8311 – Database Development with PL/SQL  


1. Introduction and Module Organisation


For this assignment project, I built a working database software module for the AUCA Registrar's Office to replace manual table updates (`UPDATE` and `INSERT`) with automated stored functions and procedures. I organized my work inside my dedicated branch (`29585_henriette_uwamariya_assignment4`) using a clean project folder structure. My scripts are organized and must run in the following exact order:

 01_setup_and_baseline.sql: Sets up the REGISTRAR_LOG audit table (with a primary key, sequence, and check constraints for actions like ‘ENROLL’, ‘ENROLL_REJECTED’, ‘SCORE’, ‘SCORE_REJECTED’, and ‘GPA_UPDATE’) and executes the Phase 0 baseline SQL queries for course capacity, GPA checks, and ungraded courses.

02_functions.sql: Implements the five read-only helper functions (‘fn_letter_grade’, ‘fn_student_name’, ‘fn_seats_left’, ‘fn_student_average’, and ‘fn_can_enroll’) which enforce validation rules without modifying data.

 03_procedures.sql: Implements core operational procedures for logging (‘pr_log_action’), score rounding (‘pr_round_score’), student enrollment (‘pr_enroll_student’), score recording (‘pr_record_score’), and GPA recalculation (‘pr_recalculate_gpa’).

04_batch_and_reports.sql: Implements batch processing (‘pr_recalculate_all_gpas’) using cursor FOR loops and department reporting (‘pr_course_report’) using explicit outer and parameterized inner cursors.

05_registration_day_test.sql: Simulates a busy registration day integration test within a single transaction ending with a ‘ROLLBACK`’so it can be re-run reliably.

2. Key Design Decisions


Why ‘fn_can_enroll’ returns ‘VARCHAR2’ instead of ‘BOOLEAN’:
 I designed ‘fn_can_enroll’ to return descriptive text strings (‘OK’, ‘STUDENT NOT FOUND’, ‘STUDENT NOT ACTIVE’, ‘COURSE NOT FOUND’, ‘ALREADY ENROLLED’, ‘COURSE FULL’, or ‘GPA TOO LOW’) instead of a ‘BOOLEAN’ value. If I had used a ‘BOOLEAN’ function, attempting to call it directly inside a standard SQL ‘SELECT’ statement would fail because Oracle SQL does not support native ‘BOOLEAN’ types in SQL queries. Returning ‘VARCHAR2’ lets me test the function smoothly in ‘SELECT’ statements and provides clear, human-readable rejection messages for audit logs.

 Transaction Control:I made sure that none of my functions or procedures contain `COMMIT` or `ROLLBACK` statements. As required by rule R9, I left transaction control entirely to the outer calling program or test script so that multi-step operations can be saved or undone cleanly.

Code Reuse and `%TYPE` Anchoring: To follow the lecturer's guidelines, I declared all parameters and variables using `%TYPE` to match table columns dynamically. I also reused my helper functions across procedures (for example, `pr_enroll_student` calls `fn_can_enroll` and `pr_log_action`), avoiding any duplicated logic.

3. Phase 3 Batch GPA Comparison with Phase 0 Baseline


When I tested my batch GPA procedure (`pr_recalculate_all_gpas`):
 Using the default setting (`p_min_graded => 1`), my script reported ‘50’ changed GPAs and ‘0’ unchanged GPAs.
 Using named notation (`p_min_graded => 3`), my script reported ‘6’changed GPAs and ‘0’unchanged GPAs.
Comparison with Phase 0: Comparing these results to my initial Phase 0 GPA check query (which looked for major discrepancies between stored GPAs and calculated averages), filtering by a higher minimum number of graded courses ensures that GPA recalculations target students with a sufficient academic record.

 4. Challenges Faced, Testing Process & Lessons Learned


Testing Process: I tested each script step-by-step in my local workspace using VS Code and the Oracle integrated terminal, verifying that every function compiled cleanly and that individual queries returned the expected row counts before moving on to the next phase.

Challenges Faced: One challenge I faced was formatting score outputs cleanly and handling trailing zeros when rounding scores to the nearest 0.5. I solved this by utilizing format masks like `TO_CHAR(v_score, 'FM990.9')` combined with `RTRIM` in my scoring procedures. Another challenge was managing explicit and parameterized cursors in `pr_course_report`, which I resolved by properly handling cursor open, fetch, and close cycles alongside conditional aggregation.

Lessons Learned: This project taught me the importance of modular database programming. By separating read-only validation helper functions from state-changing procedures and logging mechanisms, the code is much cleaner, easier to debug, and strictly adheres to university business rules.
