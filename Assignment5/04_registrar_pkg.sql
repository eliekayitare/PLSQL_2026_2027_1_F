
-- ============================================================
-- Assignment 5: Registrar Module 2.0
-- Phase 3: Registrar Package Specification
-- Author: Ismael Mugisha
-- Student ID: 20251SEN180
-- ============================================================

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

SHOW ERRORS PACKAGE registrar_pkg;


SELECT column_name, data_type
FROM user_tab_columns
WHERE table_name = 'STUDENTS'
ORDER BY column_id;



-- ============================================================
-- Assignment 5: Registrar Module 2.0
-- Phase 3: Registrar Package Body
-- Author: Ismael Mugisha
-- Student ID: 20251SEN180
-- ============================================================

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- --------------------------------------------------------
    -- Private session variables
    -- --------------------------------------------------------

    v_students_enrolled       NUMBER := 0;
    v_enrollments_rejected    NUMBER := 0;
    v_scores_saved            NUMBER := 0;
    v_scores_rejected         NUMBER := 0;
    v_gpas_updated            NUMBER := 0;

    v_session_start TIMESTAMP WITH TIME ZONE := SYSTIMESTAMP;
    v_current_semester VARCHAR2(50);

    -- --------------------------------------------------------
    -- Private helper: log_action
    -- Purpose: Record registrar activity in REGISTRAR_LOG.
    -- --------------------------------------------------------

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
            details
        )
        VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            SUBSTR(p_details, 1, 400)
        );
    END log_action;

    -- --------------------------------------------------------
    -- Private helper: can_enroll
    -- Purpose: Validate enrollment rules in required order.
    -- Returns OK or the first failing rule.
    -- --------------------------------------------------------

    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_student_status VARCHAR2(30);
        v_course_code VARCHAR2(30);
        v_student_gpa NUMBER;
        v_seats NUMBER;
        v_count NUMBER;
    BEGIN
        -- Rule 1: Student must exist.
        BEGIN
            SELECT status, gpa
            INTO v_student_status, v_student_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- Rule 2: Student must be Active.
        IF v_student_status <> reg_constants_pkg.c_student_status_active
           OR v_student_status IS NULL THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- Rule 3: Course must exist.
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- Rule 4: No duplicate enrollment.
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- Rule 5: Course must have available seats.
        v_seats := reg_util_pkg.seats_left(p_course_id);

        IF v_seats IS NULL OR v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- Rule 6: 500-level course requires GPA >= 3.0.
        IF REGEXP_LIKE(v_course_code, '^[A-Z]+5[0-9]{2}$')
           AND NVL(v_student_gpa, 0) <
               reg_constants_pkg.c_min_gpa_500_level THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- --------------------------------------------------------
    -- Public procedure: enroll_student by course ID
    -- Purpose: Enroll an eligible student in a course.
    -- --------------------------------------------------------

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_result VARCHAR2(50);
        v_course_code VARCHAR2(30);
        v_student_name VARCHAR2(200);
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result <> 'OK' THEN

            v_enrollments_rejected := v_enrollments_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                v_result
            );

            p_message := 'Rejected: ' || v_result;

            DBMS_OUTPUT.PUT_LINE(p_message);
            RETURN;
        END IF;

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        v_student_name := reg_util_pkg.student_name(p_student_id);

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            grade,
            semester,
            status,
            score
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            NULL,
            v_current_semester,
            reg_constants_pkg.c_enrollment_status_active,
            NULL
        );

        v_students_enrolled := v_students_enrolled + 1;

        log_action(
            reg_constants_pkg.c_log_enroll,
            p_student_id,
            p_course_id,
            'Enrolled in ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_student_name ||
                     ' in ' || v_course_code ||
                     ' (' || NVL(v_current_semester, 'N/A') || ')';

        DBMS_OUTPUT.PUT_LINE(p_message);

    END enroll_student;

    -- --------------------------------------------------------
    -- Public procedure: enroll_student by course code
    -- Purpose: Find course ID and delegate to ID overload.
    -- --------------------------------------------------------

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
            WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_enrollments_rejected := v_enrollments_rejected + 1;

                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id,
                    NULL,
                    'COURSE NOT FOUND: ' || p_course_code
                );

                p_message := 'Rejected: COURSE NOT FOUND';

                DBMS_OUTPUT.PUT_LINE(p_message);
                RETURN;
        END;

        enroll_student(
            p_student_id,
            v_course_id,
            p_message
        );

    END enroll_student;

    -- --------------------------------------------------------
    -- Public procedure: record_score
    -- Purpose: Validate, round, save and grade a score.
    -- --------------------------------------------------------

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_student_id NUMBER;
        v_course_id NUMBER;
        v_rounded_score NUMBER;
        v_grade VARCHAR2(1);
    BEGIN
        BEGIN
            SELECT student_id, course_id
            INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_scores_rejected := v_scores_rejected + 1;

                log_action(
                    reg_constants_pkg.c_log_score_rejected,
                    NULL,
                    NULL,
                    'Enrollment not found: ' || p_enrollment_id
                );

                p_message := 'Rejected: ENROLLMENT NOT FOUND';

                DBMS_OUTPUT.PUT_LINE(p_message);
                RETURN;
        END;

        -- Validate score range.
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN

            v_scores_rejected := v_scores_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                v_student_id,
                v_course_id,
                'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
            );

            p_message := 'Rejected: SCORE MUST BE BETWEEN 0 AND 100';

            DBMS_OUTPUT.PUT_LINE(p_message);
            RETURN;
        END IF;

        v_rounded_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_rounded_score);

        UPDATE enrollments
        SET score = v_rounded_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        v_scores_saved := v_scores_saved + 1;

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id,
            v_course_id,
            'Score saved: ' || v_rounded_score ||
            ' (' || v_grade || ')'
        );

        p_message := 'Score saved: ' || v_rounded_score ||
                     ' (' || v_grade || ')';

        DBMS_OUTPUT.PUT_LINE(p_message);

    END record_score;

    -- --------------------------------------------------------
    -- Public procedure: recalculate_gpa
    -- Purpose: Recalculate GPA from graded enrollments.
    -- GPA = average score / 25, rounded to 2 decimals.
    -- --------------------------------------------------------

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    )
    IS
        v_average_score NUMBER;
        v_graded_count NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        p_new_gpa := p_old_gpa;

        SELECT AVG(score), COUNT(score)
        INTO v_average_score, v_graded_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        -- Do not change GPA if there are no graded courses.
        IF v_graded_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE(
                'No graded courses. GPA unchanged.'
            );
            RETURN;
        END IF;

        p_new_gpa := LEAST(
            ROUND(
                v_average_score / reg_constants_pkg.c_gpa_divisor,
                2
            ),
            reg_constants_pkg.c_gpa_max
        );

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        v_gpas_updated := v_gpas_updated + 1;

        log_action(
            reg_constants_pkg.c_log_gpa_update,
            p_student_id,
            NULL,
            'GPA changed from ' || p_old_gpa ||
            ' to ' || p_new_gpa
        );

        DBMS_OUTPUT.PUT_LINE(
            'GPA updated: ' || p_old_gpa ||
            ' -> ' || p_new_gpa
        );

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;

            DBMS_OUTPUT.PUT_LINE('Student not found.');
    END recalculate_gpa;

    -- --------------------------------------------------------
    -- Public procedure: print_session_summary
    -- Purpose: Display counters and session start time.
    -- --------------------------------------------------------

    PROCEDURE print_session_summary
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================');
        DBMS_OUTPUT.PUT_LINE('REGISTRAR SESSION SUMMARY');
        DBMS_OUTPUT.PUT_LINE('================================');

        DBMS_OUTPUT.PUT_LINE(
            'Session started: ' || TO_CHAR(
                v_session_start,
                'DD-MON-YYYY HH24:MI:SS'
            )
        );

        DBMS_OUTPUT.PUT_LINE(
            'Students enrolled: ' || v_students_enrolled
        );

        DBMS_OUTPUT.PUT_LINE(
            'Enrollments rejected: ' || v_enrollments_rejected
        );

        DBMS_OUTPUT.PUT_LINE(
            'Scores saved: ' || v_scores_saved
        );

        DBMS_OUTPUT.PUT_LINE(
            'Scores rejected: ' || v_scores_rejected
        );

        DBMS_OUTPUT.PUT_LINE(
            'GPAs updated: ' || v_gpas_updated
        );

        DBMS_OUTPUT.PUT_LINE('================================');
    END print_session_summary;

    -- --------------------------------------------------------
    -- Public procedure: reset_session
    -- Purpose: Reset all session counters to zero.
    -- --------------------------------------------------------

    PROCEDURE reset_session
    IS
    BEGIN
        v_students_enrolled := 0;
        v_enrollments_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;

        DBMS_OUTPUT.PUT_LINE('Session counters reset.');
    END reset_session;

    -- --------------------------------------------------------
    -- Package initialization
    -- Purpose: Capture session information when package loads.
    -- --------------------------------------------------------

BEGIN
    SELECT MAX(semester)
    INTO v_current_semester
    FROM courses;

    DBMS_OUTPUT.PUT_LINE(
        'registrar_pkg loaded for ' ||
        NVL(v_current_semester, 'Unknown semester')
    );

END registrar_pkg;
/

SHOW ERRORS PACKAGE BODY registrar_pkg;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;



ROLLBACK;

BEGIN
    registrar_pkg.reset_session;
END;
/
