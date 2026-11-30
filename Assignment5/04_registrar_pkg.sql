
-- =========================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 3: REGISTRAR PACKAGE
-- Author: Umuhire Sangwa Thania
-- Student ID: 29314
-- =========================================================

-- PACKAGE: registrar_pkg
-- Purpose: Manage enrollment, scores, GPA and session state.
-- Public: enroll_student (2 versions), record_score,
--         recalculate_gpa, print_session_summary,
--         reset_session.
-- Rules: R1-R9.

CREATE OR REPLACE PACKAGE registrar_pkg AS

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    );

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    );

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    );

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    );

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;

END registrar_pkg;
/

-- =========================================================
-- PACKAGE BODY
-- =========================================================

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private session variables
    g_session_start TIMESTAMP;
    g_current_semester VARCHAR2(30);

    g_enrollments NUMBER := 0;
    g_rejections NUMBER := 0;
    g_scores_saved NUMBER := 0;
    g_scores_rejected NUMBER := 0;
    g_gpas_updated NUMBER := 0;


    -- =====================================================
    -- PRIVATE FUNCTION: can_enroll
    -- Purpose: Check student enrollment eligibility.
    -- Parameters: Student ID and course ID.
    -- Rules: R1, R2, R3, R4.
    -- =====================================================

    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_status VARCHAR2(30);
        v_gpa NUMBER;
        v_count NUMBER;
        v_course_code VARCHAR2(20);
        v_seats NUMBER;
    BEGIN

        -- Check student existence
        BEGIN
            SELECT status, gpa
            INTO v_status, v_gpa
            FROM students
            WHERE student_id = p_student_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- R1: Check student status
        IF v_status IS NULL
           OR v_status <> reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- Check course existence
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- R2: Check duplicate enrollment
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- R3: Check available seats
        v_seats := reg_util_pkg.seats_left(p_course_id);

        IF v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- R4: Check GPA for 500-level courses
        IF REGEXP_LIKE(v_course_code, '5[0-9]{2}$')
           AND NVL(v_gpa, 0) <
               reg_constants_pkg.c_min_gpa_500_level THEN

            RETURN 'GPA TOO LOW';

        END IF;

        RETURN 'OK';

    END can_enroll;


    -- =====================================================
    -- PRIVATE PROCEDURE: log_action
    -- Purpose: Record registrar activities.
    -- Parameters: Action, student ID, course ID, details.
    -- Rules: R8, R9.
    -- =====================================================

    PROCEDURE log_action(
        p_action IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_details IN VARCHAR2
    )
    IS
    BEGIN

        INSERT INTO registrar_log (
            log_id,
            action,
            student_id,
            course_id,
            details,
            logged_by,
            logged_at
        )
        VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details,
            USER,
            SYSDATE
        );

    END log_action;


    -- =====================================================
    -- PUBLIC PROCEDURE: enroll_student (Version 1)
    -- Purpose: Enroll a student using course ID.
    -- Parameters: Student ID, course ID, output message.
    -- Rules: R1, R2, R3, R4, R8, R9.
    -- =====================================================

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_result VARCHAR2(50);
        v_course_code VARCHAR2(20);
        v_student_name VARCHAR2(120);
    BEGIN

        v_result := can_enroll(
            p_student_id,
            p_course_id
        );

        IF v_result = 'OK' THEN

            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;

            v_student_name :=
                reg_util_pkg.student_name(p_student_id);

            INSERT INTO enrollments (
                enrollment_id,
                student_id,
                course_id,
                enrollment_date,
                status
            )
            VALUES (
                (SELECT NVL(MAX(enrollment_id), 0) + 1
                 FROM enrollments),
                p_student_id,
                p_course_id,
                SYSDATE,
                reg_constants_pkg.c_enrollment_active
            );

            p_message := 'Enrolled: ' || v_student_name
                         || ' in ' || v_course_code
                         || ' (' || g_current_semester || ')';

            log_action(
                reg_constants_pkg.c_log_enroll,
                p_student_id,
                p_course_id,
                p_message
            );

            g_enrollments := g_enrollments + 1;

        ELSE

            p_message := 'Rejected: ' || v_result;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                p_message
            );

            g_rejections := g_rejections + 1;

        END IF;

    END enroll_student;


    -- =====================================================
    -- PUBLIC PROCEDURE: enroll_student (Version 2)
    -- Purpose: Enroll a student using course code.
    -- Parameters: Student ID, course code, output message.
    -- Rules: R1-R4, R8, R9.
    -- =====================================================

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    )
    IS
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

                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id,
                    NULL,
                    p_message
                );

                g_rejections := g_rejections + 1;

                RETURN;
        END;

        -- Reuse the course ID version
        enroll_student(
            p_student_id,
            v_course_id,
            p_message
        );

    END enroll_student;


    -- =====================================================
    -- PUBLIC PROCEDURE: record_score
    -- Purpose: Validate, round and save a score.
    -- Parameters: Enrollment ID, score, output message.
    -- Rules: R5, R6, R8, R9.
    -- =====================================================

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_student_id NUMBER;
        v_course_id NUMBER;
        v_score NUMBER;
        v_old_score NUMBER;
        v_grade VARCHAR2(2);
    BEGIN

        -- Check enrollment existence
        BEGIN

            SELECT student_id, course_id, score
            INTO v_student_id, v_course_id, v_old_score
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN

                p_message := 'Rejected: ENROLLMENT NOT FOUND';

                log_action(
                    reg_constants_pkg.c_log_score_rejected,
                    NULL,
                    NULL,
                    p_message
                );

                g_scores_rejected := g_scores_rejected + 1;

                RETURN;
        END;

        -- R5: Validate score
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN

            p_message := 'Rejected: INVALID SCORE';

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                v_student_id,
                v_course_id,
                p_message
            );

            g_scores_rejected := g_scores_rejected + 1;

            RETURN;

        END IF;

        -- Round score and calculate grade
        v_score := reg_util_pkg.round_score(p_score);

        v_grade := reg_util_pkg.letter_grade(v_score);

        UPDATE enrollments
        SET score = v_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || v_score
                     || ' (' || v_grade || ')';

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id,
            v_course_id,
            'Score changed from '
            || NVL(TO_CHAR(v_old_score), 'Not graded')
            || ' to ' || v_score
            || ' (' || v_grade || ')'
        );

        g_scores_saved := g_scores_saved + 1;

    END record_score;


    -- =====================================================
    -- PUBLIC PROCEDURE: recalculate_gpa
    -- Purpose: Recalculate a student's GPA.
    -- Parameters: Student ID, old GPA, new GPA.
    -- Rules: R7, R8, R9.
    -- =====================================================

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    )
    IS
        v_average NUMBER;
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

                DBMS_OUTPUT.PUT_LINE('Student not found.');

                RETURN;
        END;

        SELECT AVG(score)
        INTO v_average
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        -- Do not recalculate when there are no graded courses
        IF v_average IS NULL THEN

            p_new_gpa := p_old_gpa;

            DBMS_OUTPUT.PUT_LINE('No graded courses.');

            RETURN;

        END IF;

        -- R7: Calculate GPA and round to 2 decimal places
        p_new_gpa := LEAST(
            reg_constants_pkg.c_gpa_max,
            ROUND(
                v_average / reg_constants_pkg.c_gpa_divisor,
                2
            )
        );

        -- Update and log only when GPA changes
        IF p_old_gpa IS NULL
           OR p_old_gpa <> p_new_gpa THEN

            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            log_action(
                reg_constants_pkg.c_log_gpa_update,
                p_student_id,
                NULL,
                'GPA changed from ' || p_old_gpa
                || ' to ' || p_new_gpa
            );

            g_gpas_updated := g_gpas_updated + 1;

        END IF;

    END recalculate_gpa;


    -- =====================================================
    -- PUBLIC PROCEDURE: print_session_summary
    -- Purpose: Display current session statistics.
    -- Parameters: None.
    -- =====================================================

    PROCEDURE print_session_summary
    IS
    BEGIN

        DBMS_OUTPUT.PUT_LINE(
            '===== REGISTRAR SESSION SUMMARY ====='
        );

        DBMS_OUTPUT.PUT_LINE(
            'Session started: ' || g_session_start
        );

        DBMS_OUTPUT.PUT_LINE(
            'Enrolled: ' || g_enrollments
        );

        DBMS_OUTPUT.PUT_LINE(
            'Rejected: ' || g_rejections
        );

        DBMS_OUTPUT.PUT_LINE(
            'Scores saved: ' || g_scores_saved
        );

        DBMS_OUTPUT.PUT_LINE(
            'Scores rejected: ' || g_scores_rejected
        );

        DBMS_OUTPUT.PUT_LINE(
            'GPA updates: ' || g_gpas_updated
        );

    END print_session_summary;


    -- =====================================================
    -- PUBLIC PROCEDURE: reset_session
    -- Purpose: Reset all session counters to zero.
    -- Parameters: None.
    -- =====================================================

    PROCEDURE reset_session
    IS
    BEGIN

        g_enrollments := 0;
        g_rejections := 0;
        g_scores_saved := 0;
        g_scores_rejected := 0;
        g_gpas_updated := 0;

        DBMS_OUTPUT.PUT_LINE('Session counters reset.');

    END reset_session;


-- =========================================================
-- PACKAGE INITIALIZATION SECTION
-- Automatically runs on first use in each database session.
-- =========================================================

BEGIN

    g_session_start := SYSTIMESTAMP;

    SELECT MAX(semester)
    INTO g_current_semester
    FROM courses;

    DBMS_OUTPUT.PUT_LINE(
        'registrar_pkg loaded for ' || g_current_semester
    );

END registrar_pkg;
/

SHOW ERRORS PACKAGE registrar_pkg;
SHOW ERRORS PACKAGE BODY registrar_pkg;
