-- ============================================================
-- 03_procedures.sql   (Phase 2: Core procedures)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- Rule R9 : NO COMMIT / ROLLBACK anywhere in this file's procedures.
--           The calling program decides whether to save or undo.
-- ============================================================
SET SERVEROUTPUT ON;
--==============================================================
--Phase 2: Core Procedures
--PROCEDURE: pr_log_action
--Purpose : writes one row to REGISTRAR_LOG
--Params : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL,p_details IN DEFAULT NULL
--Rules : R8, R9 (no COMMIT)
--Author :Nadia Niyompano | ID:29124
--2.1: pr_log_action
--==============================================================
CREATE OR REPLACE PROCEDURE pr_log_action(
 p_action IN registrar_log.action%TYPE,
p_student_id IN registrar_log.student_id%TYPE,
p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL,
p_details IN registrar_log.details%TYPE    DEFAULT NULL) IS
BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
 VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/
--================================================================
--PROCEDURE: pr_round_score
--Purpose : rounds a score to the nearest 0.5
--Params : p_score IN OUT NUMBER
--Rules : R5
--Author :Nadia Niyompano | ID:29124
--2.2:pr_round_score
--==================================================================
CREATE OR REPLACE PROCEDURE pr_round_score(p_score IN OUT NUMBER) IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/
SET SERVEROUTPUT ON
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('After call: ' || v_score);   -- 87.5
END;
/
--===================================================================
--PROCEDURE: pr_enroll_student
--Purpose : enrolls a student if fn_can_enroll says OK, logs result
--Params  : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
--Rules   : R1-R4, R8, R9
--Author :Nadia Niyompano | ID:29124
--2.3:pr_enroll_student
--===============================================================
CREATE OR REPLACE PROCEDURE pr_enroll_student(
p_student_id IN students.student_id%TYPE,
p_course_id IN courses.course_id%TYPE,
p_message OUT VARCHAR2)IS
v_result VARCHAR2(50);
v_code   courses.course_code%TYPE;
BEGIN
 v_result := fn_can_enroll(p_student_id, p_course_id);
IF v_result = 'OK' THEN
INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status, grade, score) VALUES
(enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active', NULL, NULL);

SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;

pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
ELSE
 pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result); 
p_message := 'Rejected: ' || v_result;
END IF;
END pr_enroll_student;
/
--================================================================
--PROCEDURE: pr_record_score
--Purpose : validates, rounds and stores a score and its letter grade
--Params  : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
--Rules   : R5, R6, R8, R9
--Author :Nadia Niyompano | ID:29124
--2.4:pr_record_score
--===============================================================
CREATE OR REPLACE PROCEDURE pr_record_score(
p_enrollment_id IN  enrollments.enrollment_id%TYPE,
p_score IN  enrollments.score%TYPE,
p_message OUT VARCHAR2) IS
    
v_score  enrollments.score%TYPE := p_score;
v_old_score enrollments.score%TYPE;
v_student enrollments.student_id%TYPE;
v_course enrollments.course_id%TYPE;
v_grade  enrollments.grade%TYPE;
BEGIN
 
  BEGIN
 SELECT student_id, course_id, score INTO v_student, v_course, v_old_score
FROM  enrollments WHERE enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN NULL;
 END;

IF v_score IS NULL OR v_score < 0 OR v_score > 100 THEN
pr_log_action('SCORE_REJECTED', v_student, v_course,
'Enrollment ' || p_enrollment_id || ': score ' || p_score || ' out of range');
p_message := 'Rejected: score must be between 0 and 100';
 RETURN;
 END IF;

pr_round_score(v_score);
v_grade := fn_letter_grade(v_score);

UPDATE enrollments SET score = v_score, grade = v_grade
WHERE  enrollment_id = p_enrollment_id;

IF SQL%ROWCOUNT = 0 THEN
pr_log_action('SCORE_REJECTED', NULL, NULL,'Enrollment ' || p_enrollment_id || ' not found');
p_message := 'Rejected: enrollment not found';
ELSE
pr_log_action('SCORE', v_student, v_course, 'Old: ' || NVL(TO_CHAR(v_old_score), 'none') || ' New: ' || v_score);
p_message := 'Score saved: ' || RTRIM(TO_CHAR(v_score, 'FM990.9'), '.') || ' (' || v_grade || ')';
END IF;
END pr_record_score;
/
--==================================================================
--PROCEDURE: pr_recalculate_gpa
--Purpose : recalculates a student's GPA from graded scores
--Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
--Rules   : R7, R8, R9
--Author :Nadia Niyompano | ID:29124
--2.5: pr_recalculate_gpa
--==================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
p_student_id IN  students.student_id%TYPE,
p_old_gpa  OUT students.gpa%TYPE,
p_new_gpa OUT students.gpa%TYPE)IS

v_avg students.gpa%TYPE;
v_new students.gpa%TYPE;
BEGIN

BEGIN
SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
EXCEPTION
 WHEN NO_DATA_FOUND THEN
p_old_gpa := NULL;
p_new_gpa := NULL;
RETURN;
END;

v_avg := fn_student_average(p_student_id);
IF v_avg IS NULL THEN
 p_new_gpa := p_old_gpa;
RETURN;
END IF;

v_new := LEAST(ROUND(v_avg / 25, 2), 4.00);

IF p_old_gpa IS NULL OR v_new <> p_old_gpa THEN
UPDATE students SET gpa = v_new WHERE student_id = p_student_id;
pr_log_action('GPA_UPDATE', p_student_id, NULL, 'Old GPA: ' || p_old_gpa || ' New GPA: ' || v_new);
END IF;
p_new_gpa := v_new;
END pr_recalculate_gpa;
/