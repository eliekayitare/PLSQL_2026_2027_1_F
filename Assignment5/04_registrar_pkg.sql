-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
-- recalculate_gpa, print_session_summary,
-- reset_session
-- Author  : Nsabimana Gervais | ID: 29193
-- ===========================================
SET SERVEROUTPUT ON
CREATE OR REPLACE PACKAGE registrar_pkg AS PROCEDURE enroll_student (
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    );
PROCEDURE enroll_student (
    p_student_id IN NUMBER,
    p_course_code IN VARCHAR2,
    p_message OUT VARCHAR2
);
PROCEDURE record_score (
    p_enrollment_id IN NUMBER,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
);
PROCEDURE recalculate_gpa (
    p_student_id IN NUMBER,
    p_old_gpa OUT NUMBER,
    p_new_gpa OUT NUMBER
);
PROCEDURE print_session_summary;
PROCEDURE reset_session;
END registrar_pkg;
/ SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY registrar_pkg AS g_enrolled NUMBER := 0;
g_rejected NUMBER := 0;
g_scores_saved NUMBER := 0;
g_scores_rejected NUMBER := 0;
g_gpa_updates NUMBER := 0;
g_start_time TIMESTAMP;
g_semester courses.semester %TYPE;
c_ok CONSTANT VARCHAR2(2) := 'OK';
-- ---------------------------------------------------------------
-- FUNCTION fmt_num (private)
-- Purpose : shows a number without a useless decimal part ('91', '87.5')
-- Params : p_value IN NUMBER
-- Rules : none
-- ---------------------------------------------------------------
FUNCTION fmt_num (p_value IN NUMBER) RETURN VARCHAR2 IS BEGIN RETURN RTRIM(TO_CHAR(p_value, 'FM990.9'), '.');
END fmt_num;
-- ---------------------------------------------------------------
-- PROCEDURE log_action (private)
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action IN VARCHAR2, p_student_id IN NUMBER,
--  p_course_id IN NUMBER DEFAULT NULL,
--  p_details IN VARCHAR2 DEFAULT NULL
-- Rules   : R8, R9
-- ---------------------------------------------------------------
PROCEDURE log_action (
    p_action IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id IN NUMBER DEFAULT NULL,
    p_details IN VARCHAR2 DEFAULT NULL
) IS BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        SUBSTR(p_details, 1, 400)
    );
END log_action;
-- ---------------------------------------------------------------
-- FUNCTION can_enroll (private)
-- Purpose : returns 'OK' or the first failing rule, in the required order
-- Params : p_student_id IN NUMBER, p_course_id IN NUMBER
-- Rules : R1, R2, R3, R4
-- ---------------------------------------------------------------
FUNCTION can_enroll (
    p_student_id IN NUMBER,
    p_course_id IN NUMBER
) RETURN VARCHAR2 IS v_status students.status %TYPE;
v_gpa students.gpa %TYPE;
v_code courses.course_code %TYPE;
v_existing NUMBER;
BEGIN BEGIN
SELECT status,
    gpa INTO v_status,
    v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
END;
IF v_status IS NULL
OR v_status <> reg_constants_pkg.c_student_active THEN RETURN 'STUDENT NOT ACTIVE';
END IF;
BEGIN
SELECT course_code INTO v_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
END;
SELECT COUNT(*) INTO v_existing
FROM enrollments
WHERE student_id = p_student_id
    AND course_id = p_course_id;
IF v_existing > 0 THEN RETURN 'ALREADY ENROLLED';
END IF;
IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL';
END IF;
IF REGEXP_SUBSTR(v_code, '[0-9]') = reg_constants_pkg.c_advanced_level
AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN RETURN 'GPA TOO LOW';
END IF;
RETURN c_ok;
END can_enroll;
-- ---------------------------------------------------------------
-- PROCEDURE enroll_student (by course ID)
-- Purpose : enrolls the student if every rule passes, otherwise
--           rejects the request; the result is logged and counted
-- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER,
--           p_message OUT VARCHAR2
-- Rules   : R1, R2, R3, R4, R8, R9
-- ---------------------------------------------------------------
PROCEDURE enroll_student (
    p_student_id IN NUMBER,
    p_course_id IN NUMBER,
    p_message OUT VARCHAR2
) IS v_result VARCHAR2(30);
v_code courses.course_code %TYPE;
BEGIN v_result := can_enroll(p_student_id, p_course_id);
IF v_result = c_ok THEN
INSERT INTO enrollments (
        enrollment_id,
        student_id,
        course_id,
        enrollment_date,
        status
    )
