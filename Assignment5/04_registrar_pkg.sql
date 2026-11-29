-- ===========================================
-- SCRIPT  : 04_registrar_pkg.sql
-- Phase   : 3 - Core registrar package
-- Purpose : enrollment, scores, GPA and session reporting behind one
--           public interface; rules and logging are private
-- Objects : package REGISTRAR_PKG (specification and body)
-- Rules   : R1-R9
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Privacy decision: FN_CAN_ENROLL (the six eligibility checks) and
-- PR_LOG_ACTION (the only writer of REGISTRAR_LOG) are declared in
-- the body only. Their only caller is this package, and a private
-- routine of one package cannot be reached from another package or
-- from SQL, which is exactly what the review asked for.
-- Session counters are package variables: they live in memory, are
-- initialised once per session, and never touch a table.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON
SET VERIFY OFF


-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : fn_can_enroll, pr_log_action (body only)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

    -- Enroll by numeric course id (e.g. 103)
    PROCEDURE enroll_student (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE,
        p_message    OUT VARCHAR2);

    -- Enroll by course code typed on the paper form (e.g. 'CS202')
    PROCEDURE enroll_student (
        p_student_id  IN students.student_id%TYPE,
        p_course_code IN courses.course_code%TYPE,
        p_message     OUT VARCHAR2);

    -- Validate, round and store a score with its letter grade
    PROCEDURE record_score (
        p_enrollment_id IN enrollments.enrollment_id%TYPE,
        p_score         IN NUMBER,
        p_message       OUT VARCHAR2);

    -- Recalculate one student's GPA under R7
    PROCEDURE recalculate_gpa (
        p_student_id IN  students.student_id%TYPE,
        p_old_gpa    OUT students.gpa%TYPE,
        p_new_gpa    OUT students.gpa%TYPE);

    -- Print this session's activity from package variables only
    PROCEDURE print_session_summary;

    -- Clear the session counters for a fresh run
    PROCEDURE reset_session;

END registrar_pkg;
/


CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- ---------------------------------------
    -- Session state: one counter per event kind (R8). These are
    -- package variables, not table rows; the initialization section
    -- below sets them to zero when the session first uses the package.
    -- ---------------------------------------
    g_enrolled        NUMBER := 0;
    g_rejected        NUMBER := 0;
    g_scores_saved    NUMBER := 0;
    g_scores_rejected NUMBER := 0;
    g_gpa_updates     NUMBER := 0;

    -- ---------------------------------------
    -- Purpose : the six eligibility checks, in the required order
    -- Params  : p_student_id IN students.student_id%TYPE
    --           p_course_id  IN courses.course_id%TYPE
    -- Returns : 'OK' or the first failing reason
    -- Rules   : R1, R2, R3 (via fn_seats_left), R4
    -- ---------------------------------------
    FUNCTION fn_can_enroll (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE
    ) RETURN VARCHAR2
    IS
        v_status      students.status%TYPE;
        v_gpa         students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_first_digit CHAR(1);
        v_enrolled    NUMBER;
    BEGIN
        -- 1. student must exist
        BEGIN
            SELECT status, gpa
            INTO   v_status, v_gpa
            FROM   students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- 2. R1: only Active students, and a NULL status is not Active
        IF NVL(UPPER(v_status), 'X') <>
           UPPER(reg_constants_pkg.c_status_active) THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 3. course must exist
        BEGIN
            SELECT course_code
            INTO   v_course_code
            FROM   courses
            WHERE  course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. R2: any enrollment row counts, Active or not
        SELECT COUNT(*)
        INTO   v_enrolled
        FROM   enrollments
        WHERE  student_id = p_student_id
        AND    course_id  = p_course_id;

        IF v_enrolled > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. R3: reuse the shared seat function instead of counting again
        IF reg_util_pkg.fn_seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. R4: 500-level means the first digit of the code is 5
        v_first_digit := REGEXP_SUBSTR(v_course_code, '[0-9]');
        IF v_first_digit = reg_constants_pkg.c_advanced_level
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_advanced_gpa_min THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END fn_can_enroll;

    -- ---------------------------------------
    -- Purpose : the single writer of the audit trail
    -- Params  : p_action     IN registrar_log.action%TYPE
    --           p_student_id IN registrar_log.student_id%TYPE
    --           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
    --           p_details    IN registrar_log.details%TYPE DEFAULT NULL
    -- Rules   : R8 (logged_by and logged_at come from column defaults)
    -- ---------------------------------------
    PROCEDURE pr_log_action (
        p_action     IN registrar_log.action%TYPE,
        p_student_id IN registrar_log.student_id%TYPE,
        p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
        p_details    IN registrar_log.details%TYPE DEFAULT NULL
    )
    IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id,
                                   course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
                p_course_id, p_details);
    END pr_log_action;

    -- ---------------------------------------
    -- Purpose : enrolls by course id, or explains the rejection
    -- Params  : p_student_id IN students.student_id%TYPE
    --           p_course_id  IN courses.course_id%TYPE
    --           p_message    OUT VARCHAR2
    -- Rules   : R1-R4 (through fn_can_enroll), R8
    -- ---------------------------------------
    PROCEDURE enroll_student (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE,
        p_message    OUT VARCHAR2
    )
    IS
        v_check VARCHAR2(30);
        v_name  VARCHAR2(100);
        v_code  courses.course_code%TYPE;
    BEGIN
        -- The procedure holds no rule itself; it reacts to the answer
        v_check := fn_can_enroll(p_student_id, p_course_id);

        IF v_check = 'OK' THEN
            v_code := reg_util_pkg.fn_course_code_by_id(p_course_id);
            v_name := reg_util_pkg.fn_student_name(p_student_id);

            INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, grade, score, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    TRUNC(SYSDATE), NULL, NULL,
                    reg_constants_pkg.c_status_active);

            pr_log_action(reg_constants_pkg.c_action_enroll,
                          p_student_id, p_course_id,
                          'Enrolled in ' || v_code);
            g_enrolled := g_enrolled + 1;
            p_message := 'Enrolled: ' || v_name || ' in ' || v_code;
        ELSE
            pr_log_action(reg_constants_pkg.c_action_enroll_rejected,
                          p_student_id, p_course_id, v_check);
            g_rejected := g_rejected + 1;
            p_message := 'Rejected: ' || v_check;
        END IF;
    END enroll_student;

    -- ---------------------------------------
    -- Purpose : enrolls by the course code printed on the paper form
    -- Params  : p_student_id  IN students.student_id%TYPE
    --           p_course_code IN courses.course_code%TYPE
    --           p_message     OUT VARCHAR2
    -- Rules   : R1-R4 (through fn_can_enroll), R8
    -- ---------------------------------------
    PROCEDURE enroll_student (
        p_student_id  IN students.student_id%TYPE,
        p_course_code IN courses.course_code%TYPE,
        p_message     OUT VARCHAR2
    )
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        -- Resolve first; an unknown code becomes NULL and is rejected
        -- as COURSE NOT FOUND by the shared gatekeeper.
        v_course_id := reg_util_pkg.fn_course_id_by_code(p_course_code);
        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- ---------------------------------------
    -- Purpose : validates, rounds and stores a score plus its grade
    -- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE
    --           p_score         IN NUMBER
    --           p_message       OUT VARCHAR2
    -- Rules   : R5, R6, R8
    -- ---------------------------------------
    PROCEDURE record_score (
        p_enrollment_id IN enrollments.enrollment_id%TYPE,
        p_score         IN NUMBER,
        p_message       OUT VARCHAR2
    )
    IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_score      NUMBER;
        v_grade      enrollments.grade%TYPE;
    BEGIN
        -- R5, first half: reject anything outside 0-100 unchanged
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            pr_log_action(reg_constants_pkg.c_action_score_rejected,
                          NULL, NULL,
                          'Enrollment ' || p_enrollment_id || ': score ' ||
                          NVL(TO_CHAR(p_score), 'NULL') || ' outside 0-100');
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: score ' ||
                         NVL(TO_CHAR(p_score), 'NULL') ||
                         ' is outside 0-100';
            RETURN;
        END IF;

        -- R5, second half: round through the shared utility
        v_score := reg_util_pkg.fn_round_score(p_score);
        v_grade := reg_util_pkg.fn_letter_grade(v_score);

        -- Old values are read first because they go into the log
        BEGIN
            SELECT student_id, course_id, score
            INTO   v_student_id, v_course_id, v_old_score
            FROM   enrollments
            WHERE  enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pr_log_action(reg_constants_pkg.c_action_score_rejected,
                              NULL, NULL,
                              'Enrollment ' || p_enrollment_id ||
                              ' not found');
                g_scores_rejected := g_scores_rejected + 1;
                p_message := 'Rejected: enrollment ' || p_enrollment_id ||
                             ' not found';
                RETURN;
        END;

        UPDATE enrollments
        SET    score = v_score,
               grade = v_grade
        WHERE  enrollment_id = p_enrollment_id;

        -- Required not-found guard, and a second line of defence
        IF SQL%ROWCOUNT = 0 THEN
            pr_log_action(reg_constants_pkg.c_action_score_rejected,
                          v_student_id, v_course_id,
                          'Enrollment ' || p_enrollment_id || ' not found');
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: enrollment ' || p_enrollment_id ||
                         ' not found';
            RETURN;
        END IF;

        pr_log_action(reg_constants_pkg.c_action_score,
                      v_student_id, v_course_id,
                      'Score ' || NVL(TO_CHAR(v_old_score), 'none') ||
                      ' -> ' || TO_CHAR(v_score) ||
                      ' (' || v_grade || ')');
        g_scores_saved := g_scores_saved + 1;
        p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    END record_score;

    -- ---------------------------------------
    -- Purpose : recalculates one student's GPA under R7
    -- Params  : p_student_id IN  students.student_id%TYPE
    --           p_old_gpa    OUT students.gpa%TYPE
    --           p_new_gpa    OUT students.gpa%TYPE
    -- Rules   : R7, R8 (log only when the value changes)
    -- ---------------------------------------
    PROCEDURE recalculate_gpa (
        p_student_id IN  students.student_id%TYPE,
        p_old_gpa    OUT students.gpa%TYPE,
        p_new_gpa    OUT students.gpa%TYPE
    )
    IS
        v_avg   NUMBER;
        v_old   students.gpa%TYPE;
        v_new   students.gpa%TYPE;
    BEGIN
        v_avg := reg_util_pkg.fn_student_average(p_student_id);

        BEGIN
            SELECT gpa
            INTO   v_old
            FROM   students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_old_gpa := NULL;   -- nothing to recalculate
                p_new_gpa := NULL;
                RETURN;
        END;

        p_old_gpa := v_old;

        -- R7: nothing graded means no recalculation and no write
        IF v_avg IS NULL THEN
            p_new_gpa := v_old;
            RETURN;
        END IF;

        v_new := reg_util_pkg.fn_gpa_from_average(v_avg);
        p_new_gpa := v_new;

        -- NVL makes a NULL stored GPA count as a change
        IF NVL(v_old, -1) <> v_new THEN
            UPDATE students
            SET    gpa = v_new
            WHERE  student_id = p_student_id;

            pr_log_action(reg_constants_pkg.c_action_gpa_update,
                          p_student_id, NULL,
                          'GPA ' || NVL(TO_CHAR(v_old), 'none') ||
                          ' -> ' || TO_CHAR(v_new));
            g_gpa_updates := g_gpa_updates + 1;
        END IF;
    END recalculate_gpa;

    -- ---------------------------------------
    -- Purpose : prints what this session did, from memory only
    -- Params  : none
    -- Rules   : R8 is already satisfied by the log rows; this adds none
    -- ---------------------------------------
    PROCEDURE print_session_summary
    IS
        v_total NUMBER;
    BEGIN
        v_total := g_enrolled + g_rejected
                   + g_scores_saved + g_scores_rejected
                   + g_gpa_updates;

        DBMS_OUTPUT.PUT_LINE('--- Session summary (counters in memory) ---');
        DBMS_OUTPUT.PUT_LINE(RPAD('Enrollments saved', 26) || g_enrolled);
        DBMS_OUTPUT.PUT_LINE(RPAD('Enrollments rejected', 26) || g_rejected);
        DBMS_OUTPUT.PUT_LINE(RPAD('Scores saved', 26) || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE(RPAD('Scores rejected', 26) || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE(RPAD('GPA updates', 26) || g_gpa_updates);
        DBMS_OUTPUT.PUT_LINE(RPAD('Total events', 26) || v_total);
        DBMS_OUTPUT.PUT_LINE('(No rows were written by this summary.)');
    END print_session_summary;

    -- ---------------------------------------
    -- Purpose : clears the five session counters
    -- Params  : none
    -- Rules   : none (memory only)
    -- ---------------------------------------
    PROCEDURE reset_session
    IS
    BEGIN
        g_enrolled        := 0;
        g_rejected        := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
        DBMS_OUTPUT.PUT_LINE('Session counters reset.');
    END reset_session;

BEGIN
    -- Initialization section: runs once, on first use of the package
    -- in a session. A second SQL*Plus window gets its own copy.
    g_enrolled        := 0;
    g_rejected        := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;

END registrar_pkg;
/


-- ---------------------------------------------------------------
-- Proof: the package and body compile, and only the public API is
-- listed in the specification.
-- ---------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER  BY object_type;

-- The private names must not appear in the specification (type
-- PACKAGE); they appear in the body only.
SELECT type,
       COUNT(*) AS private_name_mentions
FROM   user_source
WHERE  name = 'REGISTRAR_PKG'
AND    (UPPER(text) LIKE '%FN_CAN_ENROLL%' OR UPPER(text) LIKE '%PR_LOG_ACTION%')
GROUP  BY type
ORDER  BY type;

-- Exactly what the specification exposes to callers.
SELECT line, text
FROM   user_source
WHERE  name = 'REGISTRAR_PKG'
AND    type = 'PACKAGE'
AND    (UPPER(text) LIKE '%PROCEDURE%' OR UPPER(text) LIKE '%FUNCTION%')
ORDER  BY line;
