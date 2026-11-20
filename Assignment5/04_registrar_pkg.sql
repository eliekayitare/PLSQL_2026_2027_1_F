-- =============================================================================
-- File: 04_registrar_pkg.sql
-- Phase 3: registrar_pkg - Private Routines, State and Initialization
--          (INSY 8311 - Assignment 5)
--
-- PACKAGE: registrar_pkg
-- Purpose: enrollment, scores and GPA (R1-R9)
-- Public : enroll_student (2 versions), record_score,
--          recalculate_gpa, print_session_summary,
--          reset_session
-- Author : INEZA ANGE PROMISE  ID: 29803
-- =============================================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE registrar_pkg IS
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_id  IN NUMBER,
                             p_message    OUT VARCHAR2);

    PROCEDURE enroll_student(p_student_id  IN NUMBER,
                             p_course_code IN VARCHAR2,
                             p_message     OUT VARCHAR2);

    PROCEDURE record_score(p_enrollment_id IN NUMBER,
                           p_score         IN NUMBER,
                           p_message       OUT VARCHAR2);

    PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- -------------------------------------------------------------------------
    -- Private session state variables (updated without extra DB writes)
    -- -------------------------------------------------------------------------
    g_enrolled_count       NUMBER := 0;
    g_rejected_count       NUMBER := 0;
    g_scores_saved_count   NUMBER := 0;
    g_scores_rej_count     NUMBER := 0;
    g_gpa_updates_count    NUMBER := 0;
    g_session_start        TIMESTAMP WITH TIME ZONE;
    g_current_semester     courses.semester%TYPE;

    -- -------------------------------------------------------------------------
    -- Routine: log_action (PRIVATE)
    -- Purpose: Inserts an audit row into REGISTRAR_LOG using sequence and constants
    -- Params : p_action (IN VARCHAR2), p_student_id (IN NUMBER),
    --          p_course_id (IN NUMBER), p_details (IN VARCHAR2)
    -- Rules  : R8, R9 (no COMMIT or ROLLBACK inside package)
    -- -------------------------------------------------------------------------
    PROCEDURE log_action(p_action     IN VARCHAR2,
                         p_student_id IN NUMBER,
                         p_course_id  IN NUMBER,
                         p_details    IN VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log (
            log_id,
            action,
            student_id,
            course_id,
            details,
            logged_by,
            logged_at
        ) VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details,
            USER,
            SYSDATE
        );
    END log_action;

    -- -------------------------------------------------------------------------
    -- Routine: can_enroll (PRIVATE)
    -- Purpose: Validates whether a student may enroll in a course and returns
    --          'OK' or the first failing business rule reason in priority order
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER)
    -- Rules  : R1, R2, R3, R4 (checks order: STUDENT NOT FOUND,
    --          STUDENT NOT ACTIVE, COURSE NOT FOUND, ALREADY ENROLLED,
    --          COURSE FULL, GPA TOO LOW)
    -- -------------------------------------------------------------------------
    FUNCTION can_enroll(p_student_id IN NUMBER,
                        p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_student_status students.status%TYPE;
        v_student_gpa    students.gpa%TYPE;
        v_course_code    courses.course_code%TYPE;
        v_seats_left     NUMBER;
        v_already_count  NUMBER;
        v_course_num     NUMBER;
    BEGIN
        -- 1. Check student existence
        BEGIN
            SELECT status, gpa
              INTO v_student_status, v_student_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- 2. Check student Active status (Rule R1)
        IF v_student_status IS NULL
           OR v_student_status <> reg_constants_pkg.c_status_active THEN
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

        -- 4. Check duplicate enrollment in same course (Rule R2)
        SELECT COUNT(*)
          INTO v_already_count
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id = p_course_id;

        IF v_already_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Check remaining seats in course (Rule R3 via reg_util_pkg.seats_left)
        v_seats_left := reg_util_pkg.seats_left(p_course_id);
        IF v_seats_left IS NULL OR v_seats_left <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. Check 500-level course minimum GPA requirement (Rule R4)
        BEGIN
            v_course_num := TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+'));
        EXCEPTION
            WHEN VALUE_ERROR THEN
                v_course_num := 0;
        END;

        IF v_course_num >= reg_constants_pkg.c_level_500_min
           AND NVL(v_student_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- -------------------------------------------------------------------------
    -- Routine: enroll_student (PUBLIC - by course_id)
    -- Purpose: Enrolls a student in a course by course_id after running checks
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER),
    --          p_message (OUT VARCHAR2)
    -- Rules  : R1, R2, R3, R4, R8, R9
    -- -------------------------------------------------------------------------
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_id  IN NUMBER,
                             p_message    OUT VARCHAR2) IS
        v_check_result VARCHAR2(100);
        v_student_name VARCHAR2(150);
        v_course_code  courses.course_code%TYPE;
        v_semester     courses.semester%TYPE;
    BEGIN
        v_check_result := can_enroll(p_student_id, p_course_id);

        IF v_check_result <> 'OK' THEN
            p_message := 'Rejected: ' || v_check_result;
            g_rejected_count := g_rejected_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_action_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => p_message
            );
            RETURN;
        END IF;

        SELECT course_code, NVL(semester, g_current_semester)
          INTO v_course_code, v_semester
          FROM courses
         WHERE course_id = p_course_id;

        v_student_name := reg_util_pkg.student_name(p_student_id);

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        ) VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            reg_constants_pkg.c_status_active
        );

        p_message := 'Enrolled: ' || v_student_name || ' in '
                     || v_course_code || ' (' || v_semester || ')';
        g_enrolled_count := g_enrolled_count + 1;

        log_action(
            p_action     => reg_constants_pkg.c_action_enroll,
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => p_message
        );
    END enroll_student;

    -- -------------------------------------------------------------------------
    -- Routine: enroll_student (PUBLIC - by course_code)
    -- Purpose: Resolves course_id from course_code and calls enroll_student(ID)
    -- Params : p_student_id (IN NUMBER), p_course_code (IN VARCHAR2),
    --          p_message (OUT VARCHAR2)
    -- Rules  : R1, R2, R3, R4, R8, R9 (delegates to ID overload)
    -- -------------------------------------------------------------------------
    PROCEDURE enroll_student(p_student_id  IN NUMBER,
                             p_course_code IN VARCHAR2,
                             p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));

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
                p_action     => reg_constants_pkg.c_action_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => NULL,
                p_details    => p_message || ' (code: ' || p_course_code || ')'
            );
    END enroll_student;

    -- -------------------------------------------------------------------------
    -- Routine: record_score (PUBLIC)
    -- Purpose: Validates, rounds, and records a score and letter grade for an
    --          existing enrollment
    -- Params : p_enrollment_id (IN NUMBER), p_score (IN NUMBER),
    --          p_message (OUT VARCHAR2)
    -- Rules  : R5, R6, R8, R9
    -- -------------------------------------------------------------------------
    PROCEDURE record_score(p_enrollment_id IN NUMBER,
                           p_score         IN NUMBER,
                           p_message       OUT VARCHAR2) IS
        v_student_id     enrollments.student_id%TYPE;
        v_course_id      enrollments.course_id%TYPE;
        v_rounded_score  NUMBER;
        v_letter_grade   VARCHAR2(5);
    BEGIN
        BEGIN
            SELECT student_id, course_id
              INTO v_student_id, v_course_id
              FROM enrollments
             WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                g_scores_rej_count := g_scores_rej_count + 1;
                log_action(
                    p_action     => reg_constants_pkg.c_action_score_rejected,
                    p_student_id => NULL,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (enrollment_id: ' || p_enrollment_id || ')'
                );
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            p_message := 'Rejected: SCORE OUT OF RANGE';
            g_scores_rej_count := g_scores_rej_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_action_score_rejected,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => p_message || ' (score: ' || NVL(TO_CHAR(p_score), 'NULL') || ')'
            );
            RETURN;
        END IF;

        v_rounded_score := reg_util_pkg.round_score(p_score);
        v_letter_grade  := reg_util_pkg.letter_grade(v_rounded_score);

        UPDATE enrollments
           SET score = v_rounded_score,
               grade = v_letter_grade
         WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: '
                     || TO_CHAR(v_rounded_score, 'FM990.0')
                     || ' (' || v_letter_grade || ')';
        g_scores_saved_count := g_scores_saved_count + 1;

        log_action(
            p_action     => reg_constants_pkg.c_action_score,
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => 'Enrollment ' || p_enrollment_id || ' -> ' || p_message
        );
    END record_score;

    -- -------------------------------------------------------------------------
    -- Routine: recalculate_gpa (PUBLIC)
    -- Purpose: Recalculates a student's GPA from graded enrollments when at
    --          least one score exists, updates STUDENTS.gpa, and logs change
    -- Params : p_student_id (IN NUMBER), p_old_gpa (OUT NUMBER),
    --          p_new_gpa (OUT NUMBER)
    -- Rules  : R7, R8, R9
    -- -------------------------------------------------------------------------
    PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
        v_avg_score    NUMBER;
        v_graded_count NUMBER;
        v_raw_gpa      NUMBER;
    BEGIN
        SELECT gpa
          INTO p_old_gpa
          FROM students
         WHERE student_id = p_student_id;

        SELECT COUNT(*), AVG(score)
          INTO v_graded_count, v_avg_score
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        IF v_graded_count = 0 OR v_avg_score IS NULL THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        v_raw_gpa := ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor,
                           reg_constants_pkg.c_gpa_scale);
        p_new_gpa := LEAST(v_raw_gpa, reg_constants_pkg.c_gpa_max);

        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        g_gpa_updates_count := g_gpa_updates_count + 1;

        log_action(
            p_action     => reg_constants_pkg.c_action_gpa_update,
            p_student_id => p_student_id,
            p_course_id  => NULL,
            p_details    => 'GPA updated from '
                            || TO_CHAR(NVL(p_old_gpa, 0), 'FM0.00')
                            || ' to '
                            || TO_CHAR(p_new_gpa, 'FM0.00')
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    -- -------------------------------------------------------------------------
    -- Routine: print_session_summary (PUBLIC)
    -- Purpose: Prints current session start time and in-memory activity counters
    -- Params : None
    -- Rules  : Session state reporting without DB writes
    -- -------------------------------------------------------------------------
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Registrar Session Summary ===');
        DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS TZR'));
        DBMS_OUTPUT.PUT_LINE('Current semester: ' || NVL(g_current_semester, 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_count);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_count);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved_count);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rej_count);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates_count);
    END print_session_summary;

    -- -------------------------------------------------------------------------
    -- Routine: reset_session (PUBLIC)
    -- Purpose: Resets all in-memory session activity counters back to zero
    -- Params : None
    -- Rules  : Session state reset without DB writes
    -- -------------------------------------------------------------------------
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_count     := 0;
        g_rejected_count     := 0;
        g_scores_saved_count := 0;
        g_scores_rej_count   := 0;
        g_gpa_updates_count  := 0;
    END reset_session;

-- -----------------------------------------------------------------------------
-- Initialization Section (runs once when package state is first instantiated)
-- -----------------------------------------------------------------------------
BEGIN
    g_session_start := SYSTIMESTAMP;

    BEGIN
        SELECT semester
          INTO g_current_semester
          FROM courses
         WHERE semester IS NOT NULL
           AND ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_current_semester := 'Unknown';
    END;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/

-- -----------------------------------------------------------------------------
-- Phase 3 Verification Queries
-- -----------------------------------------------------------------------------

-- 1. Confirm specification and body are VALID with zero compilation errors
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG'
 ORDER BY object_type;

SELECT line,
       position,
       text
  FROM user_errors
 WHERE name = 'REGISTRAR_PKG'
 ORDER BY line, position;

-- 2. Trigger initialization & print session summary (then reset)
BEGIN
    registrar_pkg.print_session_summary;
    registrar_pkg.reset_session;
END;
/