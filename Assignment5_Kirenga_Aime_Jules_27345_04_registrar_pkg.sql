-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 3: REGISTRAR PACKAGE
-- PACKAGE: registrar_pkg
-- PURPOSE: Handles enrollment, scores and GPA updates
-- PUBLIC: Enrollment, score recording, GPA recalculation,
--         session summary and session reset
-- AUTHOR: Kirenga Aime Jules | ID: 27345
-- =====================================================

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

SELECT table_name, column_id, column_name, data_type
FROM user_tab_columns
WHERE table_name IN ('STUDENTS', 'COURSES', 'ENROLLMENTS')
ORDER BY table_name, column_id;


-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 3: REGISTRAR PACKAGE BODY
-- PACKAGE: registrar_pkg
-- PURPOSE: Handles enrollment, scores and GPA updates
-- =====================================================

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private session variables
    v_students_enrolled NUMBER := 0;
    v_enrollments_rejected NUMBER := 0;
    v_scores_saved NUMBER := 0;
    v_scores_rejected NUMBER := 0;
    v_gpas_updated NUMBER := 0;

    v_session_start TIMESTAMP;
    v_current_semester COURSES.SEMESTER%TYPE;

    -- =================================================
    -- Private function: can_enroll
    -- Purpose: Checks whether a student can enroll
    -- Parameters: p_student_id, p_course_id
    -- Returns: OK or the first rejection reason
    -- Rules: Enrollment eligibility requirements
    -- =================================================

    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_status STUDENTS.STATUS%TYPE;
        v_gpa STUDENTS.GPA%TYPE;
        v_course_code COURSES.COURSE_CODE%TYPE;
        v_count NUMBER;
        v_seats NUMBER;
    BEGIN
        -- Check whether the student exists
        BEGIN
            SELECT status, gpa
            INTO v_status, v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF NVL(v_status, 'UNKNOWN') <>
           reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- Check whether the course exists
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- Check previous enrollment
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- Check available seats
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- Check GPA requirement for 500-level courses
        IF SUBSTR(REGEXP_SUBSTR(v_course_code, '[0-9]+'), 1, 1) = '5'
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;


    -- ===============================================
    -- Private procedure: log_action
    -- Purpose: Records an action in REGISTRAR_LOG
    -- Parameters: action, student, course and details
    -- =================================================

    PROCEDURE log_action(
        p_action IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_details IN VARCHAR2
    )
    IS
    BEGIN
        INSERT INTO registrar_log(
            log_id,
            action,
            student_id,
            course_id,
            details,
            logged_by,
            logged_at
        )
        VALUES(
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details,
            USER,
            SYSDATE
        );
    END log_action;


    -- =================================================
    -- Public procedure: enroll_student by course ID
    -- Purpose: Enrolls a student using course ID
    -- =================================================

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_result VARCHAR2(100);
        v_student_name VARCHAR2(200);
        v_course_code COURSES.COURSE_CODE%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result = 'OK' THEN

            INSERT INTO enrollments(
                enrollment_id,
                student_id,
                course_id,
                enrollment_date,
                status
            )
            VALUES(
                enrollment_seq.NEXTVAL,
                p_student_id,
                p_course_id,
                SYSDATE,
                reg_constants_pkg.c_enrollment_active
            );

            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;

            v_student_name := reg_util_pkg.student_name(p_student_id);

            log_action(
                reg_constants_pkg.c_action_enroll,
                p_student_id,
                p_course_id,
                'Enrollment successful'
            );

            p_message := 'Enrolled: ' || v_student_name ||
                         ' in ' || v_course_code ||
                         ' (' || v_current_semester || ')';

            v_students_enrolled := v_students_enrolled + 1;

        ELSE
            log_action(
                reg_constants_pkg.c_action_enroll_rejected,
                p_student_id,
                p_course_id,
                v_result
            );
            p_message := 'Rejected: ' || v_result;
            v_enrollments_rejected := v_enrollments_rejected + 1;
        END IF;
    END enroll_student;


    -- =================================================
    -- Public procedure: enroll_student by course code
    -- Purpose: Finds course ID and calls the ID version
    -- =================================================

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    )
    IS
        v_course_id COURSES.COURSE_ID%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
            INTO v_course_id
            FROM courses
            WHERE course_code = p_course_code;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_action(
                    reg_constants_pkg.c_action_enroll_rejected,
                    p_student_id,
                    NULL,
                    'COURSE NOT FOUND: ' || p_course_code
                );
                p_message := 'Rejected: COURSE NOT FOUND';
                v_enrollments_rejected := v_enrollments_rejected + 1;
                RETURN;
        END;

        enroll_student(
            p_student_id,
            v_course_id,
            p_message
        );
    END enroll_student;


    -- =================================================
    -- Public procedure: record_score
    -- Purpose: Validates and records an enrollment score
    -- Rules: Score must be within configured boundaries
    -- =================================================

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_student_id ENROLLMENTS.STUDENT_ID%TYPE;
        v_course_id ENROLLMENTS.COURSE_ID%TYPE;
        v_old_score ENROLLMENTS.SCORE%TYPE;
        v_new_score NUMBER;
        v_count NUMBER;
    BEGIN
        SELECT COUNT(*),
               MAX(student_id),
               MAX(course_id),
               MAX(score)
        INTO v_count,
             v_student_id,
             v_course_id,
             v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN

            log_action(
                reg_constants_pkg.c_action_score_rejected,
                v_student_id,
                v_course_id,
                'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
            );
            p_message := 'Rejected: Score must be between ' ||
                         reg_constants_pkg.c_min_score || ' and ' ||
                         reg_constants_pkg.c_max_score;
            v_scores_rejected := v_scores_rejected + 1;

        ELSIF v_count = 0 THEN
            log_action(
                reg_constants_pkg.c_action_score_rejected,
                NULL,
                NULL,
                'Enrollment not found: ' || p_enrollment_id
            );
            p_message := 'Rejected: Enrollment not found';
            v_scores_rejected := v_scores_rejected + 1;

        ELSE
            v_new_score := reg_util_pkg.round_score(p_score);

            UPDATE enrollments
            SET score = v_new_score,
                grade = reg_util_pkg.letter_grade(v_new_score)
            WHERE enrollment_id = p_enrollment_id;

            IF SQL%ROWCOUNT = 1 THEN
                log_action(
                    reg_constants_pkg.c_action_score,
                    v_student_id,
                    v_course_id,
                    'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
                    ', New score: ' || TO_CHAR(v_new_score)
                );
                p_message := 'Score saved: ' || TO_CHAR(v_new_score) ||
                             ' (' || reg_util_pkg.letter_grade(v_new_score) || ')';
                v_scores_saved := v_scores_saved + 1;
            END IF;
        END IF;
    END record_score;


    -- =================================================
    -- Public procedure: recalculate_gpa
    -- Purpose: Recalculates and updates student GPA
    -- Rule: Average score divided by GPA divisor
    -- =================================================

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    )
    IS
        v_average NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT ROUND(AVG(score), 2)
        INTO v_average
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        IF v_average IS NULL THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := LEAST(
            ROUND(
                v_average / reg_constants_pkg.c_gpa_divisor,
                2
            ),
            reg_constants_pkg.c_max_gpa
        );

        IF p_new_gpa <> p_old_gpa THEN
            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            log_action(
                reg_constants_pkg.c_action_gpa_update,
                p_student_id,
                NULL,
                'Old GPA: ' || p_old_gpa ||
                ', New GPA: ' || p_new_gpa
            );
            v_gpas_updated := v_gpas_updated + 1;
        END IF;
    END recalculate_gpa;


    -- =================================================
    -- Public procedure: print_session_summary
    -- Purpose: Displays current session activity counts
    -- =================================================

    PROCEDURE print_session_summary
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('REGISTRAR SESSION SUMMARY');
        DBMS_OUTPUT.PUT_LINE('Session started: ' ||
            TO_CHAR(v_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Students enrolled: ' ||
            v_students_enrolled);
        DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' ||
            v_enrollments_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved: ' ||
            v_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected: ' ||
            v_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPAs updated: ' ||
            v_gpas_updated);
    END print_session_summary;


    -- =================================================
    -- Public procedure: reset_session
    -- Purpose: Resets all session counters to zero
    -- =================================================

    PROCEDURE reset_session
    IS
    BEGIN
        v_students_enrolled := 0;
        v_enrollments_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;
        DBMS_OUTPUT.PUT_LINE('Session counters reset');
    END reset_session;


-- =====================================================
-- Package initialization section
-- Purpose: Records session start and current semester
-- =====================================================

BEGIN
    v_session_start := SYSTIMESTAMP;
    SELECT MAX(semester)
    INTO v_current_semester
    FROM courses;
    DBMS_OUTPUT.PUT_LINE(
        'registrar_pkg loaded for ' ||
        NVL(v_current_semester, 'Unknown semester')
    );
END registrar_pkg;
/

SET SERVEROUTPUT ON;
BEGIN
    registrar_pkg.print_session_summary;
END;
/
