SET SERVEROUTPUT ON

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

PROCEDURE enroll_student (p_student_id IN  NUMBER,
p_course_id  IN  NUMBER,
p_message    OUT VARCHAR2);

PROCEDURE enroll_student (p_student_id  IN  NUMBER,
p_course_code IN  VARCHAR2,
p_message     OUT VARCHAR2);

PROCEDURE record_score (p_enrollment_id IN  NUMBER,
p_score         IN  NUMBER,
p_message       OUT VARCHAR2);

PROCEDURE recalculate_gpa (p_student_id IN  NUMBER,
p_old_gpa    OUT NUMBER,
p_new_gpa    OUT NUMBER);

PROCEDURE print_session_summary;

PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

-- -------------------------------------------
-- Private session state (lives as long as the database session)
-- -------------------------------------------
v_enrolled        NUMBER := 0;
v_rejected        NUMBER := 0;
v_scores_saved    NUMBER := 0;
v_scores_rejected NUMBER := 0;
v_gpa_updates     NUMBER := 0;
v_session_start   TIMESTAMP;
v_semester        courses.semester%TYPE;

-- -------------------------------------------
-- PROCEDURE: log_action (private)
-- Purpose : writes one row into REGISTRAR_LOG (no COMMIT)
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules   : R8, R9
-- -------------------------------------------
PROCEDURE log_action (
p_action     IN registrar_log.action%TYPE,
p_student_id IN registrar_log.student_id%TYPE,
p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL,
p_details    IN registrar_log.details%TYPE    DEFAULT NULL
)
IS
BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END log_action;

-- -------------------------------------------
-- FUNCTION: can_enroll (private)
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN NUMBER
--           p_course_id  IN NUMBER
-- Returns : VARCHAR2: 'OK' or the first failing rule, in order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED',
--           'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- -------------------------------------------
FUNCTION can_enroll (
p_student_id IN NUMBER,
p_course_id  IN NUMBER
) RETURN VARCHAR2
IS
v_status students.status%TYPE;
v_gpa    students.gpa%TYPE;
v_code   courses.course_code%TYPE;
v_exists NUMBER;
BEGIN
-- the student must exist
BEGIN
SELECT status, gpa
INTO v_status, v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'STUDENT NOT FOUND';
END;

-- R1: the student must be Active
IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;

-- the course must exist
BEGIN
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'COURSE NOT FOUND';
END;

-- R2: not already enrolled
SELECT COUNT(*)
INTO v_exists
FROM enrollments
WHERE student_id = p_student_id
AND course_id  = p_course_id;
IF v_exists > 0 THEN
RETURN 'ALREADY ENROLLED';
END IF;

-- R3: seats must be left (reuse reg_util_pkg.seats_left)
IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
RETURN 'COURSE FULL';
END IF;

-- R4: 500-level courses need a minimum GPA
IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]')) = reg_constants_pkg.c_advanced_level
AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
RETURN 'GPA TOO LOW';
END IF;

RETURN 'OK';
END can_enroll;

-- -------------------------------------------
-- PROCEDURE: enroll_student (version 1, by course ID)
-- Purpose : enrolls a student in a course when can_enroll says OK;
--           logs the result either way and updates the counters
-- Params  : p_student_id IN  NUMBER
--           p_course_id  IN  NUMBER
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4, R8, R9
-- -------------------------------------------
PROCEDURE enroll_student (
p_student_id IN  NUMBER,
p_course_id  IN  NUMBER,
p_message    OUT VARCHAR2
)
IS
v_result VARCHAR2(30);
v_code   courses.course_code%TYPE;
BEGIN
v_result := can_enroll(p_student_id, p_course_id);

IF v_result = 'OK' THEN
INSERT INTO enrollments (enrollment_id, student_id, course_id,
enrollment_date, status)
VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
SYSDATE, reg_constants_pkg.c_enrollment_active);

SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;

log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
'Enrollment created');
v_enrolled := v_enrolled + 1;
p_message  := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
|| ' in ' || v_code || ' (' || v_semester || ')';
ELSE
log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
p_course_id, v_result);
v_rejected := v_rejected + 1;
p_message  := 'Rejected: ' || v_result;
END IF;
END enroll_student;

-- -------------------------------------------
-- PROCEDURE: enroll_student (version 2, by course code)
-- Purpose : finds the course ID from the code and calls version 1.
--           If the code does not exist the ID stays NULL, and version 1
--           answers 'COURSE NOT FOUND' (after checking the student first),
--           so the enrollment logic exists only once
-- Params  : p_student_id  IN  NUMBER
--           p_course_code IN  VARCHAR2
--           p_message     OUT VARCHAR2
-- Rules   : R1, R2, R3, R4, R8, R9 (through version 1)
-- -------------------------------------------
PROCEDURE enroll_student (
p_student_id  IN  NUMBER,
p_course_code IN  VARCHAR2,
p_message     OUT VARCHAR2
)
IS
v_course_id courses.course_id%TYPE;
BEGIN
BEGIN
SELECT course_id
INTO v_course_id
FROM courses
WHERE course_code = UPPER(TRIM(p_course_code));
EXCEPTION
WHEN NO_DATA_FOUND THEN
v_course_id := NULL;
END;

enroll_student(p_student_id, v_course_id, p_message);
END enroll_student;

-- -------------------------------------------
-- PROCEDURE: record_score
-- Purpose : checks, rounds and saves a score and its letter grade
--           for one enrollment; logs the result and updates the counters
-- Params  : p_enrollment_id IN  NUMBER
--           p_score         IN  NUMBER
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- -------------------------------------------
PROCEDURE record_score (
p_enrollment_id IN  NUMBER,
p_score         IN  NUMBER,
p_message       OUT VARCHAR2
)
IS
v_score      NUMBER;
v_old_score  enrollments.score%TYPE;
v_student_id enrollments.student_id%TYPE;
v_course_id  enrollments.course_id%TYPE;
v_grade      VARCHAR2(1);
BEGIN
-- old values first (aggregates return NULL, not an error, when the
-- enrollment does not exist)
SELECT MAX(score), MAX(student_id), MAX(course_id)
INTO v_old_score, v_student_id, v_course_id
FROM enrollments
WHERE enrollment_id = p_enrollment_id;

-- R5: the score must be inside the allowed range
IF p_score IS NULL
OR p_score < reg_constants_pkg.c_min_score
OR p_score > reg_constants_pkg.c_max_score THEN
log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
'Enrollment ' || p_enrollment_id || ': invalid score '
|| NVL(TO_CHAR(p_score), 'NULL'));
v_scores_rejected := v_scores_rejected + 1;
p_message := 'Rejected: score must be between '
|| reg_constants_pkg.c_min_score || ' and '
|| reg_constants_pkg.c_max_score;
RETURN;
END IF;

v_score := reg_util_pkg.round_score(p_score);
v_grade := reg_util_pkg.letter_grade(v_score);

UPDATE enrollments
SET score = v_score,
grade = v_grade
WHERE enrollment_id = p_enrollment_id;

IF SQL%ROWCOUNT = 0 THEN
log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
'Enrollment ' || p_enrollment_id || ' not found');
v_scores_rejected := v_scores_rejected + 1;
p_message := 'Rejected: enrollment not found';
ELSE
log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
'Enrollment ' || p_enrollment_id || ': old score '
|| NVL(TO_CHAR(v_old_score), 'none')
|| ', new score ' || v_score);
v_scores_saved := v_scores_saved + 1;
p_message := 'Score saved: '
|| RTRIM(TO_CHAR(v_score, 'FM990.9'), '.')
|| ' (' || v_grade || ')';
END IF;
END record_score;

