/*
PACKAGE: registrar_pkg
Purpose: Enrollment, scores, GPA recalculation, session tracking, and audit logging (R1-R9)
Public : enroll_student (2 versions), record_score, recalculate_gpa,
         print_session_summary, reset_session
Author : Cynthia Uwase  ID: 29582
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
    -- Private session state variables
    g_start_time       TIMESTAMP WITH TIME ZONE;
    g_current_semester VARCHAR2(50);
    g_enrolled_cnt     PLS_INTEGER := 0;
    g_rejected_cnt     PLS_INTEGER := 0;
    g_scores_saved_cnt PLS_INTEGER := 0;
    g_scores_rej_cnt   PLS_INTEGER := 0;
    g_gpa_updated_cnt  PLS_INTEGER := 0;

    -- Routine: log_action
    -- Purpose: Inserts an audit entry into REGISTRAR_LOG without committing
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
            details
        ) VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            SUBSTR(p_details, 1, 400)
        );
    END log_action;

    -- Routine: can_enroll
    -- Purpose: Evaluates enrollment eligibility rules in strict priority order
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER)
    -- Rules  : R1, R2, R3, R4
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER
    ) RETURN VARCHAR2 IS
        v_status      students.status%TYPE;
        v_gpa         students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_dup_cnt     NUMBER;
        v_seats       NUMBER;
        v_course_num  NUMBER;
        v_digits      VARCHAR2(30);
    BEGIN
        -- 1. Student exists?
        BEGIN
            SELECT status, gpa
              INTO v_status, v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- 2. Student active? (R1)
        IF NVL(v_status, '') <> reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 3. Course exists?
        BEGIN
            SELECT course_code
              INTO v_course_code
              FROM courses
             WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. Already enrolled in this course? (R2)
        SELECT COUNT(*)
          INTO v_dup_cnt
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id = p_course_id;

        IF v_dup_cnt > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Seats available? (R3)
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats IS NULL OR v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. 500-level course GPA check (R4)
        v_digits := REGEXP_SUBSTR(v_course_code, '[0-9]+');
        IF v_digits IS NOT NULL THEN
            v_course_num := TO_NUMBER(v_digits);
            IF v_course_num >= 500 AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Routine: enroll_student (by course ID)
    -- Purpose: Enrolls a student in a course if eligible, logs outcome, and updates counters
    -- Params : p_student_id (IN NUMBER), p_course_id (IN NUMBER), p_message (OUT VARCHAR2)
    -- Rules  : R1, R2, R3, R4, R8, R9
    PROCEDURE enroll_student(
        p_student_id IN  NUMBER,
        p_course_id  IN  NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_check       VARCHAR2(100);
        v_course_code courses.course_code%TYPE;
        v_next_id     enrollments.enrollment_id%TYPE;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check <> 'OK' THEN
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: ' || v_check;
            log_action(
                p_action     => reg_constants_pkg.c_act_enroll_rejected,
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
          INTO v_next_id
          FROM enrollments;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            status
        ) VALUES (
            v_next_id,
            p_student_id,
            p_course_id,
            reg_constants_pkg.c_status_active
        );

        g_enrolled_cnt := g_enrolled_cnt + 1;
        p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                     || ' in ' || v_course_code || ' (' || g_current_semester || ')';

        log_action(
            p_action     => reg_constants_pkg.c_act_enroll,
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => p_message
        );
    END enroll_student;

    -- Routine: enroll_student (by course code)
    -- Purpose: Looks up course_id from course_code and delegates to enroll_student(NUMBER)
    -- Params : p_student_id (IN NUMBER), p_course_code (IN VARCHAR2), p_message (OUT VARCHAR2)
    -- Rules  : R1, R2, R3, R4, R8, R9
    PROCEDURE enroll_student(
        p_student_id  IN  NUMBER,
        p_course_code IN  VARCHAR2,
        p_message     OUT VARCHAR2
    ) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
              INTO v_course_id
              FROM courses
             WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                g_rejected_cnt := g_rejected_cnt + 1;
                p_message := 'Rejected: COURSE NOT FOUND';
                log_action(
                    p_action     => reg_constants_pkg.c_act_enroll_rejected,
                    p_student_id => p_student_id,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (' || NVL(p_course_code, 'NULL') || ')'
                );
                RETURN;
        END;

        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    END enroll_student;

    -- Routine: record_score
    -- Purpose: Validates, rounds to nearest 0.5, computes grade, and saves score
    -- Params : p_enrollment_id (IN NUMBER), p_score (IN NUMBER), p_message (OUT VARCHAR2)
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
                    p_action     => reg_constants_pkg.c_act_score_rejected,
                    p_student_id => NULL,
                    p_course_id  => NULL,
                    p_details    => p_message || ' (ID=' || NVL(TO_CHAR(p_enrollment_id), 'NULL') || ')'
                );
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            g_scores_rej_cnt := g_scores_rej_cnt + 1;
            p_message := 'Rejected: INVALID SCORE';
            log_action(
                p_action     => reg_constants_pkg.c_act_score_rejected,
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => p_message || ' (score=' || NVL(TO_CHAR(p_score), 'NULL') || ')'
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
        p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';

        log_action(
            p_action     => reg_constants_pkg.c_act_score,
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => p_message || ' on enrollment ' || p_enrollment_id
        );
    END record_score;

    -- Routine: recalculate_gpa
    -- Purpose: Recalculates GPA from graded scores when at least one graded score exists
    -- Params : p_student_id (IN NUMBER), p_old_gpa (OUT NUMBER), p_new_gpa (OUT NUMBER)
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
        SELECT gpa
          INTO p_old_gpa
          FROM students
         WHERE student_id = p_student_id;

        SELECT COUNT(score), AVG(score)
          INTO v_graded_cnt, v_avg_score
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        IF v_graded_cnt = 0 OR v_avg_score IS NULL THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        v_raw_gpa := ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2);
        p_new_gpa := LEAST(v_raw_gpa, reg_constants_pkg.c_max_gpa);

        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        g_gpa_updated_cnt := g_gpa_updated_cnt + 1;

        log_action(
            p_action     => reg_constants_pkg.c_act_gpa_update,
            p_student_id => p_student_id,
            p_course_id  => NULL,
            p_details    => 'GPA updated: ' || TO_CHAR(NVL(p_old_gpa, 0), 'FM0.00')
                            || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00')
        );
    END recalculate_gpa;

    -- Routine: print_session_summary
    -- Purpose: Prints current session counters and session start time
    -- Params : None
    -- Rules  : Session state reporting
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Registrar Session Summary ===');
        DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_start_time, 'YYYY-MM-DD HH24:MI:SS TZR'));
        DBMS_OUTPUT.PUT_LINE('Current semester: ' || NVL(g_current_semester, 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_cnt);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rej_cnt);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updated_cnt);
    END print_session_summary;

    -- Routine: reset_session
    -- Purpose: Resets all session counters to zero
    -- Params : None
    -- Rules  : Session state management
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_cnt     := 0;
        g_rejected_cnt     := 0;
        g_scores_saved_cnt := 0;
        g_scores_rej_cnt   := 0;
        g_gpa_updated_cnt  := 0;
    END reset_session;

BEGIN
    g_start_time := SYSTIMESTAMP;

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
            g_current_semester := 'Current';
    END;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/