-- ============================================================================
-- File   : 03_procedures.sql
-- Purpose: Phase 2 - Core procedures for the AUCA Registrar Module
-- Rules  : R1, R2, R3, R4, R5, R6, R7, R8, R9
-- Author : Elissa Tuyumvire  ID: 29736
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- PROCEDURE: pr_log_action
-- Purpose  : Inserts an audit record into REGISTRAR_LOG using REGISTRAR_LOG_SEQ
-- Params   : p_action     IN registrar_log.action%TYPE,
--            p_student_id IN registrar_log.student_id%TYPE,
--            p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
--            p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules    : R8, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE DEFAULT NULL
) IS
BEGIN
    INSERT INTO registrar_log (
        log_id,
        action,
        student_id,
        course_id,
        details
    ) VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details
    );
END pr_log_action;
/

-- ============================================================================
-- PROCEDURE: pr_round_score
-- Purpose  : Rounds a numeric score to the nearest 0.5 in place
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- ============================================================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : Validates and processes a student course enrollment request
-- Params   : p_student_id IN  students.student_id%TYPE,
--            p_course_id  IN  courses.course_id%TYPE,
--            p_message    OUT VARCHAR2
-- Rules    : R1, R2, R3, R4, R8, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) IS
    v_check       VARCHAR2(50);
    v_course_code courses.course_code%TYPE;
    v_student     VARCHAR2(101);
BEGIN
    v_check := fn_can_enroll(p_student_id, p_course_id);

    IF v_check = 'OK' THEN
        SELECT course_code
          INTO v_course_code
          FROM courses
         WHERE course_id = p_course_id;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status,
            score,
            grade
        ) VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active',
            NULL,
            NULL
        );

        v_student := fn_student_name(p_student_id);
        p_message := 'Enrolled: ' || v_student || ' in ' || v_course_code;
        pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
        p_message := 'Rejected: ' || v_check;
    END IF;
END pr_enroll_student;
/

-- ============================================================================
-- PROCEDURE: pr_record_score
-- Purpose  : Validates, rounds, records a score and letter grade, and logs it
-- Params   : p_enrollment_id IN  enrollments.enrollment_id%TYPE,
--            p_score         IN  NUMBER,
--            p_message       OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  NUMBER,
    p_message       OUT VARCHAR2
) IS
    v_rounded    NUMBER;
    v_grade      VARCHAR2(2);
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
BEGIN
    -- Look up existing enrollment metadata if present for audit logging
    BEGIN
        SELECT student_id, course_id, score
          INTO v_student_id, v_course_id, v_old_score
          FROM enrollments
         WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_student_id := NULL;
            v_course_id  := NULL;
            v_old_score  := NULL;
    END;

    -- Rule R5: Score must be between 0 and 100
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Rejected score ' || NVL(TO_CHAR(p_score), 'NULL') ||
            ' for enrollment ' || p_enrollment_id
        );
        p_message := 'Rejected: score out of range (0-100), score unchanged';
        RETURN;
    END IF;

    -- Round score to nearest 0.5 and determine letter grade
    v_rounded := p_score;
    pr_round_score(v_rounded);
    v_grade := fn_letter_grade(v_rounded);

    UPDATE enrollments
       SET score = v_rounded,
           grade = v_grade
     WHERE enrollment_id = p_enrollment_id;

    -- Use SQL%ROWCOUNT to detect an enrollment ID that does not exist
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action(
            'SCORE_REJECTED',
            NULL,
            NULL,
            'Enrollment ID ' || p_enrollment_id || ' not found'
        );
        p_message := 'Rejected: enrollment not found';
        RETURN;
    END IF;

    pr_log_action(
        'SCORE',
        v_student_id,
        v_course_id,
        'Enrollment ' || p_enrollment_id || ': ' ||
        NVL(TO_CHAR(v_old_score), 'NULL') || ' -> ' ||
        TO_CHAR(v_rounded) || ' (' || v_grade || ')'
    );
    p_message := 'Score saved: ' || TO_CHAR(v_rounded) || ' (' || v_grade || ')';
END pr_record_score;
/

-- ============================================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : Recalculates and updates a student's GPA from graded courses
-- Params   : p_student_id IN  students.student_id%TYPE,
--            p_old_gpa    OUT students.gpa%TYPE,
--            p_new_gpa    OUT students.gpa%TYPE
-- Rules    : R7, R8, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
) IS
    v_avg NUMBER;
BEGIN
    SELECT gpa
      INTO p_old_gpa
      FROM students
     WHERE student_id = p_student_id;

    v_avg := fn_student_average(p_student_id);

    -- Rule R7: Only recalculate when student has at least one graded course
    IF v_avg IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4.00);

    IF NVL(p_old_gpa, -1) <> p_new_gpa THEN
        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        pr_log_action(
            'GPA_UPDATE',
            p_student_id,
            NULL,
            'GPA updated: ' || NVL(TO_CHAR(p_old_gpa, 'FM990.00'), 'NULL') ||
            ' -> ' || TO_CHAR(p_new_gpa, 'FM990.00')
        );
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/

-- ----------------------------------------------------------------------------
-- Verification Block for pr_round_score
-- ----------------------------------------------------------------------------
DECLARE
    v_test_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_test_score);
    pr_round_score(v_test_score);
    DBMS_OUTPUT.PUT_LINE('After pr_round_score : ' || v_test_score);
END;
/