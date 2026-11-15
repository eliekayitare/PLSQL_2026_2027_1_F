-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : records an action in REGISTRAR_LOG
-- Params  : p_action IN REGISTRAR_LOG.ACTION%TYPE,
--           p_student_id IN REGISTRAR_LOG.STUDENT_ID%TYPE,
--           p_course_id IN REGISTRAR_LOG.COURSE_ID%TYPE DEFAULT NULL,
--           p_details IN REGISTRAR_LOG.DETAILS%TYPE DEFAULT NULL
-- Returns : None
-- Rules   : R8, R9
-- Author  :Uwera Justine | ID: 28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details IN registrar_log.details%TYPE DEFAULT NULL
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
    )
    VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        USER,
        SYSDATE
    );
END;
/
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Returns : Updated score through p_score
-- Rules   : R5,R9
-- Author  : uwera justine | ID: 28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/
-- ===========================================
-- TEST: pr_round_score
-- Purpose : verifies rounding from 87.3 to 87.5
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before rounding: ' || v_score);

    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('After rounding: ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course
-- Params  : p_student_id IN STUDENTS.STUDENT_ID%TYPE,
--           p_course_id IN COURSES.COURSE_ID%TYPE,
--           p_message OUT VARCHAR2
-- Returns : Enrollment result through p_message
-- Rules   : R1, R2, R3, R4, R8,R9
-- Author  : Uwera Justine | ID:28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_result VARCHAR2(50);
    v_student_name VARCHAR2(101);
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Check enrollment eligibility
    v_result := fn_can_enroll(p_student_id, p_course_id);
    IF v_result = 'OK' THEN
        -- Get student name
        v_student_name := fn_student_name(p_student_id);
        -- Get course code
        SELECT course_code  INTO v_course_code FROM courses  WHERE course_id = p_course_id;
        -- Insert new enrollment
        INSERT INTO enrollments ( enrollment_id, student_id,course_id,  enrollment_date, grade,score,status  )
        VALUES ( enrollment_seq.NEXTVAL, p_student_id, p_course_id,SYSDATE,NULL, NULL, 'Active' );
        -- Log successful enrollment
        pr_log_action('ENROLL', p_student_id, p_course_id,'Student enrolled in course ' || v_course_code );
        p_message := 'Enrolled: ' || v_student_name ||' in ' || v_course_code;
    ELSE
        -- Log rejected enrollment
        pr_log_action('ENROLL_REJECTED',p_student_id, p_course_id,v_result);
        p_message := 'Rejected: ' || v_result;
    END IF;
END;
/
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : records a score and calculates its letter grade
-- Params  : p_enrollment_id IN ENROLLMENTS.ENROLLMENT_ID%TYPE,
--           p_score IN NUMBER,
--           p_message OUT VARCHAR2
-- Returns : Score result through p_message
-- Rules   : R5, R6, R8,R9
-- Author  :Uwera Justine | ID:28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_old_score enrollments.score%TYPE;
    v_new_score NUMBER;
    v_grade enrollments.grade%TYPE;
BEGIN
    -- Find enrollment information and old score
    BEGIN
        SELECT student_id, course_id, score
        INTO v_student_id, v_course_id, v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action(
                'SCORE_REJECTED',NULL,NULL,'Enrollment not found: ' || p_enrollment_id );
            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;
    -- Validate score (R5)
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action('SCORE_REJECTED',v_student_id, v_course_id, 'Invalid score: ' || p_score);
       p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;
    -- Round score using the existing procedure
    v_new_score := p_score;
    pr_round_score(v_new_score);
    -- Calculate letter grade using the existing function
    v_grade := fn_letter_grade(v_new_score);
    -- Update score and grade
    UPDATE enrollments
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;
    -- Check whether an enrollment was updated
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment not found: ' || p_enrollment_id
        );
        p_message := 'Rejected: enrollment not found';
    ELSE
        -- Log successful score update
        pr_log_action(
            'SCORE',
            v_student_id,
            v_course_id,
            'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', New score: ' || TO_CHAR(v_new_score)
        );
        p_message := 'Score saved: ' ||
                     TO_CHAR(v_new_score) ||
                     ' (' || v_grade || ')';
    END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates the GPA of a student
-- Params  : p_student_id IN STUDENTS.STUDENT_ID%TYPE,
--           p_old_gpa OUT NUMBER,
--           p_new_gpa OUT NUMBER
-- Returns : Old and new GPA through OUT parameters
-- Rules   : R7, R8,R9
-- Author  : Uwera Justine | ID: 28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa OUT NUMBER,
    p_new_gpa OUT NUMBER
)
IS
    v_current_gpa students.gpa%TYPE;
    v_average NUMBER;
BEGIN
    -- Get current GPA
    SELECT gpa INTO v_current_gpa  FROM students  WHERE student_id = p_student_id;
    p_old_gpa := v_current_gpa;
    p_new_gpa := v_current_gpa;
    -- Calculate average using existing function
    v_average := fn_student_average(p_student_id);
    -- Do not update if no graded courses exist
    IF v_average IS NULL THEN
        RETURN;
    END IF;
    -- Calculate new GPA using R7
    p_new_gpa := LEAST(
        ROUND(v_average / 25, 2),4.00);
    -- Update only when GPA changes
    IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN
        UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
        -- Log GPA change
        pr_log_action('GPA_UPDATE', p_student_id,NULL,'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||', New GPA: ' || TO_CHAR(p_new_gpa));
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END;
/

-- ===========================================
-- TEST: pr_round_score
-- Purpose : tests rounding of 87.3 to 87.5
-- Rules   : R5
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);

    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('After: ' || v_score);
END;
/
-- ===========================================
-- TEST: pr_enroll_student and pr_record_score
-- Purpose : tests enrollment and score recording
-- Rules   : R1, R2, R3, R4, R5, R6, R7, R8, R9
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(400);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
   -- Enroll student 1010 in course 103
    pr_enroll_student(
        p_student_id => 1010,
        p_course_id => 103,
        p_message => v_message
    );
    DBMS_OUTPUT.PUT_LINE('Enrollment: ' || v_message);
    -- Continue only if enrollment succeeded
    IF v_message LIKE 'Enrolled:%' THEN
        -- Find the newly generated enrollment ID
        SELECT MAX(enrollment_id)
        INTO v_enrollment_id
        FROM enrollments
        WHERE student_id = 1010
        AND course_id = 103;
        DBMS_OUTPUT.PUT_LINE(
            'Enrollment ID: ' || v_enrollment_id
        );
        -- Record score
        pr_record_score(
            p_enrollment_id => v_enrollment_id,
            p_score => 87.3,
            p_message => v_message
        );
        DBMS_OUTPUT.PUT_LINE('Score: ' || v_message);
        -- Recalculate GPA
        pr_recalculate_gpa(
            p_student_id => 1010,
            p_old_gpa => v_old_gpa,
            p_new_gpa => v_new_gpa
        );
        DBMS_OUTPUT.PUT_LINE(
            'Old GPA: ' || v_old_gpa
        );
        DBMS_OUTPUT.PUT_LINE(
            'New GPA: ' || v_new_gpa
        );
    END IF;
    -- Undo test changes
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Test changes rolled back.');
END;
/
SELECT
    object_name,
    status
FROM user_objects
WHERE object_type = 'PROCEDURE'
AND object_name LIKE 'PR_%'
ORDER BY object_name;