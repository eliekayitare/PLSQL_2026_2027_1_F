-- 03_procedures.sql 
--| Phase 2 
SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG 
-- Params :p_action     IN registrar_log.action%TYPE
--p_student_id IN registrar_log.student_id%TYPE
--p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules : R8, R9 
-- Author : Rwigamba Irakoze Corban | ID: 20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log
        (log_id, action, student_id, course_id, details, logged_by, logged_at)
    VALUES
        (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
         SUBSTR(p_details, 1, 400), USER, SYSDATE);
END pr_log_action;
/
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 and returns it in the same parameter
-- Params : p_score IN OUT NUMBER
-- Rules : R5
-- Author : Rwigamba Irakoze Corban ID:20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER)
IS
BEGIN
p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/
DECLARE
v_score NUMBER := 87.3;
BEGIN
DBMS_OUTPUT.PUT_LINE('un rounded score: ' || v_score);
pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
END;
/
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student if fn_can_enroll says OK, otherwise logs the rejection
-- Params : p_student_id IN students.student_id%TYPE
-- p_course_id  IN courses.course_id%TYPE
--p_message    OUT VARCHAR2
-- Rules : R1, R2, R3, R4 (via fn_can_enroll), R8, R9
-- Author : Rwigamba Irakoze Corban | ID: 20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
v_result VARCHAR2(50);
v_code   courses.course_code%TYPE;
BEGIN
v_result := fn_can_enroll(p_student_id, p_course_id);
IF v_result = 'OK' THEN
INSERT INTO enrollments
(enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
VALUES
(enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, NULL, NULL, 'Active');
SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
ELSE
pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
p_message := 'Rejected: ' || v_result;
END IF;
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params : p_enrollment_id IN enrollments.enrollment_id%TYPE
--          p_score         IN enrollments.score%TYPE
--          p_message       OUT VARCHAR2
-- Rules : R5, R6, R8, R9
-- Author : Rwigamba Irakoze Corban | ID: 20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  enrollments.score%TYPE,
    p_message       OUT VARCHAR2
)
IS
    v_score   NUMBER;
    v_old     enrollments.score%TYPE;
    v_student enrollments.student_id%TYPE;
    v_course  enrollments.course_id%TYPE;
    v_grade   enrollments.grade%TYPE;
BEGIN
    -- read old values (stay NULL if the enrollment does not exist)
BEGIN
SELECT student_id, course_id, score
INTO   v_student, v_course, v_old
FROM   enrollments
WHERE  enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
NULL;
END;

-- R5: range check
IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
pr_log_action('SCORE_REJECTED', v_student, v_course,
'Invalid score ' || NVL(TO_CHAR(p_score), 'NULL')
|| ' for enrollment ' || p_enrollment_id);
p_message := 'Rejected: score must be between 0 and 100';
RETURN;
END IF;

v_score := p_score;
pr_round_score(v_score);
v_grade := fn_letter_grade(v_score);
UPDATE enrollments
SET    score = v_score,
grade = v_grade
WHERE  enrollment_id = p_enrollment_id;
IF SQL%ROWCOUNT = 0 THEN
pr_log_action('SCORE_REJECTED', NULL, NULL,
'Enrollment ' || p_enrollment_id || ' not found');
p_message := 'Rejected: enrollment not found';
ELSE
pr_log_action('SCORE', v_student, v_course,
'Old score: ' || NVL(TO_CHAR(v_old), 'none') || ' -> new score: ' || v_score);
p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
END IF;
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA from graded scores
-- Params : p_student_id IN students.student_id%TYPE
--p_old_gpa    OUT students.gpa%TYPE
--p_new_gpa    OUT students.gpa%TYPE
-- Rules : R7, R8, R9
-- Author : Rwigamba Irakoze Corban | ID: 20251SEN254
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
v_old  students.gpa%TYPE;
v_new  students.gpa%TYPE;
v_avg  NUMBER;
BEGIN
SELECT gpa INTO v_old FROM students WHERE student_id = p_student_id;
v_avg := fn_student_average(p_student_id);
IF v_avg IS NULL THEN
v_new := v_old;                      
ELSE
v_new := LEAST(ROUND(v_avg / 25, 2), 4);
IF v_new <> NVL(v_old, -1) THEN
UPDATE students SET gpa = v_new WHERE student_id = p_student_id;
pr_log_action('GPA_UPDATE', p_student_id, NULL,
'GPA ' || v_old || ' -> ' || v_new);
END IF;
END IF;
p_old_gpa := v_old;
p_new_gpa := v_new;
EXCEPTION
WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/