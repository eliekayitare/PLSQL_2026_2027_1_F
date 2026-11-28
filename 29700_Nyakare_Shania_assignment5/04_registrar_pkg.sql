-- ============================================================================
-- SCRIPT: 04_registrar_pkg.sql
-- PHASE : Phase 3 - registrar_pkg
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================

CREATE OR REPLACE PACKAGE registrar_pkg AS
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

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

-- ========================================================================
-- Private session state (3.4)
-- ========================================================================
    g_start             TIMESTAMP;
    g_semester          courses.semester%TYPE;
    g_enrolled          NUMBER := 0;
    g_rejected          NUMBER := 0;
    g_scores_saved      NUMBER := 0;
    g_scores_rejected   NUMBER := 0;
    g_gpa_updates       NUMBER := 0;

-- ========================================================================
-- 3.2 Private routines
-- ========================================================================

-- ------------------------------------------------------------------------
-- log_action (private)
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action, p_student_id, p_course_id, p_details
-- Rules   : R8; no COMMIT (R9)
-- ------------------------------------------------------------------------
PROCEDURE log_action (p_action     IN VARCHAR2,
                      p_student_id IN NUMBER,
                      p_course_id  IN NUMBER,
                      p_details    IN VARCHAR2) IS
BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, SUBSTR(p_details, 1, 400));
END log_action;

-- ------------------------------------------------------------------------
-- Purpose : returns 'OK' or the first failing rule
-- Params : p_student_id, p_course_id
-- Rules : R1, R2, R3, R4. Order of checks: student exists, student
--           active, course exists, already enrolled, course full, GPA
-- ------------------------------------------------------------------------

FUNCTION can_enroll (p_student_id IN NUMBER,
                     p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_status students.status%TYPE;
        v_gpa students.gpa%TYPE;
        v_code courses.course_code%TYPE;
        v_dup NUMBER;
BEGIN
BEGIN
SELECT status, gpa
INTO v_status, v_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
        WHEN NO_DATA_FOUND THEN
        RETURN 'STUDENT NOT FOUND';
END;

        IF v_status <> reg_constants_pkg.c_status_active THEN
        RETURN 'STUDENT NOT ACTIVE';
        END IF;

BEGIN
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;
EXCEPTION
        WHEN NO_DATA_FOUND THEN
        RETURN 'COURSE NOT FOUND';
END;

SELECT COUNT(*)
INTO v_dup
FROM enrollments
WHERE student_id = p_student_id
AND course_id  = p_course_id;

    IF v_dup > 0 THEN
    RETURN 'ALREADY ENROLLED';
    END IF;

    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
    RETURN 'COURSE FULL';
    END IF;

    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) >= reg_constants_pkg.c_level_advanced
AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
    RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END can_enroll;

-- ========================================================================
-- 3.3 Public procedures
-- ========================================================================

-- ------------------------------------------------------------------------
-- enroll_student (by course id)
-- Purpose : enrolls a student; the enrollment logic exists only here
-- Params  : p_student_id, p_course_id, p_message (OUT)
-- Rules   : R1-R4, R8
-- ------------------------------------------------------------------------
PROCEDURE enroll_student (p_student_id IN  NUMBER,
    p_course_id  IN  NUMBER,
    p_message    OUT VARCHAR2) IS
        v_reason VARCHAR2(30);
        v_code   courses.course_code%TYPE;
BEGIN
    v_reason := can_enroll(p_student_id, p_course_id);

    IF v_reason = 'OK' THEN
SELECT course_code
INTO v_code
FROM courses
WHERE course_id = p_course_id;

INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            p_student_id, p_course_id, reg_constants_pkg.c_status_active);
            g_enrolled := g_enrolled + 1;
            log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
            'Enrolled in ' || v_code);
            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) || ' in ' || v_code || ' (' || g_semester || ')';
    ELSE
        g_rejected := g_rejected + 1;
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
        p_course_id, v_reason);
        p_message := 'Rejected: ' || v_reason;
    END IF;
END enroll_student;

-- ------------------------------------------------------------------------
-- enroll_student (by course code)
-- Purpose : finds the course id from the code, then calls the id version
-- Params  : p_student_id, p_course_code, p_message (OUT)
-- Rules   : unknown code -> NULL id -> 'COURSE NOT FOUND' in the id version
-- ------------------------------------------------------------------------
    
