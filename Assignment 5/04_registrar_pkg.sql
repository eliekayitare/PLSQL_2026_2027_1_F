/*
PACKAGE: registrar_pkg
Purpose: Enrollment, score recording, GPA updates, and session state
         tracking with private validation/logging and initialization (R1-R9).
Public : enroll_student (2 versions), record_score, recalculate_gpa,
         print_session_summary, reset_session
Author : Umwali Karima Belyse  ID: 28963
*/
CREATE OR REPLACE PACKAGE registrar_pkg AS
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
        p_new_gpa    OUT NUMBER
    );

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS
    g_enrolled_cnt     NUMBER := 0;
    g_rejected_cnt     NUMBER := 0;
    g_scores_saved_cnt NUMBER := 0;
    g_scores_rej_cnt   NUMBER := 0;
    g_gpa_updated_cnt  NUMBER := 0;
    g_session_start    TIMESTAMP WITH TIME ZONE;
    g_current_semester VARCHAR2(50);

    -- Purpose: Insert an audit row into REGISTRAR_LOG without committing.
    -- Params : p_action, p_student_id, p_course_id, p_details
    -- Rules  : R8, R9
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

    -- Purpose: Check eligibility and return 'OK' or first failing rule.
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER)
    -- Rules  : R1, R2, R3, R4
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2 IS
        v_stu_status  students.status%TYPE;
        v_stu_gpa     students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_seats_left  NUMBER;
        v_dup_cnt     NUMBER := 0;
        v_level_num   NUMBER := 0;
        v_digits      VARCHAR2(20);
    BEGIN
        BEGIN
            SELECT status, NVL(gpa, 0)
            INTO v_stu_status, v_stu_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF v_stu_status IS NULL OR v_stu_status <> reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        SELECT COUNT(*)
        INTO v_dup_cnt
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id  = p_course_id;

        IF v_dup_cnt > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        v_seats_left := reg_util_pkg.seats_left(p_course_id);
        IF v_seats_left IS NULL OR v_seats_left <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        v_digits := REGEXP_SUBSTR(v_course_code, '[0-9]+');
        IF v_digits IS NOT NULL THEN
            v_level_num := TO_NUMBER(v_digits);
            IF v_level_num >= reg_constants_pkg.c_level_500_min
               AND v_stu_gpa < reg_constants_pkg.c_min_gpa_500 THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Purpose: Enroll student by course_id and log result.
    -- Params : p_student_id (IN), p_course_id (IN), p_message (OUT)
    -- Rules  : R1-R4, R8, R9
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_check       VARCHAR2(50);
        v_course_code courses.course_code%TYPE;
        v_stu_name    VARCHAR2(200);
        v_new_id      NUMBER;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check <> 'OK' THEN
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: ' || v_check;
            log_action(
                p_action     => reg_constants_pkg.c_act_enroll_rej,
                p_student_id => p_student_id,
                p_course_id  => p_course_id,
                p_details    => p_message
            );
            RETURN;
        END IF;

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_id
        FROM enrollments;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            status
        ) VALUES (
            v_new_id,
            p_student_id,
            p_course_id,
            reg_constants_pkg.c_status_active
        );

        v_stu_name := reg_util_pkg.student_name(p_student_id);
        p_message := 'Enrolled: ' || v_stu_name || ' in ' || v_course_code
                     || ' (' || g_current_semester || ')';
        g_enrolled_cnt := g_enrolled_cnt + 1;

        log_action(
            p_action     => reg_constants_pkg.c_act_enroll,
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => p_message
        );
    END enroll_student;

    -- Purpose: Enroll student by course_code via ID overload.
    -- Params : p_student_id (IN), p_course_code (IN), p_message (OUT)
    -- Rules  : R1-R4, R8, R9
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
        WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));

        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: COURSE NOT FOUND';
            log_action(
                p_action     => reg_constants_pkg.c_act_enroll_rej,
                p_student_id => p_student_id,
                p_course_id  => NULL,
                p_details    => p_message || ' (' || p_course_code || ')'
            );
    END enroll_student;

    -- Purpose: Validate, round, and save enrollment score.
    -- Params : p_enrollment_id (IN), p_score (IN), p_message (OUT)
    -- Rules  : R5, R6, R8, R9
    PROCEDURE record_score(
        p_enrollment_id IN  NUMBER,
        p_score         IN  NUMBER,
        p_message       OUT VARCHAR2
    ) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_rounded    NUMBER;
        v_grade      VARCHAR2(5);
    BEGIN
        BEGIN
            SELECT student_id, course_id
            INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                g_scores_rej_cnt := g_scores_rej_cnt + 1;
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                log_action(
                    p_action     => reg_constants_pkg.c_act_score_rej,
                    p_student_id => NULL,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (ID ' || p_enrollment_id || ')'
                );
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            g_scores_rej_cnt := g_scores_rej_cnt + 1;
            p_message := 'Rejected: INVALID SCORE';
            log_action(
                p_action     => reg_constants_pkg.c_act_score_rej,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => p_message || ' (' || NVL(TO_CHAR(p_score), 'NULL') || ')'
            );
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        g_scores_saved_cnt := g_scores_saved_cnt + 1;
        p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0')
                     || ' (' || v_grade || ')';

        log_action(
            p_action     => reg_constants_pkg.c_act_score,
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => p_message
        );
    END record_score;

    -- Purpose: Recalculate GPA from graded scores when at least one exists.
    -- Params : p_student_id (IN), p_old_gpa (OUT), p_new_gpa (OUT)
    -- Rules  : R7, R8, R9
    PROCEDURE recalculate_gpa(
        p_student_id IN  NUMBER,
        p_old_gpa    OUT NUMBER,
        p_new_gpa    OUT NUMBER
    ) IS
        v_avg_score  NUMBER;
        v_graded_cnt NUMBER;
        v_raw_gpa    NUMBER;
    BEGIN
        SELECT NVL(gpa, 0)
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT COUNT(score), AVG(score)
        INTO v_graded_cnt, v_avg_score
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        IF v_graded_cnt = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        v_raw_gpa := ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2);
        p_new_gpa := LEAST(v_raw_gpa, reg_constants_pkg.c_gpa_max);

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        g_gpa_updated_cnt := g_gpa_updated_cnt + 1;

        log_action(
            p_action     => reg_constants_pkg.c_act_gpa_update,
            p_student_id => p_student_id,
            p_course_id  => NULL,
            p_details    => 'GPA ' || TO_CHAR(p_old_gpa, 'FM990.00')
                            || ' -> ' || TO_CHAR(p_new_gpa, 'FM990.00')
        );
    END recalculate_gpa;

    -- Purpose: Print session counters and session start time.
    -- Params : None
    -- Rules  : Session state
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Registrar Session Summary ===');
        DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS TZR'));
        DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_current_semester);
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_cnt);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rej_cnt);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updated_cnt);
    END print_session_summary;

    -- Purpose: Reset all session counters to zero.
    -- Params : None
    -- Rules  : Session state
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_cnt     := 0;
        g_rejected_cnt     := 0;
        g_scores_saved_cnt := 0;
        g_scores_rej_cnt   := 0;
        g_gpa_updated_cnt  := 0;
    END reset_session;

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
            g_current_semester := 'Unknown Semester';
    END;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/