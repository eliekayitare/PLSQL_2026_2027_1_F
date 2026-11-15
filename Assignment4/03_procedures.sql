SET SERVEROUTPUT ON

-- PROCEDURE 1: pr_log_action
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN VARCHAR2,
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END;
/

-- PROCEDURE 2: pr_round_score
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/

-- TEST: pr_round_score (87.3 becomes 87.5)
DECLARE
    v_test NUMBER := 87.3;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Before: ' || v_test);
    pr_round_score(v_test);
    DBMS_OUTPUT.PUT_LINE('After : ' || v_test);
END;
/

-- PROCEDURE 3: pr_enroll_student
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(100);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments (
            enrollment_id, student_id, course_id,
            enrollment_date, status, score, grade
        )
        VALUES (
            enrollment_seq.NEXTVAL, p_student_id, p_course_id,
            SYSDATE, 'Active', NULL, NULL
        );

        p_message := 'Enrolled: ' || fn_student_name(p_student_id) ||
                     ' in ' || v_course_code;

        pr_log_action('ENROLL', p_student_id, p_course_id);
    ELSE
        p_message := 'Rejected: ' || v_result;

        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    END IF;
END;
/

-- PROCEDURE 4: pr_record_score
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN  enrollments.enrollment_id%TYPE,
    p_score         IN  NUMBER,
    p_message       OUT VARCHAR2
)
IS
    v_score      enrollments.score%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
BEGIN
    BEGIN
        SELECT student_id, course_id, score
        INTO v_student_id, v_course_id, v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN NULL;
    END;

    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
        p_message := 'Rejected: Invalid score';
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'Invalid score: ' || p_score);
        RETURN;
    END IF;

    v_score := p_score;
    pr_round_score(v_score);

    UPDATE enrollments
    SET score = v_score,
        grade = fn_letter_grade(v_score)
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        p_message := 'Rejected: Enrollment not found';
        pr_log_action('SCORE_REJECTED', NULL, NULL,
                      'Enrollment not found: ' || p_enrollment_id);
    ELSE
        p_message := 'Score saved: ' || v_score || ' (' || fn_letter_grade(v_score) || ')';
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'Old score: ' || v_old_score || ', New score: ' || v_score);
    END IF;
END;
/

-- PROCEDURE 5: pr_recalculate_gpa
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN  students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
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

    IF v_average IS NULL THEN
        p_new_gpa := p_old_gpa;
    ELSE
        p_new_gpa := ROUND(LEAST(v_average / 25, 4), 2);

        IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
            UPDATE students
            SET gpa = p_new_gpa
            WHERE student_id = p_student_id;

            pr_log_action('GPA_UPDATE', p_student_id, NULL,
                          'Old GPA: ' || p_old_gpa || ', New GPA: ' || p_new_gpa);
        END IF;
    END IF;
END;
/
