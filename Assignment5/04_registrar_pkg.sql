-- ============================================================================
-- SCRIPT  : 04_registrar_pkg.sql
-- PURPOSE : Phase 3 - Core Registrar Package (Overloading, Private Helpers,
--           Session State, and Initialization Block)
-- MODULE  : Registrar Module 2.0
-- ============================================================================
-- ============================================================================
-- PACKAGE : registrar_pkg
-- Purpose : Handles student enrollment (by ID or course code), score recording,
--           GPA recalculation, audit logging, and session state tracking (R1-R9).
-- Public  : enroll_student (2 versions), record_score, recalculate_gpa,
--           print_session_summary, reset_session
-- Rules   : R1 - R9
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

    -- Enrolls a student using numeric course_id (Rules R1-R4, R8, R9)
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    );

    -- Overloaded: Enrolls a student using course_code e.g. 'CS202' (Rules R1-R4, R8, R9)
    PROCEDURE enroll_student(
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    );

    -- Validates, rounds, and saves a score + letter grade (Rules R5, R6, R8, R9)
    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    );

    -- Recalculates student GPA from graded scores (Rules R7, R8, R9)
    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    );

    -- Prints current session start time and operation counters
    PROCEDURE print_session_summary;

    -- Resets all session counters back to zero
    PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- ------------------------------------------------------------------------
    -- PRIVATE SESSION STATE VARIABLES (Persists for the user's DB session)
    -- ------------------------------------------------------------------------
    g_enrolled_count   NUMBER := 0;
    g_rejected_count   NUMBER := 0;
    g_scores_saved     NUMBER := 0;
    g_scores_rejected  NUMBER := 0;
    g_gpa_updates      NUMBER := 0;
    g_session_start    TIMESTAMP;
    g_current_semester courses.semester%TYPE;

    -- ========================================================================
    -- PRIVATE PROCEDURE: log_action
    -- Purpose : Inserts one audit record into REGISTRAR_LOG (Rule R8)
    -- Params  : p_action, p_student_id, p_course_id, p_details
    -- ========================================================================
    PROCEDURE log_action(
        p_action     IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_details    IN VARCHAR2
    ) IS
    BEGIN
        INSERT INTO registrar_log (
            log_id, action, student_id, course_id, details
        ) VALUES (
            registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, SUBSTR(p_details, 1, 400)
        );
    END log_action;

    -- ========================================================================
    -- PRIVATE FUNCTION: can_enroll
    -- Purpose : Evaluates enrollment eligibility in exact priority order:
    --           1. STUDENT NOT FOUND
    --           2. STUDENT NOT ACTIVE (R1)
    --           3. COURSE NOT FOUND
    --           4. ALREADY ENROLLED (R2)
    --           5. COURSE FULL (R3)
    --           6. GPA TOO LOW for 500-level courses (R4)
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Returns : 'OK' or the first failing rule string
    -- ========================================================================
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2 IS
        v_stu_status  students.status%TYPE;
        v_stu_gpa     students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_dup_count   NUMBER;
        v_seats       NUMBER;
    BEGIN
        -- 1 & 2. Check student existence and Active status (Rule R1)
        BEGIN
            SELECT status, gpa
            INTO v_stu_status, v_stu_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF v_stu_status <> reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 3. Check course existence
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. Check duplicate enrollment in the same course (Rule R2)
        SELECT COUNT(*)
        INTO v_dup_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id  = p_course_id;

        IF v_dup_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Check seat capacity via reg_util_pkg.seats_left (Rule R3)
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF NVL(v_seats, 0) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. Check 500-level prerequisite GPA >= 3.00 (Rule R4)
        IF REGEXP_SUBSTR(v_course_code, '[0-9]') = reg_constants_pkg.c_level_500_digit THEN
            IF NVL(v_stu_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- ========================================================================
    -- PUBLIC PROCEDURE: enroll_student (Version 1 - by Course ID)
    -- Purpose : Validates eligibility, inserts Active enrollment, logs result,
    --           and updates session counters (Rules R1-R4, R8, R9).
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER, p_message OUT VARCHAR2
    -- ========================================================================
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_reason      VARCHAR2(50);
        v_stu_name    VARCHAR2(120);
        v_course_code courses.course_code%TYPE;
        v_semester    courses.semester%TYPE;
        v_new_enr_id  NUMBER;
    BEGIN
        v_reason := can_enroll(p_student_id, p_course_id);

        IF v_reason <> 'OK' THEN
            p_message := 'Rejected: ' || v_reason;
            g_rejected_count := g_rejected_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_act_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => p_message
            );
            RETURN;
        END IF;

        -- Fetch course details for message
        SELECT course_code, NVL(semester, g_current_semester)
        INTO v_course_code, v_semester
        FROM courses
        WHERE course_id = p_course_id;

        v_stu_name := reg_util_pkg.student_name(p_student_id);

        -- Generate next enrollment_id safely without external sequence dependency
        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr_id
        FROM enrollments;

        INSERT INTO enrollments (
            enrollment_id, student_id, course_id, enrollment_date, status
        ) VALUES (
            v_new_enr_id, p_student_id, p_course_id, SYSDATE, reg_constants_pkg.c_status_active
        );

        p_message := 'Enrolled: ' || v_stu_name || ' in ' || v_course_code || ' (' || v_semester || ')';
        g_enrolled_count := g_enrolled_count + 1;

        log_action(
            p_action     => reg_constants_pkg.c_act_enroll,
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => p_message
        );
    END enroll_student;

    -- ========================================================================
    -- PUBLIC PROCEDURE: enroll_student (Version 2 - by Course Code)
    -- Purpose : Resolves p_course_code to course_id and delegates to Version 1
    -- Params  : p_student_id IN NUMBER, p_course_code IN VARCHAR2, p_message OUT VARCHAR2
    -- ========================================================================
    PROCEDURE enroll_student(
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    ) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        -- Delegate to ID version so enrollment logic exists in only one place
        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_message := 'Rejected: COURSE NOT FOUND';
            g_rejected_count := g_rejected_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_act_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => NULL,
                p_details    => p_message || ' (' || p_course_code || ')'
            );
    END enroll_student;

    -- ========================================================================
    -- PUBLIC PROCEDURE: record_score
    -- Purpose : Validates score range (0..100), rounds to 0.5, assigns letter
    --           grade, updates ENROLLMENTS, logs result, and updates counters.
    -- Params  : p_enrollment_id IN NUMBER, p_score IN NUMBER, p_message OUT VARCHAR2
    -- Rules   : R5, R6, R8, R9
    -- ========================================================================
    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    ) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_rounded    NUMBER;
        v_grade      VARCHAR2(2);
    BEGIN
        -- Verify enrollment exists
        BEGIN
            SELECT student_id, course_id
            INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                g_scores_rejected := g_scores_rejected + 1;
                log_action(
                    p_action     => reg_constants_pkg.c_act_score_rejected,
                    p_student_id => NULL,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (ID: ' || p_enrollment_id || ')'
                );
                RETURN;
        END;

        -- Validate score range [0, 100] (Rule R5)
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            p_message := 'Rejected: SCORE OUT OF RANGE (' || NVL(TO_CHAR(p_score), 'NULL') || ')';
            g_scores_rejected := g_scores_rejected + 1;
            log_action(
                p_action     => reg_constants_pkg.c_act_score_rejected,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => p_message || ' on enrollment ' || p_enrollment_id
            );
            RETURN;
        END IF;

        -- Round to nearest 0.5 and compute letter grade via reg_util_pkg (Rules R5 & R6)
        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
        g_scores_saved := g_scores_saved + 1;

        log_action(
            p_action     => reg_constants_pkg.c_act_score,
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => p_message || ' for enrollment ' || p_enrollment_id
        );
    END record_score;

    -- ========================================================================
    -- PUBLIC PROCEDURE: recalculate_gpa
    -- Purpose : Computes GPA = ROUND(AVG(score) / 25, 2) capped at 4.00 when
    --           at least one graded enrollment exists; updates STUDENTS & logs.
    -- Params  : p_student_id IN NUMBER, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER
    -- Rules   : R7, R8, R9
    -- ========================================================================
    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    ) IS
        v_avg_score    NUMBER;
        v_graded_count NUMBER;
        v_calc_gpa     NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT COUNT(score), AVG(score)
        INTO v_graded_count, v_avg_score
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        -- Rule R7: Recalculate only when at least one course is graded
        IF v_graded_count = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        v_calc_gpa := ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2);
        IF v_calc_gpa > reg_constants_pkg.c_max_gpa THEN
            v_calc_gpa := reg_constants_pkg.c_max_gpa;
        END IF;

        p_new_gpa := v_calc_gpa;

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        g_gpa_updates := g_gpa_updates + 1;

        log_action(
            p_action     => reg_constants_pkg.c_act_gpa_update,
            p_student_id => p_student_id,
            p_course_id  => NULL,
            p_details    => 'GPA updated: ' || TO_CHAR(NVL(p_old_gpa, 0), 'FM0.00') ||
                            ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00')
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    -- ========================================================================
    -- PUBLIC PROCEDURE: print_session_summary
    -- Purpose : Displays session start timestamp and current session counters
    -- ========================================================================
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_PKG SESSION SUMMARY');
        DBMS_OUTPUT.PUT_LINE('Session Started : ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Active Semester : ' || g_current_semester);
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_count);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_count);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
        DBMS_OUTPUT.PUT_LINE('============================================================');
    END print_session_summary;

    -- ========================================================================
    -- PUBLIC PROCEDURE: reset_session
    -- Purpose : Resets all session counters back to 0
    -- ========================================================================
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_count  := 0;
        g_rejected_count  := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
        DBMS_OUTPUT.PUT_LINE('registrar_pkg session counters reset to 0.');
    END reset_session;

-- ----------------------------------------------------------------------------
-- PACKAGE INITIALIZATION SECTION (Runs once per session on first reference)
-- ----------------------------------------------------------------------------
BEGIN
    g_session_start := SYSTIMESTAMP;

    BEGIN
        SELECT semester
        INTO g_current_semester
        FROM (
            SELECT semester
            FROM courses
            WHERE semester IS NOT NULL
            ORDER BY semester DESC
        )
        WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_current_semester := '2026-1';
    END;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/

-- Quick verification that specification and body compiled cleanly
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';