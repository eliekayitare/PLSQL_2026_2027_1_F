-- PROCEDURE: pr_recalculate_all_gpas

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
)
IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
    v_graded_count NUMBER;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    FOR student_rec IN (
        SELECT student_id
        FROM students
        WHERE status = 'Active'
    )
    LOOP
        -- Count graded courses for this student
        SELECT COUNT(*)
        INTO v_graded_count
        FROM enrollments
        WHERE student_id = student_rec.student_id
          AND score IS NOT NULL;

        -- Recalculate only if minimum is met
        IF v_graded_count >= p_min_graded THEN

            pr_recalculate_gpa(
                student_rec.student_id,
                v_old_gpa,
                v_new_gpa
            );

            -- Count changed and unchanged GPAs
            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;

        END IF;
    END LOOP;
END;
/

SET SERVEROUTPUT ON;

DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('Students with GPA changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Students with GPA unchanged: ' || v_unchanged);
END;
/

ROLLBACK;


SET SERVEROUTPUT ON;

DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE(
        'Students with GPA changed: ' || v_changed
    );

    DBMS_OUTPUT.PUT_LINE(
        'Students with GPA unchanged: ' || v_unchanged
    );
END;
/

ROLLBACK;



-- PROCEDURE: pr_course_report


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

    CURSOR c_enrollments (
        cp_course_id courses.course_id%TYPE
    ) IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = cp_course_id;

    v_course_id courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;

    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;

    v_seats_left NUMBER;
    v_graded_count NUMBER;
    v_score_total NUMBER;
    v_average NUMBER;

    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;

    v_total_courses NUMBER := 0;
    v_total_graded NUMBER := 0;
    v_total_score NUMBER := 0;
    v_department_average NUMBER;

BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE(
        'COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS')
    );
    DBMS_OUTPUT.PUT_LINE('========================================');

    OPEN c_courses;

    LOOP
        FETCH c_courses
        INTO v_course_id, v_course_code, v_course_name, v_instructor;

        EXIT WHEN c_courses%NOTFOUND;

        v_total_courses := v_total_courses + 1;

        v_seats_left := fn_seats_left(v_course_id);

        v_graded_count := 0;
        v_score_total := 0;

        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        OPEN c_enrollments(v_course_id);

        LOOP
            FETCH c_enrollments INTO v_score, v_grade;

            EXIT WHEN c_enrollments%NOTFOUND;

            IF v_score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_score_total := v_score_total + v_score;

                CASE v_grade
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                END CASE;
            END IF;
        END LOOP;

        CLOSE c_enrollments;

        IF v_graded_count > 0 THEN
            v_average := ROUND(v_score_total / v_graded_count, 2);
        ELSE
            v_average := NULL;
        END IF;

        v_total_graded := v_total_graded + v_graded_count;
        v_total_score := v_total_score + v_score_total;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course_code || ' - ' || v_course_name
        );
        DBMS_OUTPUT.PUT_LINE(
            'Instructor: ' || NVL(v_instructor, 'N/A')
        );
        DBMS_OUTPUT.PUT_LINE('Seats left: ' || v_seats_left);
        DBMS_OUTPUT.PUT_LINE('Graded enrollments: ' || v_graded_count);
        DBMS_OUTPUT.PUT_LINE(
            'Average score: ' || NVL(TO_CHAR(v_average), 'N/A')
        );
        DBMS_OUTPUT.PUT_LINE(
            'Grades: A=' || v_a ||
            ', B=' || v_b ||
            ', C=' || v_c ||
            ', D=' || v_d ||
            ', F=' || v_f
        );
    END LOOP;

    CLOSE c_courses;

    IF v_total_graded > 0 THEN
        v_department_average :=
            ROUND(v_total_score / v_total_graded, 2);
    ELSE
        v_department_average := NULL;
    END IF;

    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL');
    DBMS_OUTPUT.PUT_LINE('Courses: ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Graded enrollments: ' || v_total_graded);
    DBMS_OUTPUT.PUT_LINE(
        'Overall average: ' ||
        NVL(TO_CHAR(v_department_average), 'N/A')
    );
    DBMS_OUTPUT.PUT_LINE('========================================');
END;
/


SET SERVEROUTPUT ON;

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