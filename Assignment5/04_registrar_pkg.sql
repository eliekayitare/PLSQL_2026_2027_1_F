-- ============================================================
-- PACKAGE: registrar_pkg
-- Purpose: Core transactional enrollment, scoring, GPA updates,
--          and session-level activity tracking (Rules R1 - R9)
-- Public : enroll_student (2 overloaded versions: by ID and by code),
--          record_score,
--          recalculate_gpa,
--          print_session_summary,
--          reset_session
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================

CREATE OR REPLACE PACKAGE registrar_pkg AS

    -- Overloaded Version 1: Enroll student by course_id
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    );

    -- Overloaded Version 2: Enroll student by course_code (e.g., 'CS202')
    PROCEDURE enroll_student(
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    );

    -- Validates, rounds, saves score and letter grade
    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    );

    -- Recalculates and updates student cumulative GPA
    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    );

    -- Prints current session counters and session start timestamp
    PROCEDURE print_session_summary;

    -- Resets all session counters back to zero
    PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- ------------------------------------------------------------
    -- Private Package State Variables (Persist across session calls)
    -- ------------------------------------------------------------
    g_session_start      TIMESTAMP WITH TIME ZONE;
    g_current_semester   courses.semester%TYPE;
    g_enrolled_cnt       NUMBER := 0;
    g_rejected_cnt       NUMBER := 0;
    g_scores_saved_cnt   NUMBER := 0;
    g_scores_rej_cnt     NUMBER := 0;
    g_gpa_updated_cnt    NUMBER := 0;

    -- ============================================================
    -- PRIVATE PROCEDURE: log_action
    -- Purpose: Writes an audit record to REGISTRAR_LOG
    -- Params : p_action, p_student_id, p_course_id, p_details
    -- Rules  : R8
    -- ============================================================
    PROCEDURE log_action(
        p_action     IN registrar_log.action%TYPE,
        p_student_id IN registrar_log.student_id%TYPE,
        p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
        p_details    IN registrar_log.details%TYPE DEFAULT NULL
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
            p_details,
            USER,
            SYSDATE
        );
    END log_action;

    -- ============================================================
    -- PRIVATE FUNCTION: can_enroll
    -- Purpose: Evaluates enrollment eligibility rules in strict order
    -- Params : p_student_id, p_course_id
    -- Returns: 'OK' or first failing rule string
    -- Rules  : R1, R2, R3, R4
    -- ============================================================
    FUNCTION can_enroll(
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE
    ) RETURN VARCHAR2 IS
        v_status       students.status%TYPE;
        v_gpa          students.gpa%TYPE;
        v_course_code  courses.course_code%TYPE;
        v_dup_count    NUMBER;
        v_seats        NUMBER;
    BEGIN
        -- 1. Student existence check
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
        IF v_status != reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 3. Course existence check
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. Rule R2: Duplicate enrollment check
        SELECT COUNT(*)
        INTO v_dup_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_dup_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Rule R3: Capacity check using reg_util_pkg.seats_left
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. Rule R4: 500-level course GPA check
        IF REGEXP_LIKE(v_course_code, '[A-Za-z]+5[0-9]{2}') THEN
            IF v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_min_gpa_500 THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- ============================================================
    -- PUBLIC PROCEDURE: enroll_student (Version 1 - By Course ID)
    -- Purpose: Validates and registers a student into a course
    -- Params : p_student_id IN, p_course_id IN, p_message OUT
    -- Rules  : R1 - R4, R8, R9
    -- ============================================================
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_check       VARCHAR2(50);
        v_stud_name   VARCHAR2(101);
        v_course_code courses.course_code%TYPE;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check = 'OK' THEN
            INSERT INTO enrollments (
                enrollment_id,
                student_id,
                course_id,
                enrollment_date,
                grade,
                score,
                status
            ) VALUES (
                enrollment_seq.NEXTVAL,
                p_student_id,
                p_course_id,
                TRUNC(SYSDATE),
                NULL,
                NULL,
                reg_constants_pkg.c_status_active
            );

            v_stud_name := reg_util_pkg.student_name(p_student_id);

            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;

            log_action(
                p_action     => reg_constants_pkg.c_log_enroll,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => 'Enrolled ' || v_stud_name || ' in ' || v_course_code || ' (' || g_current_semester || ')'
            );

            g_enrolled_cnt := g_enrolled_cnt + 1;
            p_message := 'Enrolled: ' || v_stud_name || ' in ' || v_course_code || ' (' || g_current_semester || ')';
        ELSE
            log_action(
                p_action     => reg_constants_pkg.c_log_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => v_check
            );

            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: ' || v_check;
        END IF;
    END enroll_student;

    -- ============================================================
    -- PUBLIC PROCEDURE: enroll_student (Version 2 - By Course Code)
    -- Purpose: Looks up course_id by code and delegates to ID version
    -- Params : p_student_id IN, p_course_code IN, p_message OUT
    -- Rules  : R1 - R4, R8, R9
    -- ============================================================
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

        -- Delegate to ID version so enrollment logic exists only once
        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            log_action(
                p_action     => reg_constants_pkg.c_log_enroll_rejected,
                p_student_id => p_student_id,
                p_course_id  => NULL,
                p_details    => 'COURSE NOT FOUND (' || p_course_code || ')'
            );
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: COURSE NOT FOUND';
    END enroll_student;

    -- ============================================================
    -- PUBLIC PROCEDURE: record_score
    -- Purpose: Validates, rounds, updates score & grade, and logs
    -- Params : p_enrollment_id IN, p_score IN, p_message OUT
    -- Rules  : R5, R6, R8, R9
    -- ============================================================
    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    ) IS
        v_rounded    NUMBER;
        v_grade      VARCHAR2(2);
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
    BEGIN
        -- Validate score bounds using constants (Rule R5)
        IF p_score IS NULL OR p_score < reg_constants_pkg.c_min_score OR p_score > reg_constants_pkg.c_max_score THEN
            BEGIN
                SELECT student_id, course_id
                INTO v_student_id, v_course_id
                FROM enrollments
                WHERE enrollment_id = p_enrollment_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_student_id := NULL;
                    v_course_id  := NULL;
            END;

            log_action(
                p_action     => reg_constants_pkg.c_log_score_rejected,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => 'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
            );

            g_scores_rej_cnt := g_scores_rej_cnt + 1;
            p_message := 'Rejected, score unchanged';
            RETURN;
        END IF;

        -- Round score and compute letter grade via reg_util_pkg
        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        BEGIN
            SELECT student_id, course_id, score
            INTO v_student_id, v_course_id, v_old_score
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(
                    p_action     => reg_constants_pkg.c_log_score_rejected,
                    p_student_id => NULL,
                    p_course_id  => NULL,
                    p_details    => 'Enrollment not found: ' || p_enrollment_id
                );
                g_scores_rej_cnt := g_scores_rej_cnt + 1;
                p_message := 'Rejected, enrollment not found';
                RETURN;
        END;

        UPDATE enrollments
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        IF SQL%ROWCOUNT > 0 THEN
            log_action(
                p_action     => reg_constants_pkg.c_log_score,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => 'Score updated from ' || NVL(TO_CHAR(v_old_score), 'NULL') || 
                                ' to ' || TO_CHAR(v_rounded) || ' (' || v_grade || ')'
            );

            g_scores_saved_cnt := g_scores_saved_cnt + 1;
            p_message := 'Score saved: ' || TO_CHAR(v_rounded) || ' (' || v_grade || ')';
        ELSE
            g_scores_rej_cnt := g_scores_rej_cnt + 1;
            p_message := 'Rejected, enrollment not found';
        END IF;
    END record_score;

    -- ============================================================
    -- PUBLIC PROCEDURE: recalculate_gpa
    -- Purpose: Recomputes student GPA from graded scores using R7
    -- Params : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
    -- Rules  : R7, R8, R9
    -- ============================================================
    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    ) IS
        v_avg_score NUMBER;
        v_calc_gpa  NUMBER(3, 2);
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT ROUND(AVG(score), 2)
        INTO v_avg_score
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        IF v_avg_score IS NOT NULL THEN
            v_calc_gpa := LEAST(
                ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2),
                reg_constants_pkg.c_max_gpa
            );
            p_new_gpa := v_calc_gpa;

            IF p_old_gpa IS NULL OR p_new_gpa != p_old_gpa THEN
                UPDATE students
                SET gpa = p_new_gpa
                WHERE student_id = p_student_id;

                log_action(
                    p_action     => reg_constants_pkg.c_log_gpa_update,
                    p_student_id => p_student_id,
                    p_course_id  => NULL,
                    p_details    => 'GPA updated from ' || NVL(TO_CHAR(p_old_gpa, 'FM990.00'), 'NULL') ||
                                    ' to ' || TO_CHAR(p_new_gpa, 'FM990.00')
                );

                g_gpa_updated_cnt := g_gpa_updated_cnt + 1;
            END IF;
        ELSE
            p_new_gpa := p_old_gpa;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    -- ============================================================
    -- PUBLIC PROCEDURE: print_session_summary
    -- Purpose: Displays session start time and activity counters
    -- Params : None
    -- Rules  : None
    -- ============================================================
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('==================================================');
        DBMS_OUTPUT.PUT_LINE('REGISTRAR SESSION SUMMARY');
        DBMS_OUTPUT.PUT_LINE('Session Started : ' || TO_CHAR(g_session_start, 'DD-MON-YYYY HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Active Semester : ' || g_current_semester);
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_cnt);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rej_cnt);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updated_cnt);
        DBMS_OUTPUT.PUT_LINE('==================================================');
    END print_session_summary;

    -- ============================================================
    -- PUBLIC PROCEDURE: reset_session
    -- Purpose: Resets all private session state counters to zero
    -- Params : None
    -- Rules  : None
    -- ============================================================
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_cnt     := 0;
        g_rejected_cnt     := 0;
        g_scores_saved_cnt := 0;
        g_scores_rej_cnt   := 0;
        g_gpa_updated_cnt  := 0;
    END reset_session;

-- ============================================================
-- PACKAGE INITIALIZATION SECTION
-- Runs automatically once per database session on first reference
-- ============================================================
BEGIN
    g_session_start := SYSTIMESTAMP;

    SELECT semester
    INTO g_current_semester
    FROM courses
    WHERE ROWNUM = 1;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;