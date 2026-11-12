-- ============================================================
-- Project : INSY 8311 - Assignment 4: Registrar Module
-- File    : 03_procedures.sql
-- Phase   : 2 - Core procedures (no COMMIT / ROLLBACK inside, R9)
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes one row to REGISTRAR_LOG (single place that
--            does the logging; every other procedure calls it)
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE DEFAULT NULL
--            p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
--            p_details    IN registrar_log.details%TYPE    DEFAULT NULL
-- Rules    : R8 (user and time come from the column defaults
--            USER and SYSDATE), R9
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE DEFAULT NULL,
    p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE    DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
END pr_log_action;
/

-- ============================================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5 and hands it back
--            in the same parameter
-- Params   : p_score IN OUT enrollments.score%TYPE (NUMBER)
-- Rules    : R5, R9
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT enrollments.score%TYPE
)
IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- ============================================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student in a course if fn_can_enroll says OK,
--            otherwise rejects the request; both outcomes are logged
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
--            'Enrolled: [student name] in [course code]' or
--            'Rejected: [reason]'
-- Rules    : R1-R4 (through fn_can_enroll), R8, R9
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    c_active      CONSTANT enrollments.status%TYPE := 'Active';
    v_check       VARCHAR2(30);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_check := fn_can_enroll(p_student_id, p_course_id);

    IF v_check = 'OK' THEN
        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, grade, score, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                SYSDATE, NULL, NULL, c_active);

        SELECT course_code
        INTO   v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;

        p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_course_code;
        pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
    ELSE
        p_message := 'Rejected: ' || v_check;
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
    END IF;
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        p_message := 'Rejected: ALREADY ENROLLED';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
    WHEN OTHERS THEN
        p_message := 'Rejected: unexpected error - ' || SUBSTR(SQLERRM, 1, 150);
END pr_enroll_student;
/

-- ============================================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and saves a score and its letter
--            grade for one enrollment; logs the outcome
-- Params   : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--            p_score         IN  enrollments.score%TYPE
--            p_message       OUT VARCHAR2
--            e.g. 'Score saved: 87.5 (B)' or 'Rejected: [reason]'
-- Rules    : R5 (0-100 and rounding), R6 (through fn_letter_grade),
--            R8, R9
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
)
IS
    c_min_score  CONSTANT NUMBER := 0;
    c_max_score  CONSTANT NUMBER := 100;
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_score      enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- Old values, needed for the log. A missing enrollment is
    -- detected below with SQL%ROWCOUNT, so NO_DATA_FOUND is ignored here.
    BEGIN
        SELECT student_id, course_id, score
        INTO   v_student_id, v_course_id, v_old_score
        FROM   enrollments
        WHERE  enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
    END;

    -- R5: score must be between 0 and 100
    IF p_score IS NULL OR p_score < c_min_score OR p_score > c_max_score THEN
        p_message := 'Rejected: score must be between 0 and 100';
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ': score '
                      || NVL(TO_CHAR(p_score), 'NULL') || ' is outside 0-100');
        RETURN;
    END IF;

    v_score := p_score;
    pr_round_score(v_score);
    v_grade := fn_letter_grade(v_score);

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        p_message := 'Rejected: enrollment not found';
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment ' || p_enrollment_id || ' does not exist');
    ELSE
        p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ': '
                      || NVL(TO_CHAR(v_old_score, 'FM990.0'), 'none') || ' -> '
                      || TO_CHAR(v_score, 'FM990.0'));
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        p_message := 'Rejected: unexpected error - ' || SUBSTR(SQLERRM, 1, 150);
END pr_record_score;
/

-- ============================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates one student's GPA from the graded scores
--            and stores it when it changed
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE
--            p_new_gpa    OUT students.gpa%TYPE
--            With no graded course both OUT values are the current
--            GPA and nothing changes (NULL if the student is unknown)
-- Rules    : R7 (through fn_student_average), R8, R9
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    c_score_divisor CONSTANT NUMBER := 25;
    c_max_gpa       CONSTANT NUMBER := 4;
    v_current_gpa   students.gpa%TYPE;
    v_average       NUMBER;
    v_calculated    students.gpa%TYPE;
BEGIN
    SELECT gpa
    INTO   v_current_gpa
    FROM   students
    WHERE  student_id = p_student_id;

    p_old_gpa := v_current_gpa;
    p_new_gpa := v_current_gpa;

    v_average := fn_student_average(p_student_id);

    -- Nothing graded: leave the GPA alone
    IF v_average IS NULL THEN
        RETURN;
    END IF;

    v_calculated := LEAST(ROUND(v_average / c_score_divisor, 2), c_max_gpa);

    IF v_current_gpa IS NULL OR v_calculated <> v_current_gpa THEN
        UPDATE students
        SET    gpa = v_calculated
        WHERE  student_id = p_student_id;

        p_new_gpa := v_calculated;
        pr_log_action('GPA_UPDATE', p_student_id, NULL,
                      'GPA ' || NVL(TO_CHAR(v_current_gpa, 'FM0.00'), 'none')
                      || ' -> ' || TO_CHAR(v_calculated, 'FM0.00'));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/

-- ------------------------------------------------------------
-- Test for 2.2: 87.3 must contain 87.5 after the call.
-- (No data is changed, so Phase 4 still starts from clean data.)
-- ------------------------------------------------------------
DECLARE
    v_score enrollments.score%TYPE := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After  pr_round_score: ' || v_score);
END;
/
