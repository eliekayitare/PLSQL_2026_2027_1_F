SET SERVEROUTPUT ON;

-- ============================================================================
-- PACKAGE: registrar_pkg
-- Purpose: Enrollment, scores and GPA (R1-R9)
-- Public : enroll_student (2 versions), record_score,
--          recalculate_gpa, print_session_summary,
--          reset_session
-- Author : IRIBAGIZA Benitha Laura | ID: 29594
-- ============================================================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    );

    PROCEDURE enroll_student(
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    );

    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    );

    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER,
        p_message    OUT VARCHAR2
    );

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS
    -- Session state variables (in-memory per session; no extra DB writes)
    g_session_start     TIMESTAMP;
    g_current_semester  VARCHAR2(30);
    g_enrolled_count    NUMBER := 0;
    g_rejected_count    NUMBER := 0;
    g_scores_saved      NUMBER := 0;
    g_scores_rejected   NUMBER := 0;
    g_gpa_updates       NUMBER := 0;

    -- ========================================================================
    -- Routine: can_enroll (private helper)
    -- Purpose: Validate whether a student can enroll in a course and return
    --          'OK' or the first failing rule code in strict order.
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER)
    -- Rules  : R1, R2, R3, R4 (order: STUDENT NOT FOUND, STUDENT NOT ACTIVE,
    --          COURSE NOT FOUND, ALREADY ENROLLED, COURSE FULL, GPA TOO LOW)
    -- ========================================================================
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2 IS
        v_status      students.status%TYPE;
        v_gpa         students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_dup_count   NUMBER;
        v_seats_left  NUMBER;
    BEGIN
        -- 1. Check student existence
        BEGIN
            SELECT status, gpa
              INTO v_status, v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- 2. Rule R1: Student must be Active
        IF v_status <> reg_constants_pkg.c_status_active THEN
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

        -- 4. Rule R2: No duplicate enrollment in the same course
        SELECT COUNT(*)
          INTO v_dup_count
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id  = p_course_id;

        IF v_dup_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Rule R3: Active enrollments must not exceed max_students
        v_seats_left := reg_util_pkg.seats_left(p_course_id);
        IF v_seats_left IS NULL OR v_seats_left <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. Rule R4: 500-level courses require GPA >= c_level500_min_gpa (3.0)
        IF v_course_code LIKE reg_constants_pkg.c_level500_pattern
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_level500_min_gpa THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- ========================================================================
    -- Routine: log_action (private helper)
    -- Purpose: Insert one audit row into REGISTRAR_LOG without committing.
    -- Params : p_action (IN VARCHAR2), p_student_id (IN NUMBER),
    --          p_course_id (IN NUMBER), p_details (IN VARCHAR2)
    -- Rules  : R8, R9 (logs to REGISTRAR_LOG; no COMMIT/ROLLBACK)
    -- ========================================================================
    PROCEDURE log_action(
        p_action     IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_details    IN VARCHAR2
    ) IS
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
            SUBSTR(p_details, 1, 400),
            USER,
            SYSDATE
        );
    END log_action;

    -- ========================================================================
    -- Routine: enroll_student (public overload 1 - by course_id)
    -- Purpose: Enroll a student by course ID after validating business rules
    --          and log the outcome to REGISTRAR_LOG.
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER),
    --          p_message (OUT VARCHAR2)
    -- Rules  : R1, R2, R3, R4, R8, R9
    -- ========================================================================
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_check       VARCHAR2(50);
        v_stu_name    VARCHAR2(200);
        v_course_code courses.course_code%TYPE;
        v_semester    courses.semester%TYPE;
        v_new_enr_id  NUMBER;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check <> 'OK' THEN
            p_message := 'Rejected: ' || v_check;
            g_rejected_count := g_rejected_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_log_enroll_rejected,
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

        v_stu_name := reg_util_pkg.student_name(p_student_id);

        SELECT NVL(MAX(enrollment_id), 0) + 1
          INTO v_new_enr_id
          FROM enrollments;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        ) VALUES (
            v_new_enr_id,
            p_student_id,
            p_course_id,
            SYSDATE,
            reg_constants_pkg.c_status_active
        );

        p_message := 'Enrolled: ' || v_stu_name || ' in ' || v_course_code || ' (' || v_semester || ')';
        g_enrolled_count := g_enrolled_count + 1;

        log_action(
            p_action     => reg_constants_pkg.c_log_enroll,
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => p_message || ' [Enrollment ID: ' || v_new_enr_id || ']'
        );
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            p_message := 'Rejected: ALREADY ENROLLED';
            g_rejected_count := g_rejected_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_log_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => p_message
            );
        WHEN OTHERS THEN
            p_message := 'Rejected: ' || SQLERRM;
            g_rejected_count := g_rejected_count + 1;
            log_action(
                p_action     => reg_constants_pkg.c_log_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => p_message
            );
    END enroll_student;

    -- ========================================================================
    -- Routine: enroll_student (public overload 2 - by course_code)
    -- Purpose: Resolve course_id from course_code and delegate to
    --          enroll_student(NUMBER, NUMBER, VARCHAR2) so enrollment logic
    --          exists only once.
    -- Params : p_student_id (IN NUMBER), p_course_code (IN VARCHAR2),
    --          p_message (OUT VARCHAR2)
    -- Rules  : R1, R2, R3, R4, R8, R9
    -- ========================================================================
    PROCEDURE enroll_student(
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    ) IS
        v_course_id NUMBER;
    BEGIN
        BEGIN
            SELECT course_id
              INTO v_course_id
              FROM courses
             WHERE course_code = p_course_code;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                g_rejected_count := g_rejected_count + 1;
                log_action(
                    p_action     => reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id => p_student_id,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (course_code=' || NVL(p_course_code, 'NULL') || ')'
                );
                RETURN;
        END;

        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    END enroll_student;

    -- ========================================================================
    -- Routine: record_score
    -- Purpose: Validate score range, round to nearest 0.5, compute letter
    --          grade, update enrollment row, and log outcome.
    -- Params : p_enrollment_id (IN NUMBER), p_score (IN NUMBER),
    --          p_message (OUT VARCHAR2)
    -- Rules  : R5, R6, R8, R9
    -- ========================================================================
    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    ) IS
        v_student_id  enrollments.student_id%TYPE;
        v_course_id   enrollments.course_id%TYPE;
        v_rounded_val NUMBER;
        v_grade       VARCHAR2(2);
    BEGIN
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
                    p_action     => reg_constants_pkg.c_log_score_rejected,
                    p_student_id => NULL,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (enrollment_id=' || NVL(TO_CHAR(p_enrollment_id), 'NULL') || ')'
                );
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            p_message := 'Rejected: SCORE OUT OF RANGE';
            g_scores_rejected := g_scores_rejected + 1;
            log_action(
                p_action     => reg_constants_pkg.c_log_score_rejected,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => p_message || ' (enrollment_id=' || p_enrollment_id
                                || ', score=' || NVL(TO_CHAR(p_score), 'NULL') || ')'
            );
            RETURN;
        END IF;

        v_rounded_val := reg_util_pkg.round_score(p_score);
        v_grade       := reg_util_pkg.letter_grade(v_rounded_val);

        UPDATE enrollments
           SET score = v_rounded_val,
               grade = v_grade
         WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || TO_CHAR(v_rounded_val, 'FM990.0') || ' (' || v_grade || ')';
        -- Note: if v_rounded_val is an integer like 80.0 vs 87.5, format cleanly without trailing zero issues:
        IF v_rounded_val = TRUNC(v_rounded_val) THEN
            p_message := 'Score saved: ' || TO_CHAR(v_rounded_val) || ' (' || v_grade || ')';
        ELSE
            p_message := 'Score saved: ' || TO_CHAR(v_rounded_val) || ' (' || v_grade || ')';
        END IF;

        g_scores_saved := g_scores_saved + 1;
        log_action(
            p_action     => reg_constants_pkg.c_log_score,
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => p_message || ' [Enrollment ID: ' || p_enrollment_id || ']'
        );
    END record_score;

    -- ========================================================================
    -- Routine: recalculate_gpa
    -- Purpose: Recalculate student GPA from graded enrollments (average / 25,
    --          capped at 4.00) when at least one graded score exists, update
    --          STUDENTS.gpa, and log the GPA change.
    -- Params : p_student_id (IN NUMBER), p_old_gpa (OUT NUMBER),
    --          p_new_gpa (OUT NUMBER), p_message (OUT VARCHAR2)
    -- Rules  : R7, R8, R9
    -- ========================================================================
    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_graded_count NUMBER;
        v_avg_score    NUMBER;
        v_raw_gpa      NUMBER;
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
                p_message := 'Rejected: STUDENT NOT FOUND';
                RETURN;
        END;

        SELECT COUNT(*), AVG(score)
          INTO v_graded_count, v_avg_score
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        IF v_graded_count = 0 OR v_avg_score IS NULL THEN
            p_new_gpa := p_old_gpa;
            p_message := 'No graded courses; GPA unchanged (' || TO_CHAR(NVL(p_old_gpa, 0), '0.00') || ')';
            RETURN;
        END IF;

        v_raw_gpa := ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2);
        p_new_gpa := LEAST(v_raw_gpa, reg_constants_pkg.c_gpa_max);

        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        g_gpa_updates := g_gpa_updates + 1;
        p_message := 'GPA updated: ' || TO_CHAR(NVL(p_old_gpa, 0), '0.00')
                     || ' -> ' || TO_CHAR(p_new_gpa, '0.00');

        log_action(
            p_action     => reg_constants_pkg.c_log_gpa_update,
            p_student_id => p_student_id,
            p_course_id  => NULL,
            p_details    => p_message || ' (graded_courses=' || v_graded_count || ')'
        );
    END recalculate_gpa;

    -- ========================================================================
    -- Routine: print_session_summary
    -- Purpose: Print session start timestamp and all in-memory session
    --          activity counters.
    -- Params : None
    -- Rules  : R9 (in-memory counters only; no DB writes)
    -- ========================================================================
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== REGISTRAR SESSION SUMMARY ===');
        DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS.FF2'));
        DBMS_OUTPUT.PUT_LINE('Active semester : ' || NVL(g_current_semester, 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_count);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_count);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
        DBMS_OUTPUT.PUT_LINE('=================================');
    END print_session_summary;

    -- ========================================================================
    -- Routine: reset_session
    -- Purpose: Reset all session counters back to zero.
    -- Params : None
    -- Rules  : R9 (in-memory state reset only)
    -- ========================================================================
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_count  := 0;
        g_rejected_count  := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
        DBMS_OUTPUT.PUT_LINE('Session counters reset to 0.');
    END reset_session;