-- -------------------------------------------
-- PROCEDURE: recalculate_gpa
-- Purpose : recalculates a student's GPA from the graded scores,
--           updates STUDENTS and logs the change
-- Params  : p_student_id IN  NUMBER
--           p_old_gpa    OUT NUMBER
--           p_new_gpa    OUT NUMBER
-- Rules   : R7, R8, R9
-- -------------------------------------------
PROCEDURE recalculate_gpa (
p_student_id IN  NUMBER,
p_old_gpa    OUT NUMBER,
p_new_gpa    OUT NUMBER
)
IS
v_avg  NUMBER;
v_calc NUMBER;
BEGIN
BEGIN
SELECT gpa
INTO p_old_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
p_old_gpa := NULL;
p_new_gpa := NULL;
RETURN;
END;

SELECT ROUND(AVG(score), 2)
INTO v_avg
FROM enrollments
WHERE student_id = p_student_id
AND score IS NOT NULL;

-- R7: nothing graded, nothing changes
IF v_avg IS NULL THEN
p_new_gpa := p_old_gpa;
RETURN;
END IF;

v_calc := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
reg_constants_pkg.c_gpa_decimals),
reg_constants_pkg.c_gpa_max);

IF p_old_gpa IS NULL OR v_calc <> p_old_gpa THEN
UPDATE students
SET gpa = v_calc
WHERE student_id = p_student_id;

log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
'GPA changed from ' || NVL(TO_CHAR(p_old_gpa), 'none')
|| ' to ' || v_calc);
v_gpa_updates := v_gpa_updates + 1;
p_new_gpa := v_calc;
ELSE
p_new_gpa := p_old_gpa;
END IF;
END recalculate_gpa;

-- -------------------------------------------
-- PROCEDURE: print_session_summary
-- Purpose : prints the session counters and the start time
--           (reads the package variables only, writes nothing)
-- Params  : none
-- Rules   : none
-- -------------------------------------------
PROCEDURE print_session_summary
IS
BEGIN
DBMS_OUTPUT.PUT_LINE('===== Registrar session summary =====');
DBMS_OUTPUT.PUT_LINE('Session started : '
|| TO_CHAR(v_session_start, 'YYYY-MM-DD HH24:MI:SS'));
DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || v_enrolled);
DBMS_OUTPUT.PUT_LINE('Rejected        : ' || v_rejected);
DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || v_scores_saved);
DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || v_scores_rejected);
DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || v_gpa_updates);
END print_session_summary;

-- -------------------------------------------
-- PROCEDURE: reset_session
-- Purpose : sets all the session counters back to zero
-- Params  : none
-- Rules   : none
-- -------------------------------------------
PROCEDURE reset_session
IS
BEGIN
v_enrolled        := 0;
v_rejected        := 0;
v_scores_saved    := 0;
v_scores_rejected := 0;
v_gpa_updates     := 0;
END reset_session;

-- -------------------------------------------
-- Initialization section: runs ONCE, the first time the package is used
-- in a session
-- -------------------------------------------
BEGIN
v_session_start := SYSTIMESTAMP;

SELECT MAX(semester)
INTO v_semester
FROM courses;
v_semester := NVL(v_semester, 'Unknown semester');

DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || v_semester);
END registrar_pkg;
/

-- -------------------------------------------
-- Test for README question 2 (run these blocks one after the other)
-- Block 1: the first call in the session runs the initialization section
-- Block 2: a second call in the same session does NOT run it again
-- Then open a NEW session (disconnect and connect again) and run block 1 again.
-- -------------------------------------------
BEGIN
DBMS_OUTPUT.PUT_LINE('--- first call ---');
registrar_pkg.print_session_summary;
END;
/

BEGIN
DBMS_OUTPUT.PUT_LINE('--- second call, same session ---');
registrar_pkg.print_session_summary;
END;
/

-- Check that the package compiled
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;