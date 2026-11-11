-- =========================================================
-- Assignment 4: Registrar Module
-- Script  : 03_procedures.sql (Phase 2: core procedures)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- =========================================================

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row into REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE   DEFAULT NULL
-- Rules   : R8 (R9: no COMMIT or ROLLBACK here)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id,
                               details, logged_by, logged_at)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            p_details, USER, SYSDATE);
END pr_log_action;
/
-- Test: positional, default and named notation, then ROLLBACK
BEGIN
    pr_log_action('ENROLL', 1001, 101, 'Test log entry');
    pr_log_action('GPA_UPDATE', 1010);
    pr_log_action(p_action     => 'SCORE_REJECTED',
                  p_student_id => 1001,
                  p_details    => 'Named notation test');
END;
/
SELECT log_id, action, student_id, course_id, details, logged_by, logged_at
FROM   registrar_log
ORDER  BY log_id;
ROLLBACK;
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;


-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 (e.g. 87.3 -> 87.5)
-- Params  : p_score IN OUT NUMBER
--           (receives the raw score, returns the rounded score;
--            a NULL stays NULL)
-- Rules   : R5 (R9: no COMMIT or ROLLBACK here)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/
-- Test: the variable holds the new value after the call
SET SERVEROUTPUT ON

DECLARE
    v_score NUMBER;
BEGIN
    v_score := 87.3;
    DBMS_OUTPUT.PUT_LINE('Before: 87.3');
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After : ' || v_score);

    v_score := 91.2;
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('91.2 -> ' || v_score);

    v_score := 74.75;
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('74.75 -> ' || v_score);

    v_score := 60;
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('60 -> ' || v_score);
END;
/


-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course if all rules pass,
--           otherwise rejects and logs the reason
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
--           ('Enrolled: [name] in [code]' or 'Rejected: [reason]')
-- Rules   : R1, R2, R3, R4 (through fn_can_enroll), R8
--           (R9: no COMMIT or ROLLBACK here)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_check VARCHAR2(30);
    v_code  courses.course_code%TYPE;
BEGIN
    v_check := fn_can_enroll(p_student_id, p_course_id);

    IF v_check = 'OK' THEN
        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, grade, score, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                SYSDATE, NULL, NULL, 'Active');

        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = p_course_id;

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_code);
        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_code;
    ELSE
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
        p_message := 'Rejected: ' || v_check;
    END IF;
END pr_enroll_student;
/
-- Test: one success and three rejections (changes are rolled back afterwards)
SET SERVEROUTPUT ON

DECLARE
    v_msg VARCHAR2(200);
BEGIN
    pr_enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('1010 in 103 -> ' || v_msg);

    pr_enroll_student(1001, 101, v_msg);
    DBMS_OUTPUT.PUT_LINE('1001 in 101 -> ' || v_msg);

    pr_enroll_student(1016, 110, v_msg);
    DBMS_OUTPUT.PUT_LINE('1016 in 110 -> ' || v_msg);

    pr_enroll_student(9999, 101, v_msg);
    DBMS_OUTPUT.PUT_LINE('9999 in 101 -> ' || v_msg);
END;
/

-- Evidence: what the procedure wrote
SELECT log_id, action, student_id, course_id, details
FROM   registrar_log
ORDER  BY log_id;

SELECT enrollment_id, student_id, course_id, enrollment_date, grade, score, status
FROM   enrollments
WHERE  student_id = 1010 AND course_id = 103;

ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)   AS enrollments_after_rollback,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows_after_rollback
FROM   dual;


