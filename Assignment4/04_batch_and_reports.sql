CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
) IS
    CURSOR c_students IS
        SELECT student_id
        FROM students
        WHERE status = 'Active';
    v_graded_count NUMBER;
    v_old_gpa      NUMBER;
    v_new_gpa      NUMBER;
BEGIN
    p_changed := 0;
    p_unchanged := 0;
    FOR student_rec IN c_students LOOP

        SELECT COUNT(*)
        INTO v_graded_count
        FROM enrollments
        WHERE student_id = student_rec.student_id AND score IS NOT NULL;

        IF v_graded_count >= p_min_graded THEN

            pr_recalculate_gpa(student_rec.student_id,  v_old_gpa,   v_new_gpa );

            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;

        END IF;

    END LOOP;
END;
/
--test 1 default value
SET SERVEROUTPUT ON
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('GPAs changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('GPAs unchanged: ' || v_unchanged);
END;
/
--test 2
SET SERVEROUTPUT ON
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('GPAs changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('GPAs unchanged: ' || v_unchanged);
END;
/
CREATE OR REPLACE PROCEDURE pr_course_report(
    p_department IN VARCHAR2 DEFAULT NULL
) IS

    -- Outer cursor: gets the courses
    CURSOR c_courses IS
        SELECT course_id,
               course_code,
               course_name,
               instructor,
               department
        FROM courses
        WHERE p_department IS NULL
           OR department = p_department
        ORDER BY course_code;

    -- Inner parameter cursor: gets enrollments for one course
    CURSOR c_enrollments(
        p_course_id courses.course_id%TYPE
    ) IS
        SELECT grade, score
        FROM enrollments
        WHERE course_id = p_course_id;

    v_course_id   courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor  courses.instructor%TYPE;
    v_department  courses.department%TYPE;

    v_seats_left  NUMBER;
    v_graded      NUMBER;
    v_total_score NUMBER;
    v_average     NUMBER;

    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;

    -- Department totals
    v_total_courses NUMBER := 0;
    v_total_graded  NUMBER := 0;
    v_department_score NUMBER := 0;

    v_total_a NUMBER := 0;
    v_total_b NUMBER := 0;
    v_total_c NUMBER := 0;
    v_total_d NUMBER := 0;
    v_total_f NUMBER := 0;

BEGIN
    OPEN c_courses;

    LOOP
        FETCH c_courses INTO
            v_course_id,
            v_course_code,
            v_course_name,
            v_instructor,
            v_department;

        EXIT WHEN c_courses%NOTFOUND;

        v_total_courses := v_total_courses + 1;

        v_graded := 0;
        v_total_score := 0;

        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        -- Process enrollments for the current course
        FOR enrollment_rec IN c_enrollments(v_course_id) LOOP

            IF enrollment_rec.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_total_score := v_total_score + enrollment_rec.score;
            END IF;

            CASE enrollment_rec.grade
                WHEN 'A' THEN v_a := v_a + 1;
                WHEN 'B' THEN v_b := v_b + 1;
                WHEN 'C' THEN v_c := v_c + 1;
                WHEN 'D' THEN v_d := v_d + 1;
                WHEN 'F' THEN v_f := v_f + 1;
                ELSE NULL;
            END CASE;

        END LOOP;

        IF v_graded > 0 THEN
            v_average := ROUND(v_total_score / v_graded, 2);
        ELSE
            v_average := NULL;
        END IF;

        v_seats_left := fn_seats_left(v_course_id);

        DBMS_OUTPUT.PUT_LINE('--------------------------------');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code);
        DBMS_OUTPUT.PUT_LINE('Name: ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
        DBMS_OUTPUT.PUT_LINE('Seats left: ' || v_seats_left);
        DBMS_OUTPUT.PUT_LINE('Graded enrollments: ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Average score: ' || NVL(TO_CHAR(v_average), 'N/A'));

        DBMS_OUTPUT.PUT_LINE(
            'Grades A: ' || v_a ||
            ', B: ' || v_b ||
            ', C: ' || v_c ||
            ', D: ' || v_d ||
            ', F: ' || v_f
        );

        -- Add this course's values to department totals
        v_total_graded := v_total_graded + v_graded;
        v_department_score := v_department_score + v_total_score;

        v_total_a := v_total_a + v_a;
        v_total_b := v_total_b + v_b;
        v_total_c := v_total_c + v_c;
        v_total_d := v_total_d + v_d;
        v_total_f := v_total_f + v_f;

    END LOOP;

    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('================================');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL');

    DBMS_OUTPUT.PUT_LINE('Total courses: ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Total graded enrollments: ' || v_total_graded);

    IF v_total_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Department average: ' ||
            ROUND(v_department_score / v_total_graded, 2)
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department average: N/A');
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'Grades A: ' || v_total_a ||
        ', B: ' || v_total_b ||
        ', C: ' || v_total_c ||
        ', D: ' || v_total_d ||
        ', F: ' || v_total_f
    );

END;
/
BEGIN
    pr_course_report('Computer Science');
END;
/
BEGIN
    pr_course_report(p_department => 'English');
END;
/
BEGIN
    pr_course_report;
END;
/
SELECT object_name, status
FROM user_objects
WHERE object_type = 'PROCEDURE'
  AND object_name IN (
      'PR_RECALCULATE_ALL_GPAS',
      'PR_COURSE_REPORT'
  )
ORDER BY object_name;