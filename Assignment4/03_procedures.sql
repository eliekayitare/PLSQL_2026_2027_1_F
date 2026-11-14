-- ===========================================
-- SCRIPT  : 03_procedures.sql
-- Phase   : 2 - Core Procedures (30 pts)
-- Purpose : the five procedures staff will call
-- Rules   : R1-R9, all through fn_can_enroll and pr_log_action
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- R9: nothing here COMMITs or ROLLBACKs. The caller decides.
-- Every write goes through pr_log_action, which is why it is
-- created first.
-- ===========================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON
SET VERIFY OFF

COLUMN object_name FORMAT A24 HEADING 'OBJECT'
COLUMN status      FORMAT A10 HEADING 'STATUS'


-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action     IN  registrar_log.action%TYPE
--           p_student_id IN  registrar_log.student_id%TYPE
--           p_course_id  IN  registrar_log.course_id%TYPE  DEFAULT NULL
--           p_details    IN  registrar_log.details%TYPE    DEFAULT NULL
-- Rules   : R8
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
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
    -- logged_by and logged_at come from the column DEFAULTs (USER, SYSDATE)
END pr_log_action;
/


-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 in place
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER)
IS
BEGIN
    -- x * 2 makes each 0.5 step an integer, so a single ROUND is enough:
    -- 87.3 -> 174.6 -> 175 -> 87.5
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/


-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrols a student in a course, or explains the rejection
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (all through fn_can_enroll), R8
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_check VARCHAR2(30);
    v_name  VARCHAR2(100);
    v_code  courses.course_code%TYPE;
BEGIN
    -- All six rules live in fn_can_enroll; this procedure only reacts
    v_check := fn_can_enroll(p_student_id, p_course_id);

    IF v_check = 'OK' THEN
        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = p_course_id;

        v_name := fn_student_name(p_student_id);

        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, grade, score, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                TRUNC(SYSDATE), NULL, NULL, 'Active');

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_code);
        p_message := 'Enrolled: ' || v_name || ' in ' || v_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
        p_message := 'Rejected: ' || v_check;
    END IF;
END pr_enroll_student;
/


-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score plus its letter grade
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  NUMBER
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_old_grade  enrollments.grade%TYPE;
    v_score      NUMBER;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- R5, first half: reject anything outside 0-100 before touching the row
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment ' || p_enrollment_id || ': score ' ||
                      NVL(TO_CHAR(p_score), 'NULL') || ' outside 0-100');
        p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL') ||
                     ' is outside 0-100';
        RETURN;
    END IF;

    -- R5, second half: round to the nearest 0.5 through the other procedure
    v_score := p_score;
    pr_round_score(v_score);
    v_grade := fn_letter_grade(v_score);

    -- Old values are needed for the log details
    BEGIN
        SELECT student_id, course_id, score, grade
        INTO   v_student_id, v_course_id, v_old_score, v_old_grade
        FROM   enrollments
        WHERE  enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action('SCORE_REJECTED', NULL, NULL,
                          'Enrollment ' || p_enrollment_id || ' not found');
            p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
            RETURN;
    END;

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    -- The not-found guard the brief asks for; it also covers a row
    -- disappearing between the SELECT above and this UPDATE.
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id || ' not found');
        p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
        RETURN;
    END IF;

    pr_log_action('SCORE', v_student_id, v_course_id,
                  'Score ' || NVL(TO_CHAR(v_old_score), 'none') ||
                  ' -> ' || TO_CHAR(v_score));
    p_message := 'Score saved: ' || TO_CHAR(v_score) ||
                 ' (' || v_grade || ')';
END pr_record_score;
/


-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA with rule R7
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7, R8
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_old students.gpa%TYPE;
    v_avg NUMBER;
    v_new students.gpa%TYPE;
BEGIN
    BEGIN
        SELECT gpa
        INTO   v_old
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
            RETURN;
    END;

    v_avg := fn_student_average(p_student_id);

    -- R7: only recalculated when the student has at least one graded course
    IF v_avg IS NULL THEN
        p_old_gpa := v_old;
        p_new_gpa := v_old;
        RETURN;
    END IF;

    v_new := LEAST(ROUND(v_avg / 25, 2), 4.00);

    p_old_gpa := v_old;
    p_new_gpa := v_new;

    IF v_new <> NVL(v_old, -1) THEN
        UPDATE students
        SET    gpa = v_new
        WHERE  student_id = p_student_id;

        pr_log_action('GPA_UPDATE', p_student_id, NULL,
                      'GPA ' || NVL(TO_CHAR(v_old), 'none') ||
                      ' -> ' || TO_CHAR(v_new));
    END IF;
END pr_recalculate_gpa;
/


-- ---------------------------------------------------------------
-- 2.6  Test: pr_round_score (required by task 2.2)
-- ---------------------------------------------------------------
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('87.3 after pr_round_score -> ' || v_score);
    IF v_score = 87.5 THEN
        DBMS_OUTPUT.PUT_LINE('PASS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL');
    END IF;

    v_score := 91.2;
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('91.2 after pr_round_score -> ' || v_score);
END;
/

-- All five procedures must report VALID.
SELECT object_name, status
FROM   user_objects
WHERE  object_type = 'PROCEDURE'
AND    object_name IN ('PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA')
ORDER  BY object_name;
