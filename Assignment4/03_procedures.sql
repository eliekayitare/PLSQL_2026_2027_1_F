-- ============================================================================
-- SCRIPT  : 03_procedures.sql
-- PURPOSE : Phase 2 - Core Procedures for AUCA Registrar Module
-- MODULE  : AUCA Registrar Module
-- RULES   : R1, R2, R3, R4, R5, R6, R7, R8, R9
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 2.1 PROCEDURE: pr_log_action
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_log_action
-- Purpose  : Inserts an audit trail record into REGISTRAR_LOG
-- Params   : p_action     IN VARCHAR2
--            p_student_id IN NUMBER
--            p_course_id  IN NUMBER DEFAULT NULL
--            p_details    IN VARCHAR2 DEFAULT NULL
-- Rules    : R8, R9
-- Author   : [Your Name]  ID: [Your ID]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_log_action(
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (
        log_id,
        action,
        student_id,
        course_id,
        details,
        logged_by,
        logged_at
    ) VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        USER,
        SYSDATE
    );
END pr_log_action;
/

-- ----------------------------------------------------------------------------
-- 2.2 PROCEDURE: pr_round_score
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_round_score
-- Purpose  : Rounds a score value to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_round_score(
    p_score IN OUT NUMBER
)
IS
BEGIN
    IF p_score IS NOT NULL THEN
        -- Multiplying by 2, rounding to whole integer, then dividing by 2
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- ----------------------------------------------------------------------------
-- 2.3 PROCEDURE: pr_enroll_student
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : Enrolls an active student into a course after business rule validation
-- Params   : p_student_id IN NUMBER
--            p_course_id  IN NUMBER
--            p_message    OUT VARCHAR2
-- Rules    : R1, R2, R3, R4, R8, R9
-- Author   : [Your Name]  ID: [Your ID]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student(
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_message    OUT VARCHAR2
)
IS
    v_verdict     VARCHAR2(50);
    v_course_code courses.course_code%TYPE;
    v_stu_name    VARCHAR2(100);
BEGIN
    -- Evaluate rules in order using helper function
    v_verdict := fn_can_enroll(p_student_id, p_course_id);

    IF v_verdict = 'OK' THEN
        -- Insert new active enrollment
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            grade,
            score,
            status
        ) VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            NULL,
            NULL,
            'Active'
        );

        -- Lookup course code for message formatting
        SELECT course_code INTO v_course_code FROM courses WHERE course_id = p_course_id;
        v_stu_name := fn_student_name(p_student_id);

        -- Audit logging (Rule R8)
        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled successfully');

        p_message := 'Enrolled: ' || v_stu_name || ' in ' || v_course_code;
    ELSE
        -- Rule failed: Record rejection in log and output message
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_verdict);
        p_message := 'Rejected: ' || v_verdict;
    END IF;
END pr_enroll_student;
/

-- ----------------------------------------------------------------------------
-- 2.4 PROCEDURE: pr_record_score
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_record_score
-- Purpose  : Records, rounds, and assigns letter grades to an enrollment
-- Params   : p_enrollment_id IN NUMBER
--            p_score         IN NUMBER
--            p_message       OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_record_score(
    p_enrollment_id IN NUMBER,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_rounded_score NUMBER;
    v_letter        VARCHAR2(2);
    v_old_score     NUMBER;
    v_student_id    NUMBER;
    v_course_id     NUMBER;
BEGIN
    -- Check score domain boundary (Rule R5)
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        BEGIN
            SELECT student_id, course_id INTO v_student_id, v_course_id
            FROM enrollments WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_student_id := NULL;
                v_course_id := NULL;
        END;
        
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Score outside allowed range 0-100: ' || p_score);
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;

    -- Round score using procedure (Rule R5)
    v_rounded_score := p_score;
    pr_round_score(v_rounded_score);

    -- Calculate corresponding letter grade (Rule R6)
    v_letter := fn_letter_grade(v_rounded_score);

    -- Retrieve current score and identifiers before update
    BEGIN
        SELECT score, student_id, course_id 
        INTO v_old_score, v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment ID not found: ' || p_enrollment_id);
            p_message := 'Rejected, enrollment not found';
            RETURN;
    END;

    -- Update enrollment record
    UPDATE enrollments
    SET score = v_rounded_score,
        grade = v_letter
    WHERE enrollment_id = p_enrollment_id;

    -- Verify row was updated via SQL%ROWCOUNT
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Enrollment ID not found: ' || p_enrollment_id);
        p_message := 'Rejected, enrollment not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id, 
                      'Old: ' || NVL(TO_CHAR(v_old_score), 'NULL') || ', New: ' || v_rounded_score);
        p_message := 'Score saved: ' || v_rounded_score || ' (' || v_letter || ')';
    END IF;
END pr_record_score;
/

-- ----------------------------------------------------------------------------
-- 2.5 PROCEDURE: pr_recalculate_gpa
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : Recalculates student GPA from graded courses
-- Params   : p_student_id IN NUMBER
--            p_old_gpa    OUT NUMBER
--            p_new_gpa    OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
    p_student_id IN NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
)
IS
    v_avg      NUMBER;
    v_calc_gpa NUMBER;
BEGIN
    -- Retrieve stored GPA
    SELECT gpa INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    -- Compute average across graded courses using helper function
    v_avg := fn_student_average(p_student_id);

    -- Rule R7: If no graded courses exist, GPA remains unchanged
    IF v_avg IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    -- Rule R7: GPA = average / 25, rounded to 2 decimal places, maximum 4.00
    v_calc_gpa := LEAST(ROUND(v_avg / 25, 2), 4.00);
    p_new_gpa := v_calc_gpa;

    -- If GPA changed, update STUDENTS table and write to audit log
    IF (p_old_gpa IS NULL) OR (v_calc_gpa != p_old_gpa) THEN
        UPDATE students
        SET gpa = v_calc_gpa
        WHERE student_id = p_student_id;

        pr_log_action('GPA_UPDATE', p_student_id, NULL, 
                      'GPA updated from ' || NVL(TO_CHAR(p_old_gpa, '0.00'), 'NULL') || 
                      ' to ' || TO_CHAR(v_calc_gpa, '0.00'));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/

-- ----------------------------------------------------------------------------
-- TEST SCRIPT: Verifying pr_round_score IN OUT parameter behavior (Task 2.2)
-- ----------------------------------------------------------------------------

DECLARE
    v_test_val NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Testing pr_round_score ---');
    DBMS_OUTPUT.PUT_LINE('Before rounding: ' || v_test_val);
    pr_round_score(v_test_val);
    DBMS_OUTPUT.PUT_LINE('After rounding : ' || v_test_val);
END;
/