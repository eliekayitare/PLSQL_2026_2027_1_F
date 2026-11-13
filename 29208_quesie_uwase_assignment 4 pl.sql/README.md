 AUCA Registrar Module  Assignment 4

Student Name: Uwase Quesie
Student ID:29208
Branch Name:29208_Uwase_Quesie_assignment4

                      1. Module Organization
This project is organized into five sequential SQL scripts that build the Registrar Module step-by-step. The scripts must be run in order:
1. `01_setup_and_baseline.sql`: Creates the `REGISTRAR_LOG` table, its sequence, and runs the baseline queries to capture the initial state of the data.
2. `02_functions.sql`: Contains the helper functions (`fn_letter_grade`, `fn_student_name`, `fn_seats_left`). These do not modify data and are designed to be called from SQL.
3. `03_procedures.sql`: Contains the core procedures that modify data (`pr_log_action`, `pr_enroll_student`, `pr_assign_score`, `pr_recalc_gpa`). These handle the business rules (R1-R9).
4. `04_batch_and_reports.sql`: Contains the procedures that use explicit cursors for batch processing and reporting (`pr_gpa_audit`, `pr_course_report`).
5. `05_registration_day_test.sql`: The final integration script that simulates a busy registration day, tests all the rules, prints a report, and ends with a `ROLLBACK` to keep the database clean.

                   2. Design Decisions
*   **Functions returning VARCHAR2 instead of BOOLEAN:** I used `VARCHAR2` for the functions (like `fn_letter_grade`) because Oracle SQL does not support the `BOOLEAN` data type inside `SELECT` statements. By returning a string, the functions can be called directly from SQL queries as required by Phase 1.
*   **No COMMIT/ROLLBACK inside objects (Rule R9):** Following the assignment rules, none of the functions or procedures contain transaction control statements. This ensures that the calling application (or test script) has full control over when data is permanently saved.
*   **Reusing Objects:** To avoid duplicated logic, procedures like `pr_enroll_student` call `pr_log_action` to write to the log table, and they call `fn_seats_left` to check capacity. This makes the code easier to maintain.
*   **Using %TYPE:** I used `%TYPE` for the parameters (e.g., `p_student_id IN students.student_id%TYPE`) to ensure the variables always match the underlying table columns if the schema changes.

                           3. Lessons Learned and Challenges Faced
*   **Debugging the ORA-06502 Error:** One major challenge I faced was during Phase 3 (`pr_course_report`). I kept getting the error `ORA-06502: PL/SQL: numeric or value error: character string buffer too small`. After extensive testing, I discovered that some of the existing data in my `ENROLLMENTS` table had grades like `B+` and `C+`. Because I initially declared the `v_grade` variable as `CHAR(1)`, the procedure crashed when trying to hold a 2-character grade. I fixed this by changing the variable to `VARCHAR2(2)` and using `SUBSTR(v_grade, 1, 1)` in the `CASE` statement to just count the letter.
*   **Nested Cursors:** Building the `pr_course_report` procedure was complex. I had to ensure that the inner cursor correctly reset the grade counters (A, B, C, D, F) and the total scores for *each* new course in the outer loop. 
*   **Transaction Control:** I learned how to use the `ROLLBACK` command effectively at the end of the Phase 4 script. This allowed me to run the "Registration Day" test multiple times without permanently altering the actual database state.