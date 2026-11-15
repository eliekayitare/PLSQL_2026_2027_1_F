# **AUCA REGISTRAR MODULE – PROCEDURES AND FUNCTIONS**

- **Course:** INSY 8311 – Database Development with PL/SQL
- **Assignment:** Assignment 4 (Project)
- **Student:** Uwase Cathy
- **Student ID:** 29078
- **Branch:** 29078_cathy_uwase_assignment4

---

## **1. How the Module is Organized**

Instead of running manual INSERT and UPDATE queries on STUDENTS, COURSES, and ENROLLMENTS, this module gives the Registrar's Office stored functions and procedures that check all 9 business rules (R1 to R9) and log every action in REGISTRAR_LOG.

All files are inside the Assignment4/ folder and should be run in numeric order:

1. 01_setup_and_baseline.sql – Creates REGISTRAR_LOG and REGISTRAR_LOG_SEQ, then runs the 3 baseline SQL queries.
2. 02_functions.sql – Creates the 5 read-only helper functions (fn_letter_grade, fn_student_name, fn_seats_left, fn_student_average, fn_can_enroll) and tests them in SELECT statements.
3. 03_procedures.sql – Creates the 5 core procedures (pr_log_action, pr_round_score, pr_enroll_student, pr_record_score, pr_recalculate_gpa) with short test blocks.
4. 04_batch_and_reports.sql – Creates pr_recalculate_all_gpas and pr_course_report (using explicit and parameterized cursors).
5. 05_registration_day_test.sql – Runs all 15 integration tests (T1 to T15) in one transaction and ends with ROLLBACK.
6. 29078_uwase_cathy_assignment4.pdf – Project report with code, screenshots, and completed test table.

---

## **2. Design Decisions**

### **Why fn_can_enroll returns VARCHAR2 instead of BOOLEAN**
- **To know the exact failure reason:** fn_can_enroll checks six rules in order (STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, and GPA TOO LOW). If it returned BOOLEAN, pr_enroll_student would only get FALSE and would have to run the same checks again just to know what to write in REGISTRAR_LOG. Returning a VARCHAR2 message lets pr_enroll_student log and return the exact reason right away.
- **To work inside SQL SELECT queries:** Oracle SQL does not support the PL/SQL BOOLEAN data type in standard SELECT statements. If fn_can_enroll returned BOOLEAN and I ran SELECT fn_can_enroll(1010, 103) FROM dual;, Oracle would throw an invalid datatype error (ORA-00902 / ORA-06552). Returning VARCHAR2 lets us test the function directly from SQL.

### **Reusing functions and procedures instead of repeating SQL**
- fn_can_enroll calls fn_seats_left to check Rule R3 instead of writing another COUNT(*) query.
- pr_record_score calls pr_round_score (R5) and fn_letter_grade (R6) so the rounding and grading logic stays in one place.
- Every procedure that changes data calls pr_log_action (R8) so REGISTRAR_LOG_SEQ, USER, and SYSDATE are handled consistently.
- None of the functions or procedures contain COMMIT or ROLLBACK (R9), which is why the Phase 4 test script can roll everything back cleanly at the end.

---

## **3. Comparing Phase 0 GPA Check with Phase 3 pr_recalculate_all_gpas**

- **Phase 0 GPA check (01_setup_and_baseline.sql):** This query only looked for students whose stored GPA differed from the R7 formula (LEAST(ROUND(AVG(score) / 25, 2), 4.00)) by more than 0.5. In my database, 12 students showed up in that query (for example, Student 1046 had 3.9 stored vs 3.00 calculated, and Student 1045 had 2.8 stored vs 3.66 calculated).
- **Phase 3 pr_recalculate_all_gpas:**
  - When called with the default (p_min_graded => 1), it checks all Active students with at least 1 graded course and updates their GPA if there is any difference (NVL(p_old_gpa, -1) <> p_new_gpa), even differences smaller than 0.5. That is why more students get updated in Phase 3 than the 12 flagged in Phase 0.
  - When called with p_min_graded => 3, it skips students with fewer than 3 graded courses, so fewer rows are updated.

---

## **4. Lessons Learned and Challenges Faced**

### **Challenges Faced**
- **Handling NULL in fn_letter_grade:** At first, a NULL score passed into a CASE statement would fall into the ELSE branch and return 'F'. Adding IF p_score IS NULL THEN RETURN NULL; END IF; at the top fixed it.
- **Checking rules in the right order in fn_can_enroll:** I had to use separate BEGIN ... EXCEPTION WHEN NO_DATA_FOUND blocks for the student check and course check so the function returns 'STUDENT NOT FOUND' before checking if the student is 'Active', and returns 'COURSE NOT FOUND' before checking seats or GPA.
- **Keeping AUTOCOMMIT off in SQL Developer:** During testing, I had to make sure AUTOCOMMIT was turned off before running 05_registration_day_test.sql as a script (F5), otherwise the temporary changes to Student 1049 and Course 115 would have stayed saved instead of rolling back.

### **Lessons Learned**
- Using IN OUT in pr_round_score showed how a procedure can modify a variable directly before passing it to the next step.
- Writing explicit cursors (OPEN, FETCH, CLOSE) with a parameterized inner cursor in pr_course_report made it easier to group grade counts per course and keep a running total for the department.
