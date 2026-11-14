-- =============================================================================
-- SCRIPT  : 03_procedures.sql
-- PURPOSE : Phase 2 - Registrar Module Core Procedures
-- RULES   : R1, R2, R3, R4, R5, R6, R7, R8, R9
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

-- =============================================================================
-- PROCEDURE: pr_log_action
-- Purpose  : Autonomous logging helper inserting into REGISTRAR_LOG
-- Params   : p_action IN, p_student_id IN, p_course_id IN, p_details IN
-- Rules    : R8, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN REGISTRAR_LOG.action%TYPE,
    p_student_id IN REGISTRAR_LOG.student_id%TYPE DEFAULT NULL,
    p_course_id  IN REGISTRAR_LOG.course_id%TYPE  DEFAULT NULL,
    p_details    IN REGISTRAR_LOG.details%TYPE    DEFAULT NULL
) IS
BEGIN
    INSERT INTO REGISTRAR_LOG (
        log_id, action, student_id, course_id, details, logged_by, logged_at
    ) VALUES (
        REGISTRAR_LOG_SEQ.NEXTVAL, p_action, p_student_id, p_course_id, p_details, USER, SYSDATE
    );
END pr_log_action;
/

-- =============================================================================
-- PROCEDURE: pr_round_score
-- Purpose  : Rounds a score to the nearest 0.5 (IN OUT parameter)
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- Verification Block for pr_round_score
SET SERVEROUTPUT ON;
DECLARE
    v_test_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_test_score);
    DBMS_OUTPUT.PUT_LINE('Test Score (87.3 rounded): ' || v_test_score);
END;
/

-- =============================================================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : Enrolls a student after validating rules via fn_can_enroll
-- Params   : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
-- Rules    : R1, R2, R3, R4, R8, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN STUDENTS.student_id%TYPE,
    p_course_id  IN COURSES.course_id%TYPE,
    p_message   OUT VARCHAR2
) IS
    v_can_result   VARCHAR2(50);
    v_student_name VARCHAR2(101);
    v_course_code  COURSES.course_code%TYPE;
BEGIN
    v_can_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_can_result = 'OK' THEN
        INSERT INTO ENROLLMENTS (
            enrollment_id, student_id, course_id, enrollment_date, status, grade, score
        ) VALUES (
            enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active', NULL, NULL
        );

        v_student_name := fn_student_name(p_student_id);
        
        SELECT course_code INTO v_course_code
        FROM COURSES WHERE course_id = p_course_id;

        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled successfully');
        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_can_result);
        p_message := 'Rejected: ' || v_can_result;
    END IF;
END pr_enroll_student;
/

-- =============================================================================
-- PROCEDURE: pr_record_score
-- Purpose  : Validates, rounds, and saves an enrollment score and letter grade
-- Params   : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN ENROLLMENTS.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message      OUT VARCHAR2
) IS
    v_old_score    ENROLLMENTS.score%TYPE;
    v_student_id   ENROLLMENTS.student_id%TYPE;
    v_course_id    ENROLLMENTS.course_id%TYPE;
    v_rounded      NUMBER;
    v_letter_grade VARCHAR2(2);
BEGIN
    -- Validate numeric range 0 - 100
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        BEGIN
            SELECT student_id, course_id INTO v_student_id, v_course_id
            FROM ENROLLMENTS WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_student_id := NULL;
                v_course_id  := NULL;
        END;

        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Score out of range [0-100]: ' || p_score);
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;

    -- Check enrollment existence and retrieve details
    BEGIN
        SELECT score, student_id, course_id
        INTO v_old_score, v_student_id, v_course_id
        FROM ENROLLMENTS
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment ID not found: ' || p_enrollment_id);
            p_message := 'Rejected, enrollment not found';
            RETURN;
    END;

    -- Round score and derive grade
    v_rounded := p_score;
    pr_round_score(v_rounded);
    v_letter_grade := fn_letter_grade(v_rounded);

    -- Update Database
    UPDATE ENROLLMENTS
    SET score = v_rounded,
        grade = v_letter_grade
    WHERE enrollment_id = p_enrollment_id;

    pr_log_action(
        'SCORE', 
        v_student_id, 
        v_course_id, 
        'Old Score: ' || NVL(TO_CHAR(v_old_score), 'NULL') || ' | New Score: ' || v_rounded
    );

    p_message := 'Score saved: ' || v_rounded || ' (' || v_letter_grade || ')';
END pr_record_score;
/

-- =============================================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : Recalculates student GPA from graded courses according to Rule R7
-- Params   : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Rules    : R7, R8, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN STUDENTS.student_id%TYPE,
    p_old_gpa   OUT STUDENTS.gpa%TYPE,
    p_new_gpa   OUT STUDENTS.gpa%TYPE
) IS
    v_avg_score NUMBER;
BEGIN
    SELECT gpa INTO p_old_gpa
    FROM STUDENTS
    WHERE student_id = p_student_id;

    v_avg_score := fn_student_average(p_student_id);

    IF v_avg_score IS NULL THEN
        p_new_gpa := p_old_gpa;
    ELSE
        p_new_gpa := ROUND(LEAST(4.00, v_avg_score / 25), 2);

        IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
            UPDATE STUDENTS
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            pr_log_action(
                'GPA_UPDATE', 
                p_student_id, 
                NULL, 
                'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') || ' -> New GPA: ' || p_new_gpa
            );
        END IF;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/
