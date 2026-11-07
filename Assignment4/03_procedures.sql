-- ============================================================================
-- SCRIPT: 03_procedures.sql
-- PHASE : Phase 2 - Core Procedures
-- ============================================================================

-- ============================================================================
-- PROCEDURE: pr_log_action
-- Purpose  : Inserts an event row into REGISTRAR_LOG
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--            p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules    : R8, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE DEFAULT NULL
) AS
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

-- ============================================================================
-- PROCEDURE: pr_round_score
-- Purpose  : Rounds a score to nearest 0.5 using basic arithmetic
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) AS
BEGIN
    IF p_score IS NOT NULL THEN 
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- Short test block to verify pr_round_score
SET SERVEROUTPUT ON;
DECLARE 
    v_test NUMBER := 87.3;
BEGIN
    pr_round_score(v_test);
    DBMS_OUTPUT.PUT_LINE('Rounded 87.3 is: ' || v_test);
END;
/

-- ============================================================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : Enrolls student if eligible, else logs rejection
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
-- Rules    : R1, R2, R3, R4, R8, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) AS
    v_status      VARCHAR2(50);
    v_course_code courses.course_code%TYPE;
    v_stud_name   VARCHAR2(100);
BEGIN
    -- Evaluate eligibility first and store into v_status
    v_status := fn_can_enroll(p_student_id, p_course_id);

    IF v_status = 'OK' THEN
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

        SELECT course_code INTO v_course_code FROM courses WHERE course_id = p_course_id;
        v_stud_name := fn_student_name(p_student_id);

        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled successfully');
        p_message := 'Enrolled: ' || v_stud_name || ' in ' || v_course_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_status);
        p_message := 'Rejected: ' || v_status;
    END IF;
END pr_enroll_student;
/

-- ============================================================================
-- PROCEDURE: pr_record_score
-- Purpose  : Validates, rounds, and saves enrollment score and grade
-- Params   : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--            p_score         IN  enrollments.score%TYPE
--            p_message       OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
) AS
    v_rounded_score NUMBER := p_score;
    v_grade         VARCHAR2(2);
    v_student_id    enrollments.student_id%TYPE;
    v_course_id     enrollments.course_id%TYPE;
    v_old_score     enrollments.score%TYPE;
BEGIN
    -- Check range 0 to 100 (R5)
    IF p_score < 0 OR p_score > 100 THEN
        -- Retrieve student/course if enrollment exists, else pass nulls
        BEGIN
            SELECT student_id, course_id
              INTO v_student_id, v_course_id
              FROM enrollments
             WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_student_id := NULL;
                v_course_id  := NULL;
        END;

        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Score ' || p_score || ' out of bounds');
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;

    -- Look up enrollment details
    BEGIN
        SELECT student_id, course_id, score
          INTO v_student_id, v_course_id, v_old_score
          FROM enrollments
         WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment not found');
            p_message := 'Rejected, enrollment not found';
            RETURN;
    END;
    
    -- Round score and resolve grade
    pr_round_score(v_rounded_score);
    v_grade := fn_letter_grade(v_rounded_score);

    UPDATE enrollments
       SET score = v_rounded_score,
           grade = v_grade
     WHERE enrollment_id = p_enrollment_id;

    pr_log_action(
        'SCORE',
        v_student_id,
        v_course_id,
        'Old score: ' || v_old_score || ', New Score: ' || v_rounded_score
    );

    p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
END pr_record_score;
/

-- ============================================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : Recomputes GPA and updates STUDENTS table (Rule R7)
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE
--            p_new_gpa    OUT students.gpa%TYPE
-- Rules    : R7, R8, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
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

    -- If no graded courses exist, GPA remains unchanged
    IF v_avg IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    -- Rule R7: average / 25, rounded to 2 decimals, maximum 4.00
    p_new_gpa := ROUND(v_avg / 25, 2);
    IF p_new_gpa > 4.00 THEN 
        p_new_gpa := 4.00;
    END IF;

    IF p_new_gpa <> p_old_gpa OR p_old_gpa IS NULL THEN
        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        pr_log_action(
            'GPA_UPDATE',
            p_student_id,
            NULL,
            'Old GPA: ' || p_old_gpa || ', New GPA: ' || p_new_gpa
        );
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN 
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/