-- ============================================================
-- File    : 03_procedures.sql
-- Phase   : 2 - Core procedures
-- Benitha Laura Iribagiza 29594
-- Course  : INSY 8311 - Database Development with PL/SQL
-- ============================================================

-- ===========================================
-- PROCEDURE: pr_log_action
-- It inserts one row into REGISTRAR_LOG
-- Parameters   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE (default NULL)
--            p_details    IN registrar_log.details%TYPE   (default NULL)
-- Rules    : R8, R9
-- Benitha Laura Iribagiza 29594
-- ===========================================

SET SERVEROUTPUT ON;
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
BEGIN
    
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- It rounds a score to the nearest 0.5
-- Parameters  : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Benitha Laura Iribagiza 29594
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- It enrolls a student in a course if all rules allow it
-- Parameters   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
-- Rules    : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
-- Benitha Laura Iribagiza 29594
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(30);
    v_course_code courses.course_code%TYPE;
BEGIN

    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                SYSDATE, 'Active');

        SELECT course_code INTO v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_course_code);

        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_course_code;
    ELSE

        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);

        p_message := 'Rejected: ' || v_result;
    END IF;
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- It saves a score and its letter grade for an enrollment
-- Parameters   : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--            p_score         IN  enrollments.score%TYPE
--            p_message       OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Benitha Laura Iribagiza 29594
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
BEGIN
    
    SELECT MAX(student_id), MAX(course_id), MAX(score)
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;

    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN

        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Score ' || p_score || ' is outside 0 to 100');

        p_message := 'Rejected: score must be between 0 and 100, score unchanged';
    ELSE
        v_new_score := p_score;
        pr_round_score(v_new_score);
        v_grade := fn_letter_grade(v_new_score);

        UPDATE enrollments
        SET    score = v_new_score,
               grade = v_grade
        WHERE  enrollment_id = p_enrollment_id;

        IF SQL%ROWCOUNT = 0 THEN
            pr_log_action('SCORE_REJECTED', NULL, NULL,
                          'Enrollment ' || p_enrollment_id || ' not found');

            p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
        ELSE
            pr_log_action('SCORE', v_student_id, v_course_id,
                          'Score changed from ' || NVL(TO_CHAR(v_old_score), 'none')
                          || ' to ' || v_new_score);

            p_message := 'Score saved: ' || v_new_score || ' (' || v_grade || ')';
        END IF;
    END IF;
END pr_record_score;
/



-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- It recalculates one student's GPA from the graded scores
-- Parameters: p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE
--            p_new_gpa    OUT students.gpa%TYPE
-- Rules    : R7, R8, R9
-- Benitha Laura Iribagiza 29594
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_average NUMBER;
BEGIN
    SELECT gpa INTO p_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;

    v_average := fn_student_average(p_student_id);

    IF v_average IS NULL THEN
        
        p_new_gpa := p_old_gpa;
    ELSE
  
        p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4);

        IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
            UPDATE students
            SET    gpa = p_new_gpa
            WHERE  student_id = p_student_id;

            
            pr_log_action('GPA_UPDATE', p_student_id,
                          p_details => 'GPA changed from '
                                       || TO_CHAR(p_old_gpa, 'FM0.00') || ' to '
                                       || TO_CHAR(p_new_gpa, 'FM0.00'));
        END IF;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN          
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/

-- ------------------------------------------------------------
-- Test 1 (required): 87.3 becomes 87.5 after pr_round_score
-- ------------------------------------------------------------
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/

-- ------------------------------------------------------------
-- Test 2: a quick try of the other procedures.
-- The caller ends with ROLLBACK, so no data is changed.
-- ------------------------------------------------------------
DECLARE
    v_message VARCHAR2(200);
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    pr_enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_enroll_student(1001, 101, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('GPA of 1001: ' || v_old_gpa || ' -> ' || v_new_gpa);

    ROLLBACK;
END;
/