-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  NUMBER
--           p_message       OUT VARCHAR2
--           ('Score saved: 87.5 (B)' or 'Rejected: [reason]')
-- Rules   : R5, R6 (through fn_letter_grade), R8
--           (R9: no COMMIT or ROLLBACK here)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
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
    v_new_score  NUMBER;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- Look up old values (MAX returns NULLs instead of an error when no row exists)
    SELECT MAX(student_id), MAX(course_id), MAX(score)
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;

    -- R5: score must be between 0 and 100
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id
                      || ': invalid score ' || NVL(TO_CHAR(p_score), 'NULL'));
        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;

    -- R5: round to the nearest 0.5, then compute the letter grade (R6)
    v_new_score := p_score;
    pr_round_score(v_new_score);
    v_grade := fn_letter_grade(v_new_score);

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    -- No row updated means the enrollment ID does not exist
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment ' || p_enrollment_id || ' not found');
        p_message := 'Rejected: enrollment not found';
    ELSE
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Enrollment ' || p_enrollment_id
                      || ': old score ' || NVL(TO_CHAR(v_old_score), 'none')
                      || ', new score ' || RTRIM(TO_CHAR(v_new_score, 'FM990.9'), '.'));
        p_message := 'Score saved: '
                     || RTRIM(TO_CHAR(v_new_score, 'FM990.9'), '.')
                     || ' (' || v_grade || ')';
    END IF;
END pr_record_score;
/
-- Test: save, update, reject out-of-range, reject unknown enrollment
SET SERVEROUTPUT ON

DECLARE
    v_msg VARCHAR2(200);
BEGIN
    pr_record_score(3, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment 3, 87.3  -> ' || v_msg);

    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment 3, 91.2  -> ' || v_msg);

    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment 5, 105   -> ' || v_msg);

    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enrollment 9999, 80 -> ' || v_msg);
END;
/

-- Evidence
SELECT enrollment_id, student_id, score, grade
FROM   enrollments
WHERE  enrollment_id IN (3, 5);

SELECT log_id, action, student_id, course_id, details
FROM   registrar_log
ORDER  BY log_id;

ROLLBACK;

SELECT enrollment_id, score, grade
FROM   enrollments
WHERE  enrollment_id IN (3, 5);


-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates a student's GPA from graded scores
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE (GPA before the call)
--           p_new_gpa    OUT students.gpa%TYPE (GPA after the call;
--                        equal to p_old_gpa when nothing is graded
--                        or the value does not change)
--           Both OUT values are NULL if the student does not exist.
-- Rules   : R7, R8 (R9: no COMMIT or ROLLBACK here)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_avg NUMBER;
    v_gpa students.gpa%TYPE;
BEGIN
    -- Current GPA (NULL OUT values if the student does not exist)
    BEGIN
        SELECT gpa
        INTO   v_gpa
        FROM   students
        WHERE  student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
            RETURN;
    END;

    p_old_gpa := v_gpa;
    p_new_gpa := v_gpa;

    -- R7: only recalculate when at least one course is graded
    v_avg := fn_student_average(p_student_id);
    IF v_avg IS NULL THEN
        RETURN;
    END IF;

    -- R7: average / 25, 2 decimals, never above 4.00
    p_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4.00);

    IF v_gpa IS NULL OR p_new_gpa <> v_gpa THEN
        UPDATE students
        SET    gpa = p_new_gpa
        WHERE  student_id = p_student_id;

        pr_log_action('GPA_UPDATE', p_student_id, NULL,
                      'GPA changed from ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'none')
                      || ' to ' || TO_CHAR(p_new_gpa, 'FM0.00'));
    END IF;
END pr_recalculate_gpa;
/
-- Test: GPA change, repeat call (no change), unknown student
SET SERVEROUTPUT ON

DECLARE
    v_msg VARCHAR2(200);
    v_old students.gpa%TYPE;
    v_new students.gpa%TYPE;
BEGIN
    -- Give student 1001 a new graded score first (enrollment 3), then recalculate
    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('Score   : ' || v_msg);

    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('1001 1st call: ' || v_old || ' -> ' || v_new);

    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('1001 2nd call: ' || v_old || ' -> ' || v_new || ' (no change)');

    pr_recalculate_gpa(9999, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('9999 call    : old=' || NVL(TO_CHAR(v_old), 'NULL')
                         || ', new=' || NVL(TO_CHAR(v_new), 'NULL'));
END;
/

-- Evidence
SELECT student_id, gpa FROM students WHERE student_id = 1001;

SELECT log_id, action, student_id, details
FROM   registrar_log
ORDER  BY log_id;

ROLLBACK;

SELECT student_id, gpa FROM students WHERE student_id = 1001;