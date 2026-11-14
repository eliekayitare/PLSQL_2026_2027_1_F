SET SERVEROUTPUT ON;
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes one row into REGISTRAR_LOG (no COMMIT)
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--            p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Returns  : nothing (procedure)
-- Rules    : R8, R9
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
p_action     IN registrar_log.action%TYPE,
p_student_id IN registrar_log.student_id%TYPE,
p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL,
p_details    IN registrar_log.details%TYPE    DEFAULT NULL)
IS
BEGIN
    -- logged_by (USER) and logged_at (SYSDATE) come from the column defaults
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5 and hands it back
--            in the same parameter
-- Params   : p_score IN OUT NUMBER
-- Returns  : nothing (the rounded value is returned in p_score)
-- Rules    : R5
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER)
IS
BEGIN
IF p_score IS NOT NULL THEN
p_score := ROUND(p_score * 2) / 2;
END IF;
END pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student in a course after fn_can_enroll
--            approves it; logs the result either way
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
-- Returns  : nothing (the outcome is returned in p_message:
--            'Enrolled: [name] in [code]' or 'Rejected: [reason]')
-- Rules    : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
p_student_id IN  students.student_id%TYPE,
p_course_id  IN  courses.course_id%TYPE,
p_message    OUT VARCHAR2)
IS
v_result VARCHAR2(30);
v_code   courses.course_code%TYPE;
BEGIN
v_result := fn_can_enroll(p_student_id, p_course_id); 
IF v_result = 'OK' THEN
INSERT INTO enrollments (enrollment_id, student_id, course_id,
enrollment_date, status)
VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,SYSDATE, 'Active');
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrollment created');
p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_code;
ELSE
pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
p_message := 'Rejected: ' || v_result;
END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and stores a score and its letter
--            grade for one enrollment; logs the result
-- Params   : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--            p_score         IN  enrollments.score%TYPE
--            p_message       OUT VARCHAR2
-- Returns  : nothing (the outcome is returned in p_message,
--            e.g. 'Score saved: 87.5 (B)')
-- Rules    : R5, R6, R8, R9
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
p_enrollment_id IN  enrollments.enrollment_id%TYPE,
p_score  IN  enrollments.score%TYPE,
p_message  OUT VARCHAR2)
IS
v_score      enrollments.score%TYPE;
v_old_score  enrollments.score%TYPE;
v_student_id enrollments.student_id%TYPE;
v_course_id  enrollments.course_id%TYPE;
v_grade  VARCHAR2(1);
BEGIN
SELECT MAX(score), MAX(student_id), MAX(course_id)
INTO v_old_score, v_student_id, v_course_id
FROM enrollments
WHERE enrollment_id = p_enrollment_id;
-- R5: the score must be between 0 and 100
IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
'Enrollment ' || p_enrollment_id || ': invalid score ' || NVL(TO_CHAR(p_score), 'NULL'));
p_message := 'Rejected: score must be between 0 and 100';
RETURN;
END IF; 
v_score := p_score;
pr_round_score(v_score);
v_grade := fn_letter_grade(v_score); 
UPDATE enrollments
SET score = v_score,
grade = v_grade
WHERE enrollment_id = p_enrollment_id; 
IF SQL%ROWCOUNT = 0 THEN
pr_log_action('SCORE_REJECTED', NULL, NULL,
'Enrollment ' || p_enrollment_id || ' not found');
p_message := 'Rejected: enrollment not found';
ELSE
pr_log_action('SCORE', v_student_id, v_course_id,
'Enrollment ' || p_enrollment_id || ': old score '
|| NVL(TO_CHAR(v_old_score), 'none')
|| ', new score ' || v_score);
p_message := 'Score saved: '
|| RTRIM(TO_CHAR(v_score, 'FM990.9'), '.')
|| ' (' || v_grade || ')';
END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates a student's GPA from the graded scores,
--            updates STUDENTS and logs the change
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE
--            p_new_gpa    OUT students.gpa%TYPE
-- Returns  : nothing (old and new GPA are returned in the OUT
--            parameters; both equal the current GPA when the
--            student has no graded course)
-- Rules    : R7, R8, R9
-- Author   : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
p_student_id IN  students.student_id%TYPE,
p_old_gpa    OUT students.gpa%TYPE,
p_new_gpa    OUT students.gpa%TYPE)
IS
v_avg  NUMBER;
v_calc students.gpa%TYPE;
BEGIN
BEGIN
SELECT gpa INTO p_old_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
p_old_gpa := NULL;
p_new_gpa := NULL;
RETURN;
END; 
v_avg := fn_student_average(p_student_id); 
-- R7: nothing graded, nothing changes
IF v_avg IS NULL THEN
p_new_gpa := p_old_gpa;
RETURN;
END IF; 
v_calc := LEAST(ROUND(v_avg / 25, 2), 4); 
IF p_old_gpa IS NULL OR v_calc <> p_old_gpa THEN
UPDATE students
SET gpa = v_calc
WHERE student_id = p_student_id; 
pr_log_action('GPA_UPDATE', p_student_id, NULL,
'GPA changed from ' || NVL(TO_CHAR(p_old_gpa), 'none')
|| ' to ' || v_calc);
p_new_gpa := v_calc;
ELSE
p_new_gpa := p_old_gpa;
END IF;
END;
/

-- ===========================================
-- TEST: pr_round_score (IN OUT parameter)
-- ===========================================
DECLARE
v_score NUMBER := 87.3;
BEGIN
DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
pr_round_score(v_score);
DBMS_OUTPUT.PUT_LINE('After : ' || v_score);   -- expected 87.5
END;
/