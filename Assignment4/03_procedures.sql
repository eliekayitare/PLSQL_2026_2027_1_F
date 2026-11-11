-- =========================================================
-- Procedure: pr_log_action
-- Purpose: Records registrar actions in REGISTRAR_LOG.
-- Parameters:
--   p_action     IN - Action being recorded.
--   p_student_id IN - Student involved.
--   p_course_id  IN - Course involved (optional).
--   p_details    IN - Additional information (optional).
-- Rules: Supports R8 (logging). Does not commit or rollback.
-- =========================================================

CREATE OR REPLACE PROCEDURE pr_log_action(
    p_action IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id IN NUMBER DEFAULT NULL,
    p_details IN VARCHAR2 DEFAULT NULL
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
END pr_log_action;
/



-- =========================================================
-- Procedure: pr_round_score
-- Purpose: Rounds a score to the nearest 0.5.
-- Parameters:
--   p_score IN OUT - Score before and after rounding.
-- Rule: R5 (scores are rounded to nearest 0.5).
-- =========================================================

CREATE OR REPLACE PROCEDURE pr_round_score(
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/



-- =========================================================
-- Procedure: pr_enroll_student
-- Purpose: Enrolls a student after checking eligibility.
-- Parameters:
--   p_student_id IN  - Student ID.
--   p_course_id  IN  - Course ID.
--   p_message    OUT - Enrollment result message.
-- Rules: R1, R2, R3, R4, R8.
-- =========================================================

CREATE OR REPLACE PROCEDURE pr_enroll_student(
    p_student_id IN NUMBER,
    p_course_id IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_result VARCHAR2(50);
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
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
            'Student successfully enrolled'
        );

        p_message := 'Enrollment successful';

    ELSE
        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

        p_message := v_result;
    END IF;
END pr_enroll_student;
/



-- =========================================================
-- Procedure: pr_record_score
-- Purpose: Records and rounds a student's course score.
-- Parameters:
--   p_enrollment_id IN - Enrollment ID.
--   p_score         IN - Score to record.
--   p_message       OUT - Result message.
-- Rules: R5, R6, R8.
-- =========================================================

CREATE OR REPLACE PROCEDURE pr_record_score(
    p_enrollment_id IN NUMBER,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_old_score enrollments.score%TYPE;
    v_new_score enrollments.score%TYPE;
BEGIN
    BEGIN
        SELECT student_id, course_id, score
        INTO v_student_id, v_course_id, v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment ID not found: ' || p_enrollment_id
            );

            p_message := 'Enrollment not found';
            RETURN;
    END;

    IF p_score < 0 OR p_score > 100 OR p_score IS NULL THEN

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || p_score
        );

        p_message := 'Score must be between 0 and 100';

    ELSE
        v_new_score := p_score;

        pr_round_score(v_new_score);

        UPDATE enrollments
        SET score = v_new_score,
            grade = fn_letter_grade(v_new_score)
        WHERE enrollment_id = p_enrollment_id;

        pr_log_action(
            'SCORE',
            v_student_id,
            v_course_id,
            'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', New score: ' || TO_CHAR(v_new_score)
        );

        p_message := 'Score recorded successfully';
    END IF;
END pr_record_score;
/



-- =========================================================
-- Procedure: pr_recalculate_gpa
-- Purpose: Recalculates and updates a student's GPA.
-- Parameters:
--   p_student_id IN - Student ID.
--   p_old_gpa OUT - Previous GPA.
--   p_new_gpa OUT - Recalculated GPA.
-- Rule: R7, R8.
-- =========================================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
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

    v_average := fn_student_average(p_student_id);

    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;

    ELSE
        p_new_gpa := ROUND(LEAST(v_average / 25, 4), 2);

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
    END IF;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
END pr_recalculate_gpa;
/