VALUES (
        enrollment_seq.NEXTVAL,
        p_student_id,
        p_course_id,
        TRUNC(SYSDATE),
        reg_constants_pkg.c_enrollment_active
    );
SELECT course_code INTO v_code
FROM courses
WHERE course_id = p_course_id;
log_action(
    reg_constants_pkg.c_act_enroll,
    p_student_id,
    p_course_id,
    'Enrolled in ' || v_code || ' (' || g_semester || ')'
);
p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) || ' in ' || v_code || ' (' || g_semester || ')';
g_enrolled := g_enrolled + 1;
ELSE log_action(
    reg_constants_pkg.c_act_enroll_rejected,
    p_student_id,
    p_course_id,
    v_result
);
p_message := 'Rejected: ' || v_result;
g_rejected := g_rejected + 1;
END IF;
END enroll_student;
-- ---------------------------------------------------------------
-- PROCEDURE enroll_student (by course code)
-- Purpose : finds the course ID for the code and calls the ID version
-- Params : p_student_id IN NUMBER, p_course_code IN VARCHAR2,
-- p_message OUT VARCHAR2
-- Rules : same as the ID version
-- ---------------------------------------------------------------
PROCEDURE enroll_student (
    p_student_id IN NUMBER,
    p_course_code IN VARCHAR2,
    p_message OUT VARCHAR2
) IS v_course_id courses.course_id %TYPE;
BEGIN BEGIN
SELECT course_id INTO v_course_id
FROM courses
WHERE UPPER(course_code) = UPPER(p_course_code);
EXCEPTION
WHEN NO_DATA_FOUND THEN v_course_id := NULL;
END;
enroll_student(p_student_id, v_course_id, p_message);
END enroll_student;
-- ---------------------------------------------------------------
-- PROCEDURE record_score
-- Purpose : validates, rounds and stores a score and its letter grade
-- Params : p_enrollment_id IN NUMBER, p_score IN NUMBER,
--  p_message OUT VARCHAR2
-- Rules : R5, R6, R8, R9
-- ---------------------------------------------------------------
PROCEDURE record_score (
    p_enrollment_id IN NUMBER,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
) IS v_student_id enrollments.student_id %TYPE;
v_course_id enrollments.course_id %TYPE;
v_old_score enrollments.score %TYPE;
v_new_score NUMBER;
v_grade VARCHAR2(2);
BEGIN BEGIN
SELECT student_id,
    course_id,
    score INTO v_student_id,
    v_course_id,
    v_old_score
FROM enrollments
WHERE enrollment_id = p_enrollment_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN NULL;
END;
IF p_score IS NULL
OR p_score < reg_constants_pkg.c_min_score
OR p_score > reg_constants_pkg.c_max_score THEN log_action(
    reg_constants_pkg.c_act_score_rejected,
    v_student_id,
    v_course_id,
    'Enrollment ' || p_enrollment_id || ': score ' || NVL(fmt_num(p_score), 'NULL') || ' is outside the allowed range'
);
p_message := 'Rejected: SCORE MUST BE BETWEEN ' || reg_constants_pkg.c_min_score || ' AND ' || reg_constants_pkg.c_max_score;
g_scores_rejected := g_scores_rejected + 1;
ELSE v_new_score := reg_util_pkg.round_score(p_score);
v_grade := reg_util_pkg.letter_grade(v_new_score);
UPDATE enrollments
SET score = v_new_score,
    grade = v_grade
WHERE enrollment_id = p_enrollment_id;
IF SQL %ROWCOUNT = 0 THEN log_action(
    reg_constants_pkg.c_act_score_rejected,
    NULL,
    NULL,
    'Enrollment ' || p_enrollment_id || ' does not exist'
);
p_message := 'Rejected: ENROLLMENT NOT FOUND';
g_scores_rejected := g_scores_rejected + 1;
ELSE log_action(
    reg_constants_pkg.c_act_score,
    v_student_id,
    v_course_id,
    'Enrollment ' || p_enrollment_id || ': score ' || NVL(fmt_num(v_old_score), 'not graded') || ' -> ' || fmt_num(v_new_score) || ' (' || v_grade || ')'
);
p_message := 'Score saved: ' || fmt_num(v_new_score) || ' (' || v_grade || ')';
g_scores_saved := g_scores_saved + 1;
END IF;
END IF;
END record_score;
-- ---------------------------------------------------------------
-- PROCEDURE recalculate_gpa
-- Purpose : recomputes a student's GPA from the graded scores
-- Params  : p_student_id IN NUMBER, p_old_gpa OUT NUMBER,
-- p_new_gpa OUT NUMBER
-- Rules   : R7, R8, R9
-- ---------------------------------------------------------------
PROCEDURE recalculate_gpa (
    p_student_id IN NUMBER,
    p_old_gpa OUT NUMBER,
    p_new_gpa OUT NUMBER
) IS v_current students.gpa %TYPE;
v_avg NUMBER;
v_graded NUMBER;
v_calc NUMBER;
BEGIN
SELECT gpa INTO v_current
FROM students
WHERE student_id = p_student_id;
SELECT AVG(score),
    COUNT(score) INTO v_avg,
    v_graded
FROM enrollments
WHERE student_id = p_student_id;
p_old_gpa := v_current;
IF v_graded = 0 THEN p_new_gpa := v_current;
ELSE v_calc := LEAST(
    ROUND(
        v_avg / reg_constants_pkg.c_gpa_divisor,
        reg_constants_pkg.c_gpa_decimals
    ),
    reg_constants_pkg.c_gpa_max
);
IF v_current IS NULL
OR v_calc <> v_current THEN
UPDATE students
SET gpa = v_calc
WHERE student_id = p_student_id;
log_action(
    reg_constants_pkg.c_act_gpa_update,
    p_student_id,
    NULL,
    'GPA ' || NVL(TO_CHAR(v_current, 'FM0.00'), 'none') || ' -> ' || TO_CHAR(v_calc, 'FM0.00')
);
p_new_gpa := v_calc;
g_gpa_updates := g_gpa_updates + 1;
ELSE p_new_gpa := v_current;
END IF;
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN p_old_gpa := NULL;
p_new_gpa := NULL;
END recalculate_gpa;
-- ---------------------------------------------------------------
-- PROCEDURE print_session_summary
-- Purpose : prints the five counters and the session start time
-- Params : none
-- Rules : none
-- ---------------------------------------------------------------
PROCEDURE print_session_summary IS BEGIN DBMS_OUTPUT.PUT_LINE('---- Registrar session summary ----');
DBMS_OUTPUT.PUT_LINE(
    'Session started  : ' || TO_CHAR(g_start_time, 'DD-MON-YYYY HH24:MI:SS')
);
DBMS_OUTPUT.PUT_LINE('Enrolled         : ' || g_enrolled);
DBMS_OUTPUT.PUT_LINE('Rejected         : ' || g_rejected);
DBMS_OUTPUT.PUT_LINE('Scores saved     : ' || g_scores_saved);
DBMS_OUTPUT.PUT_LINE('Scores rejected  : ' || g_scores_rejected);
DBMS_OUTPUT.PUT_LINE('GPA updates      : ' || g_gpa_updates);
END print_session_summary;
-- ---------------------------------------------------------------
-- PROCEDURE reset_session
-- Purpose : sets the five counters back to zero
-- Params : none
-- Rules : none
-- ---------------------------------------------------------------
PROCEDURE reset_session IS BEGIN g_enrolled := 0;
g_rejected := 0;
g_scores_saved := 0;
g_scores_rejected := 0;
g_gpa_updates := 0;
END reset_session;
BEGIN g_start_time := SYSTIMESTAMP;
SELECT MAX(semester) INTO g_semester
FROM courses;
DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/ SHOW ERRORS
SELECT object_name,
    object_type,
    status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;