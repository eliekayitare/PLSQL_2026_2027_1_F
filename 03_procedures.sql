CREATE OR REPLACE PROCEDURE pr_round_score(
    p_score IN OUT NUMBER
) IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/
SET SERVEROUTPUT ON
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
END;
/
CREATE OR REPLACE PROCEDURE pr_enroll_student(
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) IS
    v_result     VARCHAR2(100);
    v_student    VARCHAR2(100);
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

        v_student := fn_student_name(p_student_id);

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled in course ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_student ||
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
SET SERVEROUTPUT ON
DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(1010, 103, v_message);

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
CREATE OR REPLACE PROCEDURE pr_record_score(
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
) IS
    v_score     NUMBER;
    v_old_score enrollments.score%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_grade      enrollments.grade%TYPE;
BEGIN
    IF p_score < 0 OR p_score > 100 THEN

        SELECT student_id, course_id
        INTO v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || p_score
        );

        p_message := 'Rejected: score must be between 0 and 100';

    ELSE

        SELECT MAX(score)
        INTO v_old_score
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        v_score := p_score;

        pr_round_score(v_score);

        v_grade := fn_letter_grade(v_score);

        UPDATE enrollments
        SET score = v_score,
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

            SELECT student_id, course_id
            INTO v_student_id, v_course_id
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;

            pr_log_action(
                'SCORE',
                v_student_id,
                v_course_id,
                'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
                ', New score: ' || v_score
            );

            p_message := 'Score saved: ' || v_score ||
                         ' (' || v_grade || ')';

        END IF;
    END IF;
END;
/
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
    p_student_id IN students.student_id%TYPE,
    p_old_gpa    OUT students.gpa%TYPE,
    p_new_gpa    OUT students.gpa%TYPE
) IS
    v_average NUMBER;
BEGIN
    SELECT gpa
    INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    p_new_gpa := p_old_gpa;

    v_average := fn_student_average(p_student_id);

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
                'Old GPA: ' || p_old_gpa ||
                ', New GPA: ' || p_new_gpa
            );

        END IF;
    END IF;
END;
/
SELECT object_name, status
FROM user_objects
WHERE object_type = 'PROCEDURE'
  AND object_name IN (
      'PR_LOG_ACTION',
      'PR_ROUND_SCORE',
      'PR_ENROLL_STUDENT',
      'PR_RECORD_SCORE',
      'PR_RECALCULATE_GPA'
  )
ORDER BY object_name;
SET SERVEROUTPUT ON
DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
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