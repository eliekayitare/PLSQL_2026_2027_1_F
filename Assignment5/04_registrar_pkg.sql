-- =============================================================================
-- PACKAGE : registrar_pkg
-- Purpose : Enrollment, score recording, GPA calculation, and session state (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary, reset_session
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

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

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- Private package state variables
    g_session_start      TIMESTAMP WITH TIME ZONE;
    g_current_semester   COURSES.semester%TYPE;
    g_enrolled_cnt       NUMBER := 0;
    g_rejected_cnt       NUMBER := 0;
    g_scores_saved_cnt   NUMBER := 0;
    g_scores_rej_cnt     NUMBER := 0;
    g_gpa_updated_cnt    NUMBER := 0;

    -- Purpose : Private audit log writer inserting into REGISTRAR_LOG
    -- Params  : p_action IN, p_student_id IN, p_course_id IN, p_details IN
    -- Rules   : R8, R9
    PROCEDURE log_action (
        p_action     IN REGISTRAR_LOG.action%TYPE,
        p_student_id IN REGISTRAR_LOG.student_id%TYPE DEFAULT NULL,
        p_course_id  IN REGISTRAR_LOG.course_id%TYPE  DEFAULT NULL,
        p_details    IN REGISTRAR_LOG.details%TYPE    DEFAULT NULL
    ) IS
    BEGIN
        INSERT INTO REGISTRAR_LOG (
            log_id, action, student_id, course_id, details, logged_by, logged_at
        ) VALUES (
            REGISTRAR_LOG_SEQ.NEXTVAL, p_action, p_student_id, p_course_id, p_details, USER, SYSDATE
        );
    END log_action;

    -- Purpose : Private eligibility validator enforcing R1-R4 in exact order
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Rules   : R1, R2, R3, R4
    FUNCTION can_enroll (
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2 IS
        v_status      STUDENTS.status%TYPE;
        v_gpa         STUDENTS.gpa%TYPE;
        v_course_code COURSES.course_code%TYPE;
        v_dup_cnt     NUMBER;
        v_seats       NUMBER;
    BEGIN
        -- 1. Student existence & Active status (R1)
        BEGIN
            SELECT status, gpa
            INTO v_status, v_gpa
            FROM STUDENTS
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF v_status <> reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 2. Course existence
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM COURSES
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 3. Duplicate enrollment check (R2)
        SELECT COUNT(*)
        INTO v_dup_cnt
        FROM ENROLLMENTS
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_dup_cnt > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 4. Seat capacity check (R3)
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 5. 500-level course GPA threshold check (R4)
        IF REGEXP_LIKE(v_course_code, '5[0-9]{2}$') THEN
            IF v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_min_gpa_500 THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Purpose : Enrolls a student by course_id after validating business rules
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER, p_message OUT VARCHAR2
    -- Rules   : R1, R2, R3, R4, R8, R9
    PROCEDURE enroll_student (
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_check        VARCHAR2(50);
        v_student_name VARCHAR2(101);
        v_course_code  COURSES.course_code%TYPE;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check = 'OK' THEN
            INSERT INTO ENROLLMENTS (
                enrollment_id, student_id, course_id, enrollment_date, status, grade, score
            ) VALUES (
                enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE,
                reg_constants_pkg.c_status_active, NULL, NULL
            );

            v_student_name := reg_util_pkg.student_name(p_student_id);

            SELECT course_code
            INTO v_course_code
            FROM COURSES
            WHERE course_id = p_course_id;

            log_action(
                reg_constants_pkg.c_log_enroll,
                p_student_id,
                p_course_id,
                'Enrolled in ' || v_course_code || ' (' || g_current_semester || ')'
            );

            g_enrolled_cnt := g_enrolled_cnt + 1;
            p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code || ' (' || g_current_semester || ')';
        ELSE
            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                v_check
            );

            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: ' || v_check;
        END IF;
    END enroll_student;

    -- Purpose : Overloaded enroll_student resolving course_code to course_id
    -- Params  : p_student_id IN NUMBER, p_course_code IN VARCHAR2, p_message OUT VARCHAR2
    -- Rules   : R1-R4, R8, R9
    PROCEDURE enroll_student (
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    ) IS
        v_course_id COURSES.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM COURSES
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        enroll_student(p_student_id, v_course_id, p_message);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                NULL,
                'COURSE NOT FOUND: ' || p_course_code
            );
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: COURSE NOT FOUND';
    END enroll_student;

    -- Purpose : Validates, rounds, and saves an enrollment score and letter grade
    -- Params  : p_enrollment_id IN NUMBER, p_score IN NUMBER, p_message OUT VARCHAR2
    -- Rules   : R5, R6, R8, R9
    PROCEDURE record_score (
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    ) IS
        v_old_score  ENROLLMENTS.score%TYPE;
        v_student_id ENROLLMENTS.student_id%TYPE;
        v_course_id  ENROLLMENTS.course_id%TYPE;
        v_rounded    NUMBER;
        v_grade      VARCHAR2(2);
    BEGIN
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN

            BEGIN
                SELECT student_id, course_id
                INTO v_student_id, v_course_id
                FROM ENROLLMENTS
                WHERE enrollment_id = p_enrollment_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_student_id := NULL;
                    v_course_id  := NULL;
            END;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                v_student_id,
                v_course_id,
                'Score out of range: ' || NVL(TO_CHAR(p_score), 'NULL')
            );

            g_scores_rej_cnt := g_scores_rej_cnt + 1;
            p_message := 'Rejected, score unchanged';
            RETURN;
        END IF;

        BEGIN
            SELECT score, student_id, course_id
            INTO v_old_score, v_student_id, v_course_id
            FROM ENROLLMENTS
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(
                    reg_constants_pkg.c_log_score_rejected,
                    NULL,
                    NULL,
                    'Enrollment ID not found: ' || p_enrollment_id
                );
                g_scores_rej_cnt := g_scores_rej_cnt + 1;
                p_message := 'Rejected, enrollment not found';
                RETURN;
        END;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        UPDATE ENROLLMENTS
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id,
            v_course_id,
            'Old: ' || NVL(TO_CHAR(v_old_score), 'NULL') || ' -> New: ' || v_rounded
        );

        g_scores_saved_cnt := g_scores_saved_cnt + 1;
        p_message := 'Score saved: ' || v_rounded || ' (' || v_grade || ')';
    END record_score;

    -- Purpose : Recalculates student GPA from graded courses (Rule R7)
    -- Params  : p_student_id IN NUMBER, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER
    -- Rules   : R7, R8, R9
    PROCEDURE recalculate_gpa (
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    ) IS
        v_avg_score NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM STUDENTS
        WHERE student_id = p_student_id;

        SELECT ROUND(AVG(score), 2)
        INTO v_avg_score
        FROM ENROLLMENTS
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        IF v_avg_score IS NULL THEN
            p_new_gpa := p_old_gpa;
        ELSE
            p_new_gpa := ROUND(
                LEAST(reg_constants_pkg.c_gpa_max, v_avg_score / reg_constants_pkg.c_gpa_divisor),
                2
            );

            IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
                UPDATE STUDENTS
                SET gpa = p_new_gpa
                WHERE student_id = p_student_id;

                log_action(
                    reg_constants_pkg.c_log_gpa_update,
                    p_student_id,
                    NULL,
                    'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') || ' -> New GPA: ' || p_new_gpa
                );

                g_gpa_updated_cnt := g_gpa_updated_cnt + 1;
            END IF;
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    -- Purpose : Prints current session start timestamp and operation counters
    -- Params  : None
    -- Rules   : Session state reporting
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('SESSION SUMMARY (Started: ' ||
            TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS TZH:TZM') || ')');
        DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_current_semester);
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_cnt);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rej_cnt);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updated_cnt);
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END print_session_summary;

    -- Purpose : Resets all session counters back to zero
    -- Params  : None
    -- Rules   : Session state reset
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_cnt     := 0;
        g_rejected_cnt     := 0;
        g_scores_saved_cnt := 0;
        g_scores_rej_cnt   := 0;
        g_gpa_updated_cnt  := 0;
    END reset_session;

-- Package Initialization Block (executes once per session upon first reference)
BEGIN
    g_session_start := SYSTIMESTAMP;

    SELECT MAX(semester)
    INTO g_current_semester
    FROM COURSES;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || NVL(g_current_semester, 'UNKNOWN SEMESTER'));
END registrar_pkg;
/

-- Demonstration of Package Initialization (Run once, then call again in same session)
SET SERVEROUTPUT ON;
BEGIN
    registrar_pkg.print_session_summary;
    registrar_pkg.print_session_summary;
END;
/