
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : Records an action in REGISTRAR_LOG
-- Params  : p_action IN, p_student_id IN,
--           p_course_id IN DEFAULT NULL,
--           p_details IN DEFAULT NULL
-- Rules   : R8, R9

-- ===========================================

CREATE OR REPLACE PROCEDURE pr_log_action
(
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log
    (
        log_id,
        action,
        student_id,
        course_id,
        details,
        logged_by,
        logged_at
    )
    VALUES
    (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        USER,
        SYSDATE
    );
END;
/
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : Rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5, R9
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_round_score
(
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/
SET SERVEROUTPUT ON;

DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : Enrolls a student if all rules allow it
-- Params  : p_student_id IN, p_course_id IN,
--           p_message OUT VARCHAR2
-- Rules   : R1, R2, R3, R4, R8, R9
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_enroll_student
(
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(50);
    v_student     VARCHAR2(200);
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Check whether the student can enroll
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

        -- Get student name
        v_student := fn_student_name(p_student_id);

        -- Get course code
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        -- Insert enrollment
        INSERT INTO enrollments
        (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status,
            grade,
            score
        )
        VALUES
        (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active',
            NULL,
            NULL
        );

        -- Log successful enrollment
        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled in ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_student ||
                     ' in ' || v_course_code;

    ELSE

        -- Log rejected enrollment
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
SELECT object_name, status
FROM user_objects
WHERE object_name = 'PR_ENROLL_STUDENT'
AND object_type = 'PROCEDURE';
SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(300);
BEGIN
    pr_enroll_student(1010, 103, v_message);

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : Records and grades an enrollment score
-- Params  : p_enrollment_id IN,
--           p_score IN,
--           p_message OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_record_score
(
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  NUMBER;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- Reject invalid scores
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN

        BEGIN
            SELECT student_id, course_id
            INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_student_id := NULL;
                v_course_id := NULL;
        END;

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
        );

        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;

    -- Get the existing enrollment information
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
                'Enrollment not found: ' || p_enrollment_id
            );

            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;

    -- Copy the input score
    v_new_score := p_score;

    -- Round score using the required procedure
    pr_round_score(v_new_score);

    -- Get the letter grade
    v_grade := fn_letter_grade(v_new_score);

    -- Update the enrollment
    UPDATE enrollments
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    -- Check whether a row was updated
    IF SQL%ROWCOUNT = 0 THEN

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment not found: ' || p_enrollment_id
        );

        p_message := 'Rejected: enrollment not found';

    ELSE

        -- Log the old and new scores
        pr_log_action(
            'SCORE',
            v_student_id,
            v_course_id,
            'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', New score: ' || TO_CHAR(v_new_score)
        );

        p_message := 'Score saved: ' || TO_CHAR(v_new_score) ||
                     ' (' || v_grade || ')';

    END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : Records and grades an enrollment score
-- Params  : p_enrollment_id IN,
--           p_score IN,
--           p_message OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_record_score
(
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  NUMBER;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- Reject invalid scores
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN

        BEGIN
            SELECT student_id, course_id
            INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_student_id := NULL;
                v_course_id := NULL;
        END;

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
        );

        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;

    -- Get the existing enrollment information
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
                'Enrollment not found: ' || p_enrollment_id
            );

            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;

    -- Copy the input score
    v_new_score := p_score;

    -- Round score using the required procedure
    pr_round_score(v_new_score);

    -- Get the letter grade
    v_grade := fn_letter_grade(v_new_score);

    -- Update the enrollment
    UPDATE enrollments
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    -- Check whether a row was updated
    IF SQL%ROWCOUNT = 0 THEN

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment not found: ' || p_enrollment_id
        );

        p_message := 'Rejected: enrollment not found';

    ELSE

        -- Log the old and new scores
        pr_log_action(
            'SCORE',
            v_student_id,
            v_course_id,
            'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', New score: ' || TO_CHAR(v_new_score)
        );

        p_message := 'Score saved: ' || TO_CHAR(v_new_score) ||
                     ' (' || v_grade || ')';

    END IF;
END;
/

SELECT object_name, status
FROM user_objects
WHERE object_name = 'PR_RECORD_SCORE'
AND object_type = 'PROCEDURE';
SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    -- Test 1: Valid score
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 1: ' || v_message);

    -- Test 2: Invalid score
    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 2: ' || v_message);

    -- Test 3: Non-existent enrollment
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 3: ' || v_message);
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Recalculates a student's GPA
-- Params  : p_student_id IN,
--           p_old_gpa OUT, p_new_gpa OUT
-- Rules   : R7, R8, R9

-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa
(
    p_student_id IN students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
)
IS
    v_average NUMBER;
BEGIN
    -- Get the student's current GPA
    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    -- Calculate the average of graded scores
    v_average := fn_student_average(p_student_id);

    -- If there are no graded courses, do not change GPA
    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    -- Calculate the new GPA using rule R7
    p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4.00);

    -- Update and log only if the GPA has changed
    IF NVL(p_new_gpa, -1) <> NVL(p_old_gpa, -1) THEN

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
SELECT object_name, status
FROM user_objects
WHERE object_name = 'PR_RECALCULATE_GPA'
AND object_type = 'PROCEDURE';
SET SERVEROUTPUT ON;

DECLARE
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    pr_recalculate_gpa(
        1001,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/

