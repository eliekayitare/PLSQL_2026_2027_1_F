SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 200

--Phase 2
---- ===========================================
---- PROCEDURE: pr_log_action
---- Purpose : writes one row into REGISTRAR_LOG (log_id from REGISTRAR_LOG_SEQ)
---- Params  : p_action     IN registrar_log.action%TYPE
----           p_student_id IN registrar_log.student_id%TYPE
----           p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
----           p_details    IN registrar_log.details%TYPE    DEFAULT NULL
---- Rules : R8, R9 (no COMMIT / ROLLBACK)
---- Author : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
p_action IN registrar_log.action%TYPE,
p_student_id IN registrar_log.student_id%TYPE,
p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
p_details IN registrar_log.details%TYPE   DEFAULT NULL) IS
BEGIN

INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
SUBSTR(p_details, 1, 400));
END pr_log_action;
/
---- ===========================================
---- PROCEDURE: pr_round_score
---- Purpose : rounds a score to the nearest 0.5
---- Params  : p_score IN OUT NUMBER  (rounded value is handed back)
---- Rules   : R5, R9
---- Author  :[Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
p_score IN OUT NUMBER) IS
BEGIN
IF p_score IS NOT NULL THEN
p_score := ROUND(p_score * 2) / 2;
END IF;
END pr_round_score;
/
---- Short test: 87.3 must become 87.5

DECLARE
v_score NUMBER := 87.3;
BEGIN
DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
pr_round_score(v_score);
DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/
---- ===========================================
---- PROCEDURE: pr_enroll_student
---- Purpose : enrolls a student if fn_can_enroll says 'OK'; otherwise logs the rejection
---- Params  : p_student_id IN  students.student_id%TYPE
----           p_course_id  IN  courses.course_id%TYPE
----           p_message    OUT VARCHAR2
---- Rules   : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
p_student_id IN students.student_id%TYPE,
p_course_id IN courses.course_id%TYPE,
p_message OUT VARCHAR2) IS
v_check VARCHAR2(50);
v_code courses.course_code%TYPE;
BEGIN
v_check := fn_can_enroll(p_student_id, p_course_id);
IF v_check = 'OK' THEN
SELECT course_code INTO v_code
FROM courses
WHERE course_id = p_course_id;
INSERT INTO enrollments
(enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, NULL, NULL, 'Active');
p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
ELSE
p_message := 'Rejected: ' || v_check;
pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_check);
END IF;
EXCEPTION
WHEN DUP_VAL_ON_INDEX THEN
p_message := 'Rejected: ALREADY ENROLLED';
pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
WHEN OTHERS THEN
p_message := 'Rejected: ' || SUBSTR(SQLERRM, 1, 200);
pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, SUBSTR(SQLERRM, 1, 200));
END pr_enroll_student;
/
---- ===========================================
---- PROCEDURE: pr_record_score
---- Purpose : validates, rounds and stores a score and its letter grade
---- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
----           p_score         IN  NUMBER
----           p_message       OUT VARCHAR2
---- Rules   : R5, R6, R8, R9
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
p_enrollment_id IN  enrollments.enrollment_id%TYPE,
p_score IN  NUMBER,p_message OUT VARCHAR2) IS
v_student enrollments.student_id%TYPE;
v_course enrollments.course_id%TYPE;
v_old enrollments.score%TYPE;
v_score NUMBER;
v_letter  enrollments.grade%TYPE;
BEGIN
  -- details for the log (student, course, old score); may not exist
BEGIN
SELECT student_id, course_id, score
INTO v_student, v_course, v_old
FROM enrollments
WHERE enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
NULL;  -- handled below through SQL%ROWCOUNT
END;
IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
p_message := 'Rejected: SCORE MUST BE BETWEEN 0 AND 100';
pr_log_action('SCORE_REJECTED', v_student, v_course,'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
RETURN;
END IF;
v_score := p_score;
pr_round_score(v_score);
v_letter := fn_letter_grade(v_score);
UPDATE enrollments
SET score = v_score,
grade = v_letter
WHERE enrollment_id = p_enrollment_id;
IF SQL%ROWCOUNT = 0 THEN
p_message := 'Rejected: ENROLLMENT NOT FOUND';
pr_log_action('SCORE_REJECTED', NULL, NULL,'Enrollment ' || p_enrollment_id || ' not found');
ELSE
p_message := 'Score saved: ' || v_score || ' (' || v_letter || ')';
pr_log_action('SCORE', v_student, v_course,
'Enrollment ' || p_enrollment_id || ': old score '|| NVL(TO_CHAR(v_old), 'none') || ', new score ' || v_score);
END IF;
END pr_record_score;
/
---- ===========================================
---- PROCEDURE: pr_recalculate_gpa
---- Purpose : recalculates a student's GPA from the average score
---- Params  : p_student_id IN  students.student_id%TYPE
----           p_old_gpa    OUT students.gpa%TYPE
----           p_new_gpa    OUT students.gpa%TYPE
---- Rules   : R7, R8, R9
---- Author  : [Umuhire Kevine] | ID: [28877]
---- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
p_student_id IN students.student_id%TYPE,
p_old_gpa OUT students.gpa%TYPE,
p_new_gpa OUT students.gpa%TYPE) IS
v_current students.gpa%TYPE;
v_avg NUMBER;
v_new students.gpa%TYPE;
BEGIN
SELECT gpa INTO v_current
FROM students
WHERE student_id = p_student_id;
p_old_gpa := v_current;
v_avg := fn_student_average(p_student_id);
  -- R7: only recalculated when at least one graded course exists
IF v_avg IS NULL THEN
p_new_gpa := v_current;
RETURN;
END IF;
v_new := LEAST(ROUND(v_avg / 25, 2), 4);
IF v_current IS NULL OR v_new <> v_current THEN
UPDATE students
SET gpa = v_new
WHERE student_id = p_student_id;
pr_log_action('GPA_UPDATE', p_student_id, NULL,'GPA ' || NVL(TO_CHAR(v_current), 'none') || ' -> ' || v_new);
END IF;
p_new_gpa := v_new;
EXCEPTION
WHEN NO_DATA_FOUND THEN
p_old_gpa := NULL;
p_new_gpa := NULL;
END pr_recalculate_gpa;
/