SET SERVEROUTPUT ON;
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE,
--           p_student_id IN registrar_log.student_id%TYPE,
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules   : R8,R9 
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
) IS
BEGIN
    -- logged_by and logged_at fill themselves from the column defaults (USER, SYSDATE)
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
BEGIN
    -- double the score, round to a whole number, then halve it
    -- example: 87.3 -> 174.6 -> 175 -> 87.5
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/
-- TEST: a variable holding 87.3 must hold 87.5 after the call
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
-- Purpose : enrolls a student if fn_can_enroll says OK, otherwise rejects
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE,
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) IS
    v_result VARCHAR2(30);
    v_code   courses.course_code%TYPE;
BEGIN
    -- let fn_can_enroll decide, so the rules are not repeated here
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        -- new enrollment: today's date, Active, no grade or score
        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                SYSDATE, 'Active');

        SELECT course_code
          INTO v_code
          FROM courses
         WHERE course_id = p_course_id;

        p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
        pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
    ELSE
        -- nothing is inserted, the reason goes to the log
        p_message := 'Rejected: ' || v_result;
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    END IF;
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--           p_score         IN enrollments.score%TYPE,
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
) IS
    v_score   enrollments.score%TYPE := p_score;
    v_student enrollments.student_id%TYPE;
    v_course  enrollments.course_id%TYPE;
    v_old     enrollments.score%TYPE;
    v_grade   enrollments.grade%TYPE;
    v_txt     VARCHAR2(10);
BEGIN
    -- read the enrollment first, so the log can show the student, course and old score
    -- if the enrollment does not exist the variables stay NULL
    BEGIN
        SELECT student_id, course_id, score
          INTO v_student, v_course, v_old
          FROM enrollments
         WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
    END;

    -- R5: the score must be between 0 and 100
    IF v_score IS NULL OR v_score < 0 OR v_score > 100 THEN
        p_message := 'Rejected: score must be between 0 and 100';
        pr_log_action('SCORE_REJECTED', v_student, v_course,
                      'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
    ELSE
        -- R5: round to the nearest 0.5, R6: get the letter grade
        pr_round_score(v_score);
        v_grade := fn_letter_grade(v_score);

        UPDATE enrollments
           SET score = v_score,
               grade = v_grade
         WHERE enrollment_id = p_enrollment_id;

        -- SQL%ROWCOUNT is 0 when no enrollment has this ID
        IF SQL%ROWCOUNT = 0 THEN
            p_message := 'Rejected: enrollment not found';
            pr_log_action('SCORE_REJECTED', NULL, NULL,
                          'Enrollment ' || p_enrollment_id || ' not found');
        ELSE
            -- FM990.9 removes trailing zeros, RTRIM removes the leftover dot (91.0 -> 91)
            v_txt := RTRIM(TO_CHAR(v_score, 'FM990.9'), '.');
            p_message := 'Score saved: ' || v_txt || ' (' || v_grade || ')';
            pr_log_action('SCORE', v_student, v_course,
                          'Enrollment ' || p_enrollment_id || ': old score '
                          || NVL(TO_CHAR(v_old), 'none') || ' -> new score ' || v_txt);
        END IF;
    END IF;
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates a student's GPA from the graded scores
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_old_gpa    OUT students.gpa%TYPE,
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7, R8, R9
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
) IS
    v_avg NUMBER;
BEGIN
    -- the current GPA
    SELECT gpa
      INTO p_old_gpa
      FROM students
     WHERE student_id = p_student_id;

    v_avg := fn_student_average(p_student_id);

    IF v_avg IS NULL THEN
        -- R7: nothing graded, so nothing changes
        p_new_gpa := p_old_gpa;
    ELSE
        -- R7: average / 25, 2 decimals, never above 4.00
        p_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4);

        IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
            UPDATE students
               SET gpa = p_new_gpa
             WHERE student_id = p_student_id;
            pr_log_action('GPA_UPDATE', p_student_id, NULL,
                          'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
        END IF;
    END IF;
EXCEPTION
    -- unknown student: return NULLs and change nothing
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/

