-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : Enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : SHEJA SANDRA | ID: 29549
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg AS
-- ===========================================
-- Routine : enroll_student (course ID version)
-- Purpose : Enrolls a student using a course ID.
-- Parameters: p_student_id, p_course_id, p_message OUT
-- Rules   : R1, R2, R3, R4, R8
-- ===========================================
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    );
    -- ===========================================
-- Routine : enroll_student (course code version)
-- Purpose : Enrolls a student using a course code.
-- Parameters: p_student_id, p_course_code, p_message OUT
-- Rules   : R1, R2, R3, R4, R8
-- Note    : Calls the course ID version to avoid
--           duplicating enrollment logic.
-- ===========================================
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    );

  -- ===========================================
-- Routine : record_score
-- Purpose : Validates, rounds and saves a student's score.
-- Parameters: p_enrollment_id, p_score, p_message OUT
-- Rules   : R5 (score validation and rounding),
--           R6 (letter grade), R8 (logging).
-- ===========================================
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    );
-- ===========================================
-- Routine : recalculate_gpa
-- Purpose : Recalculates and updates a student's GPA.
-- Parameters: p_student_id, p_old_gpa OUT, p_new_gpa OUT
-- Rules   : R7 (GPA calculation and update),
--           R8 (GPA change logging).
-- ===========================================
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    );
-- ===========================================
-- Routine : print_session_summary
-- Purpose : Displays the current session's activity counters.
-- Parameters: None
-- Rules   : Reports enrollment, score and GPA activity.
-- ===========================================
    PROCEDURE print_session_summary;
-- ===========================================
-- Routine : reset_session
-- Purpose : Resets all activity counters to zero.
-- Parameters: None
-- Rules   : Resets session statistics without
--           changing database records.
-- ===========================================
    PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private session variables
    v_students_enrolled NUMBER := 0;
    v_enrollments_rejected NUMBER := 0;
    v_scores_saved NUMBER := 0;
    v_scores_rejected NUMBER := 0;
    v_gpas_updated NUMBER := 0;

    v_session_start TIMESTAMP;
    v_current_semester courses.semester%TYPE;
-- Routine : log_action
-- Purpose : Records registrar activities in REGISTRAR_LOG.
-- Parameters: p_action, p_student_id, p_course_id, p_details
-- Rules   : R8 (log enrollment, rejection, score and GPA actions)
-- ===========================================
    PROCEDURE log_action(
        p_action IN registrar_log.action%TYPE,
        p_student_id IN students.student_id%TYPE,
        p_course_id IN courses.course_id%TYPE,
        p_details IN registrar_log.details%TYPE
    ) IS
    BEGIN
        INSERT INTO registrar_log (
            log_id, action, student_id, course_id, details
        )
        VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details
        );
    END log_action;
-- ===========================================
-- Routine : can_enroll
-- Purpose : Checks whether a student qualifies for enrollment.
-- Parameters: p_student_id, p_course_id
-- Rules   : R1 (active student), R2 (no duplicates),
--           R3 (course capacity), R4 (500-level GPA).
-- Returns : 'OK' or the first failed rule.
-- ===========================================
    FUNCTION can_enroll(
        p_student_id IN students.student_id%TYPE,
        p_course_id IN courses.course_id%TYPE
    ) RETURN VARCHAR2
    IS
        v_student_status students.status%TYPE;
        v_student_gpa students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_duplicate_count NUMBER;
    BEGIN
        -- Rule 1: student must exist
        BEGIN
            SELECT status, gpa
            INTO v_student_status, v_student_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- Rule 2: student must be active
        IF v_student_status <> reg_constants_pkg.c_student_active
           OR v_student_status IS NULL THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- Rule 3: course must exist
        BEGIN
            SELECT course_code
            INTO v_course_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- Rule 4: student must not already be enrolled
        SELECT COUNT(*)
        INTO v_duplicate_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id;

        IF v_duplicate_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- Rule 5: course must have an available seat
        IF NVL(reg_util_pkg.seats_left(p_course_id), 0) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- Rule 6: 500-level courses require GPA of at least 3.00
        IF SUBSTR(v_course_code, 3, 1) = '5'
           AND NVL(v_student_gpa, 0) <
               reg_constants_pkg.c_500_level_min_gpa THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;


    -- Public routine: enroll using the course ID
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_reason VARCHAR2(50);
        v_course_code courses.course_code%TYPE;
        v_semester courses.semester%TYPE;
    BEGIN
        v_reason := can_enroll(p_student_id, p_course_id);

        IF v_reason <> 'OK' THEN
            p_message := 'Rejected: ' || v_reason;
            v_enrollments_rejected := v_enrollments_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                v_reason
            );
            RETURN;
        END IF;

        SELECT course_code, semester
        INTO v_course_code, v_semester
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            reg_constants_pkg.c_enrollment_active
        );

        v_students_enrolled := v_students_enrolled + 1;

        log_action(
            reg_constants_pkg.c_log_enroll,
            p_student_id,
            p_course_id,
            'Student enrolled in ' || v_course_code
        );
p_message := 'Enrolled: ' ||
             reg_util_pkg.student_name(p_student_id) ||
             ' in ' || v_course_code ||
             ' (' || v_current_semester || ')';
END enroll_student;

    -- Public overloaded routine: enroll using the course code
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    )
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
            INTO v_course_id
            FROM courses
            WHERE course_code = p_course_code;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                v_enrollments_rejected := v_enrollments_rejected + 1;

                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id,
                    NULL,
                    'COURSE NOT FOUND: ' || p_course_code
                );
                RETURN;
        END;

        -- Reuse the ID version so enrollment logic exists only once
        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;


    -- Public routine: record a student's score
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    )
    IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id enrollments.course_id%TYPE;
        v_old_score enrollments.score%TYPE;
        v_new_score enrollments.score%TYPE;
        v_grade enrollments.grade%TYPE;
    BEGIN
        -- Reject scores outside the permitted range
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN

            p_message := 'Rejected, score unchanged';
            v_scores_rejected := v_scores_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                NULL,
                NULL,
                'Enrollment ID ' || p_enrollment_id ||
                ', invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
            );
            RETURN;
        END IF;

        -- Find the enrollment and its previous score
        BEGIN
            SELECT student_id, course_id, score
            INTO v_student_id, v_course_id, v_old_score
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected, enrollment not found';
                v_scores_rejected := v_scores_rejected + 1;

                log_action(
                    reg_constants_pkg.c_log_score_rejected,
                    NULL,
                    NULL,
                    'Enrollment not found: ' || p_enrollment_id
                );
                RETURN;
        END;

        v_new_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_new_score);

        UPDATE enrollments
        SET score = v_new_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        v_scores_saved := v_scores_saved + 1;

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id,
            v_course_id,
            'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', new score: ' || TO_CHAR(v_new_score)
        );

        p_message := 'Score saved: ' || TO_CHAR(v_new_score) ||
                     ' (' || v_grade || ')';
    END record_score;


    -- Public routine: recalculate a student's GPA
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    )
    IS
        v_score_count NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT COUNT(score), AVG(score)
        INTO v_score_count, p_new_gpa
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        IF v_score_count = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := LEAST(
            ROUND(p_new_gpa / reg_constants_pkg.c_gpa_divisor, 2),
            reg_constants_pkg.c_gpa_max
        );

        IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN
            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            v_gpas_updated := v_gpas_updated + 1;

            log_action(
                reg_constants_pkg.c_log_gpa_update,
                p_student_id,
                NULL,
                'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
                ', new GPA: ' || TO_CHAR(p_new_gpa)
            );
        END IF;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;


    -- Public routine: display session counters
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Session started: ' ||
            TO_CHAR(v_session_start, 'DD-MON-YYYY HH24:MI:SS'));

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


    -- Public routine: reset session counters
    PROCEDURE reset_session IS
    BEGIN
        v_students_enrolled := 0;
        v_enrollments_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;
    END reset_session;


-- Package initialization section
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

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG'
ORDER BY object_type;

