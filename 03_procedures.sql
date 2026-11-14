-- ===========================================
-- PHASE 2: CORE PROCEDURES
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================

SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : Inserts one activity into REGISTRAR_LOG
-- Params  : p_action IN, p_student_id IN,
--           p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL
-- Returns : None
-- Rules   : R8, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN registrar_log.action%TYPE,
    p_student_id IN registrar_log.student_id%TYPE,
    p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
    p_details    IN registrar_log.details%TYPE DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (
        log_id, action, student_id, course_id, details, logged_by, logged_at
    )
    VALUES (
        registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
        p_details, USER, SYSDATE
    );
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : Rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Returns : Updated value through p_score
-- Rules   : R5, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/

-- Test the IN OUT parameter: 87.3 must become 87.5.
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);
    DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : Enrolls a student when all enrollment rules pass
-- Params  : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
-- Returns : Enrollment or rejection message through p_message
-- Rules   : R1, R2, R3, R4, R8, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_check VARCHAR2(50);
    v_student_name VARCHAR2(200);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_check := fn_can_enroll(p_student_id, p_course_id);

    IF v_check = 'OK' THEN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        v_student_name := fn_student_name(p_student_id);

        INSERT INTO enrollments (
            enrollment_id, student_id, course_id,
            enrollment_date, grade, score, status
        )
        VALUES (
            enrollment_seq.NEXTVAL, p_student_id, p_course_id,
            SYSDATE, NULL, NULL, 'Active'
        );

        pr_log_action(
            'ENROLL', p_student_id, p_course_id,
            'Enrolled: ' || v_student_name || ' in ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code;
    ELSE
        pr_log_action(
            'ENROLL_REJECTED', p_student_id, p_course_id, v_check
        );
        p_message := 'Rejected: ' || v_check;
    END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : Validates, rounds and records an enrollment score
-- Params  : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
-- Returns : Result message through p_message
-- Rules   : R5, R6, R8, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_old_score enrollments.score%TYPE;
    v_new_score NUMBER := p_score;
    v_grade enrollments.grade%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
BEGIN
    -- First find the enrollment; SQL%ROWCOUNT is used after the update below.
    BEGIN
        SELECT score, student_id, course_id
        INTO v_old_score, v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action(
                'SCORE_REJECTED', NULL, NULL,
                'Enrollment not found: ' || p_enrollment_id
            );
            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;

    -- Reject scores outside the permitted range and leave the row unchanged.
    IF p_score < 0 OR p_score > 100 THEN
        pr_log_action(
            'SCORE_REJECTED', v_student_id, v_course_id,
            'Rejected score: ' || p_score || ' for enrollment ' || p_enrollment_id
        );
        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;

    -- Round the score and derive its letter grade.
    pr_round_score(v_new_score);
    v_grade := fn_letter_grade(v_new_score);

    UPDATE enrollments
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 1 THEN
        pr_log_action(
            'SCORE', v_student_id, v_course_id,
            'Enrollment ' || p_enrollment_id ||
            ': old score=' || NVL(TO_CHAR(v_old_score), 'NULL') ||
            ', new score=' || TO_CHAR(v_new_score) || ', grade=' || v_grade
        );
        p_message := 'Score saved: ' || TO_CHAR(v_new_score) ||
                     ' (' || v_grade || ')';
    END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Recalculates one student's GPA from graded scores
-- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Returns : Old and new GPA through OUT parameters
-- Rules   : R7, R8, R9
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- ===========================================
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

    v_average := fn_student_average(p_student_id);

    -- If no course has a grade, return the existing GPA without updating.
    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    -- GPA is the average graded score divided by 25, capped at 4.00.
    p_new_gpa := LEAST(4.00, ROUND(v_average / 25, 2));

    IF NVL(p_old_gpa, -1) <> p_new_gpa THEN
        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        pr_log_action(
            'GPA_UPDATE', p_student_id, NULL,
            'Old GPA=' || NVL(TO_CHAR(p_old_gpa), 'NULL') ||
            ', new GPA=' || TO_CHAR(p_new_gpa)
        );
    END IF;
END;
/
