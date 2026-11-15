SET SERVEROUTPUT ON

-- PROCEDURE 6: pr_recalculate_all_gpas
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    CURSOR c_students IS
        SELECT s.student_id
        FROM students s
        WHERE s.status = 'Active'
        AND (
            SELECT COUNT(*)
            FROM enrollments e
            WHERE e.student_id = s.student_id
            AND e.score IS NOT NULL
        ) >= p_min_graded;

    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r IN c_students LOOP
        pr_recalculate_gpa(r.student_id, v_old_gpa, v_new_gpa);

        IF v_old_gpa IS NULL OR v_old_gpa <> v_new_gpa THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
END;
/

-- PROCEDURE 7: pr_course_report
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
        FROM courses
        WHERE p_department IS NULL
           OR department = p_department
        ORDER BY course_code;

    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM enrollments
        WHERE course_id = p_course_id
        AND score IS NOT NULL;

    v_course_id        courses.course_id%TYPE;
    v_course_code      courses.course_code%TYPE;
    v_course_name      courses.course_name%TYPE;
    v_instructor       courses.instructor%TYPE;

    v_graded           NUMBER;
    v_sum              NUMBER;
    v_average          NUMBER;
    v_a                NUMBER;
    v_b                NUMBER;
    v_c                NUMBER;
    v_d                NUMBER;
    v_f                NUMBER;

    v_courses          NUMBER := 0;
    v_department_total NUMBER := 0;
BEGIN
    OPEN c_courses;

    LOOP
        FETCH c_courses INTO v_course_id, v_course_code, v_course_name, v_instructor;
        EXIT WHEN c_courses%NOTFOUND;

        v_courses := v_courses + 1;
        v_graded  := 0;
        v_sum     := 0;
        v_average := 0;
        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        FOR r IN c_enrollments(v_course_id) LOOP
            v_graded := v_graded + 1;
            v_sum    := v_sum + r.score;

            CASE fn_letter_grade(r.score)
                WHEN 'A' THEN v_a := v_a + 1;
                WHEN 'B' THEN v_b := v_b + 1;
                WHEN 'C' THEN v_c := v_c + 1;
                WHEN 'D' THEN v_d := v_d + 1;
                WHEN 'F' THEN v_f := v_f + 1;
            END CASE;
        END LOOP;

        IF v_graded > 0 THEN
            v_average := ROUND(v_sum / v_graded, 2);
        END IF;

        v_department_total := v_department_total + v_graded;

        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' - ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE(
            'Instructor: ' || REGEXP_REPLACE(v_instructor, '[[:space:]]+', ' ') ||
            ' | Seats left: ' || fn_seats_left(v_course_id) ||
            ' | Graded: ' || v_graded ||
            ' | Average: ' || v_average
        );
        DBMS_OUTPUT.PUT_LINE(
            'A: ' || v_a || '  B: ' || v_b ||
            '  C: ' || v_c || '  D: ' || v_d ||
            '  F: ' || v_f
        );
    END LOOP;

    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE(
        'Department total (' || NVL(p_department, 'All departments') || '): ' ||
        v_courses || CASE WHEN v_courses = 1 THEN ' course, ' ELSE ' courses, ' END ||
        v_department_total || ' graded enrollments'
    );
END;
/

-- TEST: pr_recalculate_all_gpas (default, then named notation; ROLLBACK after each)
DECLARE
    v_ch NUMBER;
    v_un NUMBER;
BEGIN
    pr_recalculate_all_gpas(p_changed => v_ch, p_unchanged => v_un);
    DBMS_OUTPUT.PUT_LINE('Default       : changed=' || v_ch || ' unchanged=' || v_un);
    ROLLBACK;

    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_ch, p_unchanged => v_un);
    DBMS_OUTPUT.PUT_LINE('p_min_graded=3: changed=' || v_ch || ' unchanged=' || v_un);
    ROLLBACK;
END;
/

-- TEST: pr_course_report (positional, named, no argument)
EXEC pr_course_report('Computer Science');
EXEC pr_course_report(p_department => 'English');
EXEC pr_course_report;
