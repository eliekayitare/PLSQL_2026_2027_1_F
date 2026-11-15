
-- =====================================================
-- PHASE 2: CORE PROCEDURES
-- AUCA REGISTRAR MODULE
-- Name: MELISSA FRED
-- Student ID: 20251SEN184
-- =====================================================


-- =====================================================
-- PROCEDURE 2.1: pr_log_action
-- Purpose: Records activities in REGISTRAR_LOG
-- Params:
--   p_action IN
--   p_student_id IN
--   p_course_id IN DEFAULT NULL
--   p_details IN DEFAULT NULL
-- Returns: None

-- =====================================================

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action      IN registrar_log.action%TYPE,
    p_student_id  IN registrar_log.student_id%TYPE,
    p_course_id   IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details     IN registrar_log.details%TYPE DEFAULT NULL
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

-- =====================================================
-- PROCEDURE 2.2: pr_round_score
-- Purpose: Rounds a score to the nearest 0.5
-- Params: p_score IN OUT NUMBER
-- Returns: Updated score through p_score
-- =====================================================

CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- =====================================================
-- PROCEDURE 2.3: pr_enroll_student
-- Purpose: Enrolls a student in a course
-- Params:
--   p_student_id IN
--   p_course_id IN
--   p_message OUT VARCHAR2
-- Returns: Enrollment message through p_message
-- =====================================================

CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result       VARCHAR2(100);
    v_student_name VARCHAR2(150);
    v_course_code  courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

        v_student_name := fn_student_name(p_student_id);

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
                     v_student_name || ' in ' || v_course_code;

    ELSE

        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

        p_message := 'Rejected: ' || v_result;

    END IF;

EXCEPTION
    WHEN OTHERS THEN
        p_message := 'Enrollment error: ' || SQLERRM;
END pr_enroll_student;
/

-- =====================================================
-- PROCEDURE 2.4: pr_record_score
-- Purpose: Validates and records a student's score
-- Params:
--   p_enrollment_id IN
--   p_score IN
--   p_message OUT VARCHAR2
-- Returns: Score message through p_message
-- =====================================================

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_old_score enrollments.score%TYPE;
    v_new_score NUMBER;
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_grade VARCHAR2(2);
BEGIN

    IF p_score < 0 OR p_score > 100 OR p_score IS NULL THEN

        pr_log_action(
            'SCORE_REJECTED',
            NULL,
            NULL,
            'Invalid score for enrollment ' ||
            p_enrollment_id || ': ' || p_score
        );

        p_message := 'Rejected: score must be between 0 and 100';

    ELSE

        SELECT MAX(student_id),
               MAX(course_id),
               MAX(score)
        INTO v_student_id,
             v_course_id,
             v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        v_new_score := p_score;

        pr_round_score(v_new_score);

        v_grade := fn_letter_grade(v_new_score);

        UPDATE enrollments
        SET score = v_new_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        IF SQL%ROWCOUNT = 0 THEN

            pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment not found: ' || p_enrollment_id
            );

            p_message := 'Rejected: enrollment not found';

        ELSE

            pr_log_action(
                'SCORE',
                v_student_id,
                v_course_id,
                'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
                ', New score: ' || v_new_score
            );

            p_message := 'Score saved: ' ||
                         v_new_score || ' (' || v_grade || ')';

        END IF;

    END IF;

EXCEPTION
    WHEN OTHERS THEN
        p_message := 'Score recording error: ' || SQLERRM;
END pr_record_score;
/

-- =====================================================
-- PROCEDURE 2.5: pr_recalculate_gpa
-- Purpose: Recalculates a student's GPA
-- Params:
--   p_student_id IN
--   p_old_gpa OUT
--   p_new_gpa OUT
-- Returns: Old and new GPA through OUT parameters
-- =====================================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_average NUMBER;
BEGIN

    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    p_new_gpa := p_old_gpa;

    v_average := fn_student_average(p_student_id);

    -- Do not change GPA if the student has no graded courses.
    IF v_average IS NOT NULL THEN

        p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4.00);

        IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN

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