-- ============================================================================
-- Initialization Block: Runs once when registrar_pkg is first loaded in a
-- session; records start timestamp, loads current semester from COURSES, and
-- prints confirmation message.
-- ============================================================================
BEGIN
    g_session_start := SYSTIMESTAMP;

    BEGIN
        SELECT semester
          INTO g_current_semester
          FROM (
              SELECT semester
                FROM courses
               WHERE semester IS NOT NULL
               ORDER BY course_id DESC
          )
         WHERE ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_current_semester := 'Current Semester';
    END;

    g_enrolled_count  := 0;
    g_rejected_count  := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/

SET SERVEROUTPUT ON;

-- First call in this session: triggers initialization block if not already loaded
BEGIN
    registrar_pkg.print_session_summary;
END;
/

-- Second call in the SAME session: initialization block should NOT re-run;
-- counters increment and stay in session memory.
DECLARE
    v_msg     VARCHAR2(400);
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    -- 1. Enroll by course_id (student 1010 in course 103)
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('Test 1 (enroll by ID): ' || v_msg);

    -- 2. Enroll by course_code (duplicate rejection test: student 1001 in CS101)
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('Test 2 (enroll by code - dup): ' || v_msg);

    -- 3. Record a valid score (round_score + letter_grade) and an invalid score
    registrar_pkg.record_score(1, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('Test 3 (valid score): ' || v_msg);

    registrar_pkg.record_score(1, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('Test 4 (invalid score): ' || v_msg);

    -- 4. Recalculate GPA for student 1010
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa, v_msg);
    DBMS_OUTPUT.PUT_LINE('Test 5 (recalculate GPA): ' || v_msg);

    -- 5. Print updated session summary
    registrar_pkg.print_session_summary;

    -- 6. Reset session counters and verify they return to 0
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/

-- Undo test DML changes (since packages do not COMMIT or ROLLBACK)
ROLLBACK;

DECLARE
    v_res VARCHAR2(100);
BEGIN
    v_res := registrar_pkg.can_enroll(1010, 103);
    DBMS_OUTPUT.PUT_LINE(v_res);
END;
/