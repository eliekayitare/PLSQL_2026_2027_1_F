
-- ===========================================
-- AUCA INSY 8311 - ASSIGNMENT 4
-- PHASE 2: PROCEDURES
-- Student: Dushimimana Rukundo Bless
-- ID: 20251SEN476
-- ===========================================


-- 1. PROCEDURE: pr_log_action
-- Purpose: Records registrar actions in REGISTRAR_LOG.
-- Parameters:
--   p_action IN
--   p_student_id IN
--   p_course_id IN DEFAULT NULL
--   p_details IN DEFAULT NULL
-- Rules: R8

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action IN registrar_log.action%TYPE,
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE DEFAULT NULL,
    p_details IN registrar_log.details%TYPE DEFAULT NULL
)
IS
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
END;
/

-- 2. PROCEDURE: pr_round_score
-- Purpose: Rounds a score to the nearest 0.5.
-- Parameter: p_score IN OUT NUMBER
-- Rules: R5


CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/


-- 3. PROCEDURE: pr_enroll_student
-- Purpose: Enrolls a student after checking eligibility.
-- Parameters:
--   p_student_id IN
--   p_course_id IN
--   p_message OUT
-- Rules: R1, R2, R3, R4, R8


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
            grade,
            score,
            status
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            NULL,
            NULL,
            'Active'
        );

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled successfully'
        );

        p_message := 'Enrolled: ' ||
                     fn_student_name(p_student_id) ||
                     ' in ' || v_course_code;
    ELSE
        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

        p_message := 'Rejected: ' || v_result;
    END IF;
END;
/




-- 4. PROCEDURE: pr_record_score
-- Purpose: Validates, rounds, and records an enrollment score.
-- Parameters:
--   p_enrollment_id IN
--   p_score IN
--   p_message OUT
-- Rules: R5, R6, R8

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_old_score enrollments.score%TYPE;
    v_new_score enrollments.score%TYPE;
BEGIN
    -- Get existing enrollment information.
    SELECT MAX(student_id),
           MAX(course_id),
           MAX(score)
    INTO v_student_id,
         v_course_id,
         v_old_score
    FROM enrollments
    WHERE enrollment_id = p_enrollment_id;

    -- Reject scores outside the allowed range.
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
        );

        p_message := 'Rejected: SCORE MUST BE BETWEEN 0 AND 100';
        RETURN;
    END IF;

    v_new_score := p_score;

    pr_round_score(v_new_score);

    UPDATE enrollments
    SET score = v_new_score,
        grade = fn_letter_grade(v_new_score)
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action(
            'SCORE_REJECTED',
            NULL,
            NULL,
            'Enrollment not found: ' || p_enrollment_id
        );

        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        RETURN;
    END IF;

    pr_log_action(
        'SCORE',
        v_student_id,
        v_course_id,
        'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
        ', New score: ' || TO_CHAR(v_new_score)
    );

    p_message := 'Score recorded: ' || TO_CHAR(v_new_score) ||
                 ' (' || fn_letter_grade(v_new_score) || ')';
END;
/





-- 5. PROCEDURE: pr_recalculate_gpa
-- Purpose: Recalculates and updates a student's GPA.
-- Parameters:
--   p_student_id IN
--   p_old_gpa OUT
--   p_new_gpa OUT
-- Rules: R7, R8

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa OUT students.gpa%TYPE,
    p_new_gpa OUT students.gpa%TYPE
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
            RETURN;
    END;

    v_average := fn_student_average(p_student_id);

    -- No graded courses: do not change the GPA.
    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4.00);

    IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        pr_log_action(
            'GPA_UPDATE',
            p_student_id,
            NULL,
            'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
            ', New GPA: ' || TO_CHAR(p_new_gpa)
        );
    END IF;
END;
/
