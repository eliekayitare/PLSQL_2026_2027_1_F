-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : inserts one row into REGISTRAR_LOG. Every other
--           procedure in the module calls it for logging, so the
--           INSERT is written only once.
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Returns : nothing (procedure)
-- Rules   : R8 (log_id comes from REGISTRAR_LOG_SEQ; logged_by and
--           logged_at are filled by the column defaults USER and
--           SYSDATE); R9 (no COMMIT)
-- Author  : Icyiza Uwase Jessica | ID:29759
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE DEFAULT NULL
)
IS
BEGIN
-- logged_by and logged_at are not listed: their defaults
    -- (USER and SYSDATE) are applied automatically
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
-- TEST pr_log_action: named notation, p_course_id and p_details given
BEGIN
    pr_log_action(
        p_action     => 'ENROLL_REJECTED',
        p_student_id => 1001,
        p_course_id  => 101,
        p_details    => 'Testing pr_log_action'
    );
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 and hands it back in
--           the same parameter (e.g. 87.3 becomes 87.5)
-- Params  : p_score IN OUT NUMBER  (value in, rounded value out)
-- Returns : nothing (procedure); the result is in p_score
-- Rules   : R5 (rounding to the nearest 0.5)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/

SET SERVEROUTPUT ON;

-- TEST pr_round_score: the variable must hold 87.5 after the call
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);

    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('After: ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course if all rules pass.
--           Otherwise nothing is inserted and the reason is logged.
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
--           p_message    OUT VARCHAR2
--             'Enrolled: [student name] in [course code]'
--             or 'Rejected: [reason]'
-- Returns : nothing (procedure); the outcome is in p_message
-- Rules   : R1, R2, R3, R4 (all checked by fn_can_enroll);
--           R8 (logs ENROLL or ENROLL_REJECTED);
--           R9 (no COMMIT or ROLLBACK)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result     VARCHAR2(30);
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Check whether the student is allowed to enroll
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

        -- Get the course code
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        -- Insert the new enrollment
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
            'Active'
        );

        -- Log successful enrollment
        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled in ' || v_course_code
        );

        -- Return success message
        p_message := 'Enrolled: ' ||
                     fn_student_name(p_student_id) ||
                     ' in ' || v_course_code;

    ELSE

        -- Log rejected enrollment
        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

        -- Return rejection message
        p_message := 'Rejected: ' || v_result;

    END IF;
END;
/

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(
        p_student_id => 1010,
        p_course_id  => 103,
        p_message    => v_message
    );

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score, sets the letter
--           grade, and logs the result
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE
--           p_score         IN enrollments.score%TYPE
--           p_message       OUT VARCHAR2
--             e.g. 'Score saved: 87.5 (B)' or 'Rejected: ...'
-- Returns : nothing (procedure); the outcome is in p_message
-- Rules   : R5 (range 0-100, rounding via pr_round_score),
--           R6 (grade via fn_letter_grade),
--           R8 (logs SCORE or SCORE_REJECTED),
--           R9 (no COMMIT or ROLLBACK)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN enrollments.score%TYPE,
    p_message       OUT VARCHAR2
)
IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
BEGIN
    -- Step 1: read the existing enrollment so the log row can name the
    -- student and course and show the old score. If the ID does not exist
    -- the values stay NULL; the real "not found" test is SQL%ROWCOUNT below.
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

    -- Reject scores outside 0-100. The score is not stored.
    IF p_score < 0 OR p_score > 100 THEN

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || p_score
        );

        p_message := 'Rejected: score must be between 0 and 100';

    ELSE

        -- Copy the input score into a variable before rounding
        v_new_score := p_score;

        -- Round the score to the nearest 0.5
        pr_round_score(v_new_score);

        -- Determine the letter grade
        v_grade := fn_letter_grade(v_new_score);

        -- Update the enrollment
        UPDATE enrollments
        SET score = v_new_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        -- SQL%ROWCOUNT is the number of rows the UPDATE changed.
        -- 0 means that no enrollment has this ID. It is checked right
        -- after the UPDATE, before any other SQL statement can reset it.
        IF SQL%ROWCOUNT = 0 THEN

            pr_log_action(
                'SCORE_REJECTED',
                v_student_id,
                v_course_id,
                'Enrollment ID not found: ' || p_enrollment_id
            );

            p_message := 'Rejected: enrollment not found';

        ELSE

            -- Log the successful score change
            pr_log_action(
                'SCORE',
                v_student_id,
                v_course_id,
                'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
                ', New score: ' || v_new_score
            );

            p_message := 'Score saved: ' || v_new_score ||
                         ' (' || v_grade || ')';

        END IF;
    END IF;
END;
/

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



- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA from their graded scores.
--           Updates STUDENTS and logs only when the GPA changes.
-- Params  : p_student_id IN students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE  (GPA before the call)
--           p_new_gpa    OUT students.gpa%TYPE  (GPA after the call)
-- Returns : nothing (procedure). When the student has no graded
--           course, both OUT parameters return the current GPA and
--           nothing is changed.
-- Rules   : R7 (average / 25, 2 decimals, never above 4.00),
--           R8 (logs GPA_UPDATE with old and new values),
--           R9 (no COMMIT or ROLLBACK)
-- Author  : Icyiza Uwase Jessica | ID: 29759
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
    -- Get the student's current GPA goes straight into the OUT parameter
    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    -- Calculate the average of graded scores
    v_average := fn_student_average(p_student_id);   -- average of the graded scores (0-100 scale)

    -- If there are no graded courses, do not change GPA
    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    -- Calculate the new GPA using rule R7
    p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4.00);

    -- Update and log only if the GPA has changed
    -- the comparison work when the stored GPA is NULL.
    IF NVL(p_new_gpa, -1) <> NVL(p_old_gpa, -1) THEN

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;
    --log old and new GPA (no course involved)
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
