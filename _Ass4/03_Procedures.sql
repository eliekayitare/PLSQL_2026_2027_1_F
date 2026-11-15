--2.1
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : Records registrar activities in REGISTRAR_LOG
-- Params  : p_action IN
--           p_student_id IN
--           p_course_id IN DEFAULT NULL
--           p_details IN DEFAULT NULL
-- Returns : None
-- Rules   : R8
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details IN registrar_log.details%TYPE DEFAULT NULL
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
        p_details
    );
END;
/
--2.2
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : Rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Returns : Updated score through p_score
-- Rules   : R5
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/
--2.3
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : Enrolls an eligible student in a course
-- Params  : p_student_id IN
--           p_course_id IN
--           p_message OUT VARCHAR2
-- Returns : Enrollment success or rejection message
-- Rules   : R1, R2, R3, R4, R8
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_result VARCHAR2(100);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status,
            grade,
            score
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active',
            NULL,
            NULL
        );

        p_message := 'Enrolled: ' ||
                     fn_student_name(p_student_id) ||
                     ' in ' || v_course_code;

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled successfully'
        );

    ELSE

        p_message := 'Rejected: ' || v_result;

        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

    END IF;
END;
/
--2.4
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : Validates and records a student's score
-- Params  : p_enrollment_id IN
--           p_score IN
--           p_message OUT VARCHAR2
-- Returns : Score saved or rejection message
-- Rules   : R5, R6, R8
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score IN enrollments.score%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_old_score enrollments.score%TYPE;
    v_new_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
BEGIN

    -- Get existing enrollment information
    BEGIN
        SELECT student_id, course_id, score
        INTO v_student_id, v_course_id, v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_student_id := NULL;
            v_course_id := NULL;
            v_old_score := NULL;
    END;

    -- Validate score
    IF p_score < 0 OR p_score > 100 OR p_score IS NULL THEN

        p_message := 'Rejected: score must be between 0 and 100';

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
        );

    ELSE

        -- Round score using the existing procedure
        v_new_score := p_score;
        pr_round_score(v_new_score);

        -- Get letter grade using the existing function
        v_grade := fn_letter_grade(v_new_score);

        -- Update enrollment
        UPDATE enrollments
        SET score = v_new_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        -- Check whether enrollment exists
        IF SQL%ROWCOUNT = 0 THEN

            p_message := 'Rejected: enrollment not found';

            pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment not found: ' || p_enrollment_id
            );

        ELSE

            p_message := 'Score saved: ' ||
                         TO_CHAR(v_new_score) ||
                         ' (' || v_grade || ')';

            pr_log_action(
                'SCORE',
                v_student_id,
                v_course_id,
                'Old score: ' ||
                NVL(TO_CHAR(v_old_score), 'NULL') ||
                ', New score: ' || TO_CHAR(v_new_score)
            );

        END IF;

    END IF;

END;
/
--2.5
-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Recalculates and updates a student's GPA
-- Params  : p_student_id IN
--           p_old_gpa OUT
--           p_new_gpa OUT
-- Returns : Previous and updated GPA
-- Rules   : R7, R8
-- Author  : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa OUT students.gpa%TYPE,
    p_new_gpa OUT students.gpa%TYPE
)
IS      
    v_average NUMBER;
BEGIN

    -- Get current GPA
    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    -- Calculate average using existing function
    v_average := fn_student_average(p_student_id);

    -- If no graded courses exist, keep current GPA
    IF v_average IS NULL THEN

        p_new_gpa := p_old_gpa;

    ELSE

        -- Calculate new GPA
        p_new_gpa := LEAST(
            4.00,
            ROUND(v_average / 25, 2)
        );

        -- Update only when GPA changes
        IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN

            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            -- Record GPA change
            pr_log_action(
                'GPA_UPDATE',
                p_student_id,
                NULL,
                'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
                ', New GPA: ' || TO_CHAR(p_new_gpa)
            );

        END IF;

    END IF;

END;
/