PROCEDURE enroll_student (p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
BEGIN
BEGIN
SELECT course_id
INTO v_course_id
FROM courses
WHERE course_code = p_course_code;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        v_course_id := NULL;
END;

    enroll_student(p_student_id, v_course_id, p_message);
END enroll_student;

-- ------------------------------------------------------------------------
-- record_score
-- Purpose : validates, rounds and saves a score with its letter grade
-- Params  : p_enrollment_id, p_score, p_message (OUT)
-- Rules   : R5, R6, R8
-- ------------------------------------------------------------------------

PROCEDURE record_score (p_enrollment_id IN NUMBER,
    p_score IN NUMBER,
    p_message OUT VARCHAR2) IS
    v_sid enrollments.student_id%TYPE;
    v_cid enrollments.course_id%TYPE;
    v_score NUMBER;
    v_grade VARCHAR2(1);
    v_reason VARCHAR2(30);

BEGIN
BEGIN
SELECT student_id, course_id
INTO v_sid, v_cid
FROM enrollments
WHERE enrollment_id = p_enrollment_id;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
    v_sid := NULL;
    v_cid := NULL;
END;

    v_reason := 
    CASE
    WHEN v_sid IS NULL THEN 'ENROLLMENT NOT FOUND'
    WHEN p_score IS NULL
OR p_score < reg_constants_pkg.c_score_min
OR p_score > reg_constants_pkg.c_score_max
    THEN 'SCORE OUT OF RANGE'
END;

    IF v_reason IS NOT NULL THEN
        g_scores_rejected := g_scores_rejected + 1;
        log_action(reg_constants_pkg.c_act_score_rejected, v_sid, v_cid,
        v_reason || ' (enrollment ' || p_enrollment_id || ')');
        p_message := 'Rejected: ' || v_reason;
    ELSE
        v_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_score);

UPDATE enrollments
SET score = v_score, grade = v_grade
WHERE enrollment_id = p_enrollment_id;

        g_scores_saved := g_scores_saved + 1;
        log_action(reg_constants_pkg.c_act_score, v_sid, v_cid,
        'Score ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')');
        p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
    END IF;
END record_score;

-- ------------------------------------------------------------------------
-- recalculate_gpa
-- Purpose : GPA = average of graded scores / divisor, 2 decimals, capped
-- Params  : p_student_id, p_old_gpa (OUT), p_new_gpa (OUT)
-- Rules   : R7, R8; only when at least one course is graded
-- ------------------------------------------------------------------------

PROCEDURE recalculate_gpa (p_student_id IN  NUMBER, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER) IS
    v_graded NUMBER;
    v_avg    NUMBER;
BEGIN
    p_old_gpa := NULL;
    p_new_gpa := NULL;

BEGIN
SELECT gpa
INTO p_old_gpa
FROM students
WHERE student_id = p_student_id;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
    RETURN;
END;

SELECT COUNT(score), AVG(score)
INTO v_graded, v_avg
FROM enrollments
WHERE student_id = p_student_id;

    IF v_graded = 0 THEN
        p_new_gpa := p_old_gpa;
    RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
    reg_constants_pkg.c_gpa_max);

UPDATE students
SET gpa = p_new_gpa
WHERE student_id = p_student_id;
    g_gpa_updates := g_gpa_updates + 1;
    log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL, 'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
END recalculate_gpa;

-- ------------------------------------------------------------------------
-- print_session_summary
-- Purpose : prints the start time and the five counters
-- Rules   : writes nothing to the database
-- ------------------------------------------------------------------------

PROCEDURE print_session_summary IS
BEGIN
DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_start, 'YYYY-MM-DD HH24:MI:SS'));
DBMS_OUTPUT.PUT_LINE('Enrolled : ' || g_enrolled);
DBMS_OUTPUT.PUT_LINE('Rejected : ' || g_rejected);
DBMS_OUTPUT.PUT_LINE('Scores saved : ' || g_scores_saved);
DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
DBMS_OUTPUT.PUT_LINE('GPA updates : ' || g_gpa_updates);
END print_session_summary;

-- ------------------------------------------------------------------------
-- reset_session
-- Purpose : sets the five counters back to zero
-- ------------------------------------------------------------------------

PROCEDURE reset_session IS
BEGIN
    g_enrolled := 0;
    g_rejected := 0;
    g_scores_saved := 0;
    g_scores_rejected := 0;
    g_gpa_updates := 0;
    END reset_session;

-- ============================================================================
-- Initialization section: runs once per session, at the first call to the
-- package. It records the start time and reads the current semester.
-- ============================================================================

BEGIN
    g_start := SYSTIMESTAMP;
    
SELECT MAX(semester)
INTO g_semester
FROM courses;

DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/