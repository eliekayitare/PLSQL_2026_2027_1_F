
SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row into REGISTRAR_LOG (user and time are added automatically)
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules   : R8, R9 (no COMMIT or ROLLBACK)
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action
(
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log
        (log_id, action, student_id, course_id, details, logged_by, logged_at)
    VALUES
        (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
         p_details, USER, SYSDATE);
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 and returns it in the same parameter
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5, R9
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score
(
    p_score IN OUT NUMBER
)
IS
BEGIN
    -- Doubling, rounding, then halving gives the nearest 0.5 (87.3 -> 87.5)
    p_score := ROUND(p_score * 2) / 2;
END;
/

-- Test: a variable holding 87.3 contains 87.5 after the call
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student if fn_can_enroll says OK; otherwise logs the rejection
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (via fn_can_enroll), R8, R9
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student
(
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(50);
    v_student     VARCHAR2(200);
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Ask the helper function whether this enrollment is allowed
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        v_student := fn_student_name(p_student_id);

        SELECT course_code
          INTO v_course_code
          FROM courses
         WHERE course_id = p_course_id;

        INSERT INTO enrollments
            (enrollment_id, student_id, course_id, enrollment_date, status, grade, score)
        VALUES
            (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active', NULL, NULL);

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Student enrolled in ' || v_course_code);

        p_message := 'Enrolled: ' || v_student || ' in ' || v_course_code;
    ELSE
        -- Nothing is inserted; the reason goes in the log and the message
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);

        p_message := 'Rejected: ' || v_result;
    END IF;
END;
/

-- Test
DECLARE
    v_message VARCHAR2(300);
BEGIN
    pr_enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE('T1: ' || v_message);
    pr_enroll_student(1001, 101, v_message);
    DBMS_OUTPUT.PUT_LINE('T2: ' || v_message);
END;
/
ROLLBACK;   -- undo the test rows (the procedure itself never commits)

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE
--           p_score         IN NUMBER
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score
(
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  NUMBER;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- Look up the current enrollment; if it does not exist the variables stay NULL
    BEGIN
        SELECT student_id, course_id, score
          INTO v_student_id, v_course_id, v_old_score
          FROM enrollments
         WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
    END;

    -- R5: score must be between 0 and 100
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL'));
        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;

    -- Round with pr_round_score, then get the letter grade (R6)
    v_new_score := p_score;
    pr_round_score(v_new_score);
    v_grade := fn_letter_grade(v_new_score);

    UPDATE enrollments
       SET score = v_new_score,
           grade = v_grade
     WHERE enrollment_id = p_enrollment_id;

    -- SQL%ROWCOUNT = 0 means that enrollment ID does not exist
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment not found: ' || p_enrollment_id);
        p_message := 'Rejected: enrollment not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
                      ', New score: ' || TO_CHAR(v_new_score));
        p_message := 'Score saved: ' || TO_CHAR(v_new_score) || ' (' || v_grade || ')';
    END IF;
END;
/

-- Test
DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9 : ' || v_message);
    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);
END;
/
ROLLBACK;   -- undo the test rows

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates a student's GPA (average / 25, max 4.00) and logs a change
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7, R8, R9
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa
(
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_average NUMBER;
BEGIN
    -- Current GPA
    SELECT gpa
      INTO p_old_gpa
      FROM students
     WHERE student_id = p_student_id;

    v_average := fn_student_average(p_student_id);

    -- R7: no graded course means nothing changes
    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    -- R7: average / 25, 2 decimals, never above 4.00
    p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4.00);

    -- Update and log only when the value really changes
    IF NVL(p_new_gpa, -1) <> NVL(p_old_gpa, -1) THEN
        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        pr_log_action('GPA_UPDATE', p_student_id, NULL,
                      'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
                      ', New GPA: ' || TO_CHAR(p_new_gpa));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN   -- unknown student: nothing to recalculate
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END;
/

-- Test
DECLARE
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/
ROLLBACK;   -- undo the GPA change and log row

-- All procedures are VALID
SELECT object_name, status
  FROM user_objects
 WHERE object_type = 'PROCEDURE'
   AND object_name IN ('PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA')
 ORDER BY object_name;