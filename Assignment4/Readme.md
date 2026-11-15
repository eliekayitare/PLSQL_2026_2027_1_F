## Names: NIYOKWIZIGIRWA Carmel
## ID: 29559
### Course: INSY 8311 – Database Development with PL/SQL
### Branch Name: 29559_Carmel_Niyokwizigirwa_Assignment4

#### 1. Project overview
I developed the Registrar work to help the AUCA Registrar's Office
manage student enrolments, scores, grades and GPA updates through stored
PL/SQL functions and procedures instead of changing tables manually. It
is designed to prevent the problems in the assignment scenario,
including duplicate enrolments, courses exceeding capacity, invalid
scores such as 105, and GPA changes without an audit record.

#### 2. How I organised it

The project is split into five different SQL files inside the Assignment4 folder:

01_setup_and_baseline.sql: This creates the REGISTRAR_LOG audit table and sequence, and runs three baseline SQL queries to snapshot capacities, GPA discrepancies, and ungraded enrollments.

02_functions.sql: This creates the five read-only helper functions (fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, and fn_can_enroll) and verifies them in a SELECT query.

03_procedures.sql: This creates the five important procedures (pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, and pr_recalculate_gpa) and tests score rounding.

04_batch_and_reports.sql: This creates pr_recalculate_all_gpas for batch GPA updates and pr_course_report for generating department performance reports using explicit cursors.

05_registration_day_test.sql: This simulates a full Registration Day across 15 test cases inside a single transaction and ends with ROLLBACK to keep the database clean.

#### 3.Design Decisions

Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN: First, fn_can_enroll needs to return the exact reason an enrollment failed (such as 'COURSE FULL' or 'GPA TOO LOW'), whereas a BOOLEAN only tells you true or false. Second, Oracle SQL does not have a BOOLEAN data type only PL/SQL does. When I tested calling a boolean function in SQL using SELECT fn_test_bool(1) FROM dual;, Oracle gave me ORA-00902: invalid datatype (and PLS-00382: expression is of wrong type), proving that returning VARCHAR2 is necessary so the function can be called directly inside SELECT statements.

#### 4. Testing and Results

I ran all five SQL files (@01_setup and baseline.sql through @ 05_registration_day_test.sql) in SQL Developer under the lecturer schema on XEPDB1 with SET SERVEROUTPUT ON.

During Phase 4 results (05_registration_day_test.sql), all 14 test cases (T1 through T14) matched the expected outcomes but on reaching T15 not the exact output was received because for my result it return 70 enrollment which was not the expected result and 0 test as expected :

T1 successfully enrolled student 1010 into course 103, while T2 through T7 caught each rule violation in the exact priority order (ALREADY ENROLLED, GPA TOO LOW, STUDENT NOT ACTIVE, COURSE FULL, STUDENT NOT FOUND, and COURSE NOT FOUND).

T8 rounded 87.3 to 87.5 (B) and T9 rounded 91.2 to 91 (A), while T10 rejected score 105 and T11 caught missing enrollment 9999.

T12 and T13 updated GPAs for students 1001 (3.80 -> 3.57) and 1010 (2.80 -> 3.05).

T14 confirmed 13 total rows in REGISTRAR_LOG (ENROLL: 1, ENROLL_REJECTED: 6, SCORE: 2, SCORE_REJECTED: 2, GPA_UPDATE: 2), as for T15 shows that after ROLLBACK, ENROLLMENTS returned to 70 rows instead of 75 rows and REGISTRAR_LOG returned to 0 rows.

#### 5. Challenges Faced

Cursor management in nested loops: While writing pr_course_report, I forgot to close the inner parameterized cursor c_enrollments before the next iteration of the outer c_courses loop, which caused an ORA-06511: PL/SQL: cursor already open error on the second course. and i ended up changing most of work to fix the issue and it worked

Second Challenge is that on the T15 i was expecting to get the desired or expected output but i did not because of not rolling back when i edited some rows back then and ended up getting 70 rows as the result instead.

#### 6. Lessons Learned

Parameter modes (IN, OUT, IN OUT): Using IN OUT in pr_round_score showed me how a procedure can modify a variable in place, while OUT parameters let procedures communicate status messages and old/new GPA values back to the calling block cleanly.

Named vs. positional notation: Calling pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged) made my test blocks much easier to read and prevented mistakes when passing optional parameters with DEFAULT values.

Explicit parameterized cursors: Opening, fetching, and closing an inner cursor with a parameter (OPEN c_enrollments(v_course_rec.course_id)) gave me full control over per-course aggregations and grade distributions using CASE statements.

