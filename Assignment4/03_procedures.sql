
-- PROCEDURE: pr_log_action

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action IN VARCHAR2,
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE DEFAULT NULL,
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
END;
/



-- PROCEDURE: pr_round_score

CREATE OR REPLACE PROCEDURE pr_round_score (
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


-- PROCEDURE: pr_enroll_student


CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_result VARCHAR2(30);
    v_student_name VARCHAR2(101);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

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
            NULL,
            'Active',
            NULL
        );

        v_student_name := fn_student_name(p_student_id);

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled in course ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_student_name ||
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


SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(1001, 101, v_message);

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/

ROLLBACK;



SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(1010, 103, v_message);

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/

ROLLBACK;



-- PROCEDURE: pr_record_score


CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_old_score enrollments.score%TYPE;
    v_new_score NUMBER;
    v_student_id enrollments.student_id%TYPE;
    v_course_id enrollments.course_id%TYPE;
    v_grade enrollments.grade%TYPE;
BEGIN
    -- Check whether enrollment exists
    BEGIN
        SELECT score, student_id, course_id
        INTO v_old_score, v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment ' || p_enrollment_id || ' not found'
            );

            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;

    -- Validate score range
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL')
        );

        p_message := 'Rejected: score must be between 0 and 100';
        RETURN;
    END IF;

    -- Round score to nearest 0.5
    v_new_score := p_score;
    pr_round_score(v_new_score);

    -- Calculate letter grade
    v_grade := fn_letter_grade(v_new_score);

    -- Update enrollment score and grade
    UPDATE enrollments
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    -- Check whether update succeeded
    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment not found during update'
        );

        p_message := 'Rejected: enrollment not found';
        RETURN;
    END IF;

    -- Log successful score update
    pr_log_action(
        'SCORE',
        v_student_id,
        v_course_id,
        'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
        ', New score: ' || TO_CHAR(v_new_score)
    );

    p_message := 'Score saved: ' || TO_CHAR(v_new_score) ||
                 ' (' || v_grade || ')';
END;
/



SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_record_score(1, 87.3, v_message);

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/

ROLLBACK;

-- PROCEDURE: pr_recalculate_gpa


CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa OUT students.gpa%TYPE,
    p_new_gpa OUT students.gpa%TYPE
)
IS
    v_average NUMBER;
    v_current_gpa students.gpa%TYPE;
BEGIN
    -- Get current GPA
    SELECT gpa
    INTO v_current_gpa
    FROM students
    WHERE student_id = p_student_id;

    p_old_gpa := v_current_gpa;
    p_new_gpa := v_current_gpa;

    -- Calculate average of graded scores
    v_average := fn_student_average(p_student_id);

    -- Do not update GPA if no graded courses exist
    IF v_average IS NULL THEN
        RETURN;
    END IF;

    -- Calculate new GPA, maximum 4.00
    p_new_gpa := ROUND(LEAST(4.00, v_average / 25), 2);

    -- Update only if GPA has changed
    IF p_new_gpa <> v_current_gpa
       OR (p_new_gpa IS NOT NULL AND v_current_gpa IS NULL) THEN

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


SET SERVEROUTPUT ON;

DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    pr_recalculate_gpa(
        1001,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('Student ID: 1001');
    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/

ROLLBACK;

