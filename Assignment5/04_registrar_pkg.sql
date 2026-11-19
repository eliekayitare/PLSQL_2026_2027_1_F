-- ============================================================
-- Project : INSY 8311 - Assignment 5: Registrar Module 2.0
-- File    : 04_registrar_pkg.sql
-- Phase   : 3 - registrar_pkg: private routines, state, initialization
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PACKAGE registrar_pkg
IS
    PROCEDURE enroll_student (
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    );

    PROCEDURE enroll_student (
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    );

    PROCEDURE record_score (
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    );

    PROCEDURE recalculate_gpa (
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    );

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;
END registrar_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY registrar_pkg
IS
    ----------------------------------------------------------------
    -- PRIVATE STATE (not visible outside the package)
    -- Session counters, the session start time and the semester.
    -- They live in session memory, so ROLLBACK does not touch them.
    ----------------------------------------------------------------
    g_enrolled        NUMBER := 0;
    g_enroll_rejected NUMBER := 0;
    g_scores_saved    NUMBER := 0;
    g_scores_rejected NUMBER := 0;
    g_gpas_updated    NUMBER := 0;
    g_session_start   TIMESTAMP;
    g_semester        courses.semester%TYPE;

    -- Text returned by can_enroll when every rule passes
    c_ok CONSTANT VARCHAR2(2) := 'OK';

    ----------------------------------------------------------------
    -- log_action (PRIVATE)
    -- Purpose : writes one row to REGISTRAR_LOG. Private so that
    --           every log row comes from a rule-checked procedure.
    -- Params  : p_action IN VARCHAR2, p_student_id IN NUMBER,
    --           p_course_id IN NUMBER, p_details IN VARCHAR2
    -- Rules   : R8 (user and time come from the column defaults), R9
    ----------------------------------------------------------------
    PROCEDURE log_action (
        p_action     IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_details    IN VARCHAR2
    )
    IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
                SUBSTR(p_details, 1, 400));
    END log_action;

    ----------------------------------------------------------------
    -- can_enroll (PRIVATE)
    -- Purpose : the eligibility check. Private so nobody can get an
    --           'OK' and then insert an enrollment around the rules.
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Returns : 'OK' or the first failing rule, in this order:
    --           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
    --           'COURSE NOT FOUND', 'ALREADY ENROLLED',
    --           'COURSE FULL', 'GPA TOO LOW'
    -- Rules   : R1, R2, R3 (through reg_util_pkg.seats_left), R4
    ----------------------------------------------------------------
    FUNCTION can_enroll (
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_status      students.status%TYPE;
        v_gpa         students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_already     NUMBER;
        v_seats       NUMBER;
    BEGIN
        -- Student must exist
        BEGIN
            SELECT status, gpa
            INTO   v_status, v_gpa
            FROM   students
            WHERE  student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- R1: only Active students may enroll
        IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- Course must exist
        BEGIN
            SELECT course_code
            INTO   v_course_code
            FROM   courses
            WHERE  course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- R2: no double enrollment
        SELECT COUNT(*)
        INTO   v_already
        FROM   enrollments
        WHERE  student_id = p_student_id
        AND    course_id  = p_course_id;

        IF v_already > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- R3: a free seat must be left
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats IS NOT NULL AND v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- R4: 500-level courses need the minimum GPA
        IF REGEXP_SUBSTR(v_course_code, '[0-9]') = reg_constants_pkg.c_level_500
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN c_ok;
    END can_enroll;

    ----------------------------------------------------------------
    -- enroll_student (version 1, by course ID)
    -- Purpose : enrolls a student when can_enroll says OK, otherwise
    --           rejects the request; both outcomes are logged and counted.
    --           All the enrollment logic is here, once.
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER,
    --           p_message OUT VARCHAR2
    --           'Enrolled: [name] in [course code] ([semester])'
    --           or 'Rejected: [reason]'
    -- Rules   : R1-R4 (through can_enroll), R8, R9
    ----------------------------------------------------------------
    PROCEDURE enroll_student (
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    )
    IS
        v_check       VARCHAR2(30);
        v_course_code courses.course_code%TYPE;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check = c_ok THEN
            INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, grade, score, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    SYSDATE, NULL, NULL, reg_constants_pkg.c_enrollment_active);

            SELECT course_code
            INTO   v_course_code
            FROM   courses
            WHERE  course_id = p_course_id;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_course_code || ' (' || g_semester || ')';
            log_action(reg_constants_pkg.c_action_enroll, p_student_id, p_course_id, p_message);
            g_enrolled := g_enrolled + 1;
        ELSE
            p_message := 'Rejected: ' || v_check;
            log_action(reg_constants_pkg.c_action_enroll_rejected, p_student_id, p_course_id, v_check);
            g_enroll_rejected := g_enroll_rejected + 1;
        END IF;
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            p_message := 'Rejected: ALREADY ENROLLED';
            log_action(reg_constants_pkg.c_action_enroll_rejected, p_student_id, p_course_id,
                       'ALREADY ENROLLED');
            g_enroll_rejected := g_enroll_rejected + 1;
        WHEN OTHERS THEN
            p_message := 'Rejected: unexpected error - ' || SUBSTR(SQLERRM, 1, 150);
            g_enroll_rejected := g_enroll_rejected + 1;
    END enroll_student;

    ----------------------------------------------------------------
    -- enroll_student (version 2, by course code)
    -- Purpose : finds the course ID from the code ('COURSE NOT FOUND'
    --           if there is none), then calls version 1, so the
    --           enrollment logic exists only once.
    -- Params  : p_student_id IN NUMBER, p_course_code IN VARCHAR2,
    --           p_message OUT VARCHAR2
    -- Rules   : R1-R4 (through version 1), R8, R9
    ----------------------------------------------------------------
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
            INTO   v_course_id
            FROM   courses
            WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                log_action(reg_constants_pkg.c_action_enroll_rejected, p_student_id, NULL,
                           'COURSE NOT FOUND (' || p_course_code || ')');
                g_enroll_rejected := g_enroll_rejected + 1;
                RETURN;
        END;

        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    ----------------------------------------------------------------
    -- record_score
    -- Purpose : validates, rounds and saves a score and its letter
    --           grade for one enrollment; logs and counts the outcome
    -- Params  : p_enrollment_id IN NUMBER, p_score IN NUMBER,
    --           p_message OUT VARCHAR2
    --           'Score saved: 87.5 (B)' or 'Rejected: [reason]'
    -- Rules   : R5 (range and rounding), R6, R8, R9
    ----------------------------------------------------------------
    PROCEDURE record_score (
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    )
    IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_score      enrollments.score%TYPE;
        v_grade      enrollments.grade%TYPE;
    BEGIN
        -- Old values for the log. A missing enrollment is detected
        -- below with SQL%ROWCOUNT, so NO_DATA_FOUND is ignored here.
        BEGIN
            SELECT student_id, course_id, score
            INTO   v_student_id, v_course_id, v_old_score
            FROM   enrollments
            WHERE  enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;

        -- R5: the score must be inside the valid range
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_min_score
                         || ' and ' || reg_constants_pkg.c_max_score;
            log_action(reg_constants_pkg.c_action_score_rejected, v_student_id, v_course_id,
                       'Enrollment ' || p_enrollment_id || ': score '
                       || NVL(TO_CHAR(p_score), 'NULL') || ' is outside the valid range');
            g_scores_rejected := g_scores_rejected + 1;
            RETURN;
        END IF;

        v_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_score);

        UPDATE enrollments
        SET    score = v_score,
               grade = v_grade
        WHERE  enrollment_id = p_enrollment_id;

        IF SQL%ROWCOUNT = 0 THEN
            p_message := 'Rejected: enrollment not found';
            log_action(reg_constants_pkg.c_action_score_rejected, NULL, NULL,
                       'Enrollment ' || p_enrollment_id || ' does not exist');
            g_scores_rejected := g_scores_rejected + 1;
        ELSE
            p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
            log_action(reg_constants_pkg.c_action_score, v_student_id, v_course_id,
                       'Enrollment ' || p_enrollment_id || ': '
                       || NVL(TO_CHAR(v_old_score, 'FM990.0'), 'none') || ' -> '
                       || TO_CHAR(v_score, 'FM990.0'));
            g_scores_saved := g_scores_saved + 1;
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Rejected: unexpected error - ' || SUBSTR(SQLERRM, 1, 150);
            g_scores_rejected := g_scores_rejected + 1;
    END record_score;

    ----------------------------------------------------------------
    -- recalculate_gpa
    -- Purpose : recalculates one student's GPA from the graded scores
    --           and stores it when it changed (counted and logged)
    -- Params  : p_student_id IN NUMBER, p_old_gpa OUT NUMBER,
    --           p_new_gpa OUT NUMBER. With nothing graded both OUT
    --           values are the current GPA; NULL for an unknown student.
    -- Rules   : R7, R8, R9
    ----------------------------------------------------------------
    PROCEDURE recalculate_gpa (
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    )
    IS
        v_current_gpa students.gpa%TYPE;
        v_average     NUMBER;
        v_calculated  students.gpa%TYPE;
    BEGIN
        SELECT gpa
        INTO   v_current_gpa
        FROM   students
        WHERE  student_id = p_student_id;

        p_old_gpa := v_current_gpa;
        p_new_gpa := v_current_gpa;

        SELECT AVG(score)
        INTO   v_average
        FROM   enrollments
        WHERE  student_id = p_student_id
        AND    score IS NOT NULL;

        -- Nothing graded: leave the GPA alone
        IF v_average IS NULL THEN
            RETURN;
        END IF;

        v_calculated := LEAST(ROUND(v_average / reg_constants_pkg.c_gpa_divisor, 2),
                              reg_constants_pkg.c_gpa_max);

        IF v_current_gpa IS NULL OR v_calculated <> v_current_gpa THEN
            UPDATE students
            SET    gpa = v_calculated
            WHERE  student_id = p_student_id;

            p_new_gpa := v_calculated;
            log_action(reg_constants_pkg.c_action_gpa_update, p_student_id, NULL,
                       'GPA ' || NVL(TO_CHAR(v_current_gpa, 'FM0.00'), 'none')
                       || ' -> ' || TO_CHAR(v_calculated, 'FM0.00'));
            g_gpas_updated := g_gpas_updated + 1;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    ----------------------------------------------------------------
    -- print_session_summary
    -- Purpose : prints the session counters and the session start
    --           time. Writes nothing to the database.
    -- Params  : none
    -- Rules   : none
    ----------------------------------------------------------------
    PROCEDURE print_session_summary
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Session started: ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Enrolled ' || g_enrolled
                             || ', Rejected ' || g_enroll_rejected
                             || ', Scores saved ' || g_scores_saved
                             || ', Scores rejected ' || g_scores_rejected
                             || ', GPA updates ' || g_gpas_updated);
    END print_session_summary;

    ----------------------------------------------------------------
    -- reset_session
    -- Purpose : sets all session counters back to zero
    -- Params  : none
    -- Rules   : none
    ----------------------------------------------------------------
    PROCEDURE reset_session
    IS
    BEGIN
        g_enrolled        := 0;
        g_enroll_rejected := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpas_updated    := 0;
    END reset_session;

-- INITIALIZATION SECTION: runs once per session, the first time
-- anything in the package is used. It records the start time,
-- reads the current semester and announces the package.
BEGIN
    g_session_start := SYSTIMESTAMP;

    SELECT MAX(semester)
    INTO   g_semester
    FROM   courses;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS
