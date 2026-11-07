-- -*- mode: sql; -*-
-- vim: set filetype=sql :
-- ===========================================
-- PHASE 2: Core Procedures
-- Author : Nsabimana Gervais | ID: 29193
-- ===========================================

-- PROCEDURE: pr_log_action
-- Purpose : inserts one row into REGISTRAR_LOG using REGISTRAR_LOG_SEQ
-- Params : p_action IN VARCHAR2, p_student_id IN NUMBER, p_course_id IN NUMBER DEFAULT NULL, p_details IN VARCHAR2 DEFAULT NULL
-- Rules : R8, R9 (no commit/rollback)
CREATE OR REPLACE PROCEDURE pr_log_action(
    p_action IN VARCHAR2,
    p_student_id IN NUMBER DEFAULT NULL,
    p_course_id IN NUMBER DEFAULT NULL,
    p_details IN VARCHAR2 DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details, USER, SYSDATE);
EXCEPTION
    WHEN OTHERS THEN
        NULL; -- Don't let logging errors break the main logic
END pr_log_action;
/

-- PROCEDURE: pr_round_score
-- Purpose : rounds the value to nearest 0.5 and returns in same parameter
-- Params : p_score IN OUT NUMBER
-- Rules : R5
CREATE OR REPLACE PROCEDURE pr_round_score(p_score IN OUT NUMBER)
IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        NULL;
END pr_round_score;
/

-- Test pr_round_score
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('Score after rounding: ' || v_score);
END;
/

-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course if eligible
-- Params : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE, p_message OUT VARCHAR2
-- Rules : R1, R2, R3, R4, R8, R9
CREATE OR REPLACE PROCEDURE pr_enroll_student(
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_can_enroll_result VARCHAR2(50);
    v_student_name VARCHAR2(101);
    v_course_code courses.course_code%TYPE;
    v_enrollment_id NUMBER;
BEGIN
    v_can_enroll_result := fn_can_enroll(p_student_id, p_course_id);
    
    IF v_can_enroll_result = 'OK' THEN
        -- Get student name and course code for message
        v_student_name := fn_student_name(p_student_id);
        SELECT course_code INTO v_course_code FROM courses WHERE course_id = p_course_id;
        
        -- Insert enrollment
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_enrollment_id FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
        VALUES (v_enrollment_id, p_student_id, p_course_id, SYSDATE, 'Active');
        
        -- Log enrollment
        pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in course');
        
        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code;
    ELSE
        -- Log rejected enrollment
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_can_enroll_result);
        p_message := 'Rejected: ' || v_can_enroll_result;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        p_message := 'Error: ' || SQLERRM;
END pr_enroll_student;
/

-- PROCEDURE: pr_record_score
-- Purpose : records a score for an enrollment
-- Params : p_enrollment_id IN enrollments.enrollment_id%TYPE, p_score IN NUMBER, p_message OUT VARCHAR2
-- Rules : R5, R6, R8, R9
CREATE OR REPLACE PROCEDURE pr_record_score(
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_score NUMBER := p_score;
    v_old_score enrollments.score%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_letter_grade VARCHAR2(2);
    v_count NUMBER;
BEGIN
    -- Check if score is valid
    IF p_score < 0 OR p_score > 100 THEN
        -- Get enrollment details for logging
        BEGIN
            SELECT student_id, course_id, score INTO v_student_id, v_course_id, v_old_score
            FROM enrollments WHERE enrollment_id = p_enrollment_id;
            pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Score ' || p_score || ' out of range');
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pr_log_action('SCORE_REJECTED', NULL, NULL, 'Score ' || p_score || ' for invalid enrollment ' || p_enrollment_id);
        END;
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;
    
    -- Check if enrollment exists
    SELECT COUNT(*), MAX(student_id), MAX(course_id), MAX(score)
    INTO v_count, v_student_id, v_course_id, v_old_score
    FROM enrollments
    WHERE enrollment_id = p_enrollment_id;
    
    IF v_count = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL, 'Score for enrollment ' || p_enrollment_id || ' not found');
        p_message := 'Rejected, enrollment not found';
        RETURN;
    END IF;
    
    -- Round score
    pr_round_score(v_score);
    
    -- Get letter grade
    v_letter_grade := fn_letter_grade(v_score);
    
    -- Update enrollment
    UPDATE enrollments
    SET score = v_score, grade = v_letter_grade
    WHERE enrollment_id = p_enrollment_id;
    
    -- Log score change
    pr_log_action('SCORE', v_student_id, v_course_id, 
                  'Old: ' || NVL(TO_CHAR(v_old_score), 'NULL') || ', New: ' || v_score || ', Grade: ' || v_letter_grade);
    
    p_message := 'Score saved: ' || v_score || ' (' || v_letter_grade || ')';
EXCEPTION
    WHEN OTHERS THEN
        p_message := 'Error: ' || SQLERRM;
END pr_record_score;
/

-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates GPA for a student
-- Params : p_student_id IN students.student_id%TYPE, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER
-- Rules : R7, R8, R9
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
    p_student_id IN students.student_id%TYPE,
    p_old_gpa OUT NUMBER,
    p_new_gpa OUT NUMBER
)
IS
    v_current_gpa students.gpa%TYPE;
    v_avg_score NUMBER;
    v_new_gpa NUMBER;
    v_graded_count NUMBER;
BEGIN
    -- Get current GPA
    SELECT gpa INTO v_current_gpa FROM students WHERE student_id = p_student_id;
    p_old_gpa := v_current_gpa;
    
    -- Count graded courses
    SELECT COUNT(*), fn_student_average(p_student_id)
    INTO v_graded_count, v_avg_score
    FROM enrollments
    WHERE student_id = p_student_id
    AND score IS NOT NULL;
    
    -- If no graded courses, return current GPA
    IF v_graded_count = 0 OR v_avg_score IS NULL THEN
        p_new_gpa := v_current_gpa;
        RETURN;
    END IF;
    
    -- Calculate new GPA: average / 25, rounded to 2 decimal places, never above 4.00
    v_new_gpa := ROUND(v_avg_score / 25, 2);
    IF v_new_gpa > 4.00 THEN
        v_new_gpa := 4.00;
    END IF;
    
    p_new_gpa := v_new_gpa;
    
    -- If GPA changed, update and log
    IF NVL(v_new_gpa, 0) != NVL(v_current_gpa, 0) THEN
        UPDATE students
        SET gpa = v_new_gpa
        WHERE student_id = p_student_id;
        
        pr_log_action('GPA_UPDATE', p_student_id, NULL, 
                      'Old GPA: ' || v_current_gpa || ', New GPA: ' || v_new_gpa);
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
    WHEN OTHERS THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/
