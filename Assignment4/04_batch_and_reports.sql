
-- ===========================================
-- AUCA INSY 8311 - ASSIGNMENT 4
-- PHASE 3: BATCH PROCESSING AND REPORTS
-- Student: Dushimimana Rukundo Bless
-- ID: 20251SEN476
-- ===========================================


-- 1. PROCEDURE: pr_recalculate_all_gpas
-- Purpose: Recalculates GPA for active students who meet
--          the minimum number of graded courses.
-- Parameters:
--   p_min_graded IN NUMBER DEFAULT 1
--   p_changed OUT NUMBER
--   p_unchanged OUT NUMBER
-- Rules: R7, R8

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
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
    p_changed := 0;
    p_unchanged := 0;

    FOR r_student IN c_students LOOP
        pr_recalculate_gpa(
            r_student.student_id,
            v_old_gpa,
            v_new_gpa
        );

        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('GPAs changed: ' || p_changed);
    DBMS_OUTPUT.PUT_LINE('GPAs unchanged: ' || p_unchanged);
END;
/


-- 2. PROCEDURE: pr_course_report
-- Purpose: Displays enrollment and grade statistics by course.
-- Parameter:
--   p_department IN VARCHAR2 DEFAULT NULL
-- NULL means all departments.
-- Uses an explicit outer cursor and a parameterized inner cursor.

CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    CURSOR c_courses IS
        SELECT course_id,
               course_code,
               course_name,
               instructor,
               department
        FROM courses
        WHERE p_department IS NULL
           OR department = p_department
        ORDER BY department, course_code;

    CURSOR c_enrollments (
        cp_course_id courses.course_id%TYPE
    ) IS
        SELECT enrollment_id, score, grade
        FROM enrollments
        WHERE course_id = cp_course_id;

    v_course_id courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_department courses.department%TYPE;

    v_graded_count NUMBER;
    v_total_enrollments NUMBER;
    v_score_total NUMBER;
    v_average NUMBER;

    v_a_count NUMBER;
    v_b_count NUMBER;
    v_c_count NUMBER;
    v_d_count NUMBER;
    v_f_count NUMBER;

    v_department_courses NUMBER := 0;
    v_department_enrollments NUMBER := 0;
    v_department_graded NUMBER := 0;
BEGIN
    OPEN c_courses;

    LOOP
        FETCH c_courses
        INTO v_course_id,
             v_course_code,
             v_course_name,
             v_instructor,
             v_department;

        EXIT WHEN c_courses%NOTFOUND;

        v_graded_count := 0;
        v_total_enrollments := 0;
        v_score_total := 0;

        v_a_count := 0;
        v_b_count := 0;
        v_c_count := 0;
        v_d_count := 0;
        v_f_count := 0;

        DBMS_OUTPUT.PUT_LINE('--------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Course: ' || v_course_code || ' - ' || v_course_name
        );
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);

        FOR r_enrollment IN c_enrollments(v_course_id) LOOP
            v_total_enrollments := v_total_enrollments + 1;

            IF r_enrollment.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_score_total := v_score_total + r_enrollment.score;

                CASE
                    WHEN r_enrollment.grade = 'A' THEN
                        v_a_count := v_a_count + 1;
                    WHEN r_enrollment.grade = 'B' THEN
                        v_b_count := v_b_count + 1;
                    WHEN r_enrollment.grade = 'C' THEN
                        v_c_count := v_c_count + 1;
                    WHEN r_enrollment.grade = 'D' THEN
                        v_d_count := v_d_count + 1;
                    ELSE
                        v_f_count := v_f_count + 1;
                END CASE;
            END IF;
        END LOOP;

        IF v_graded_count > 0 THEN
            v_average := ROUND(v_score_total / v_graded_count, 2);
        ELSE
            v_average := NULL;
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'Seats left: ' || fn_seats_left(v_course_id)
        );
        DBMS_OUTPUT.PUT_LINE(
            'Total enrollments: ' || v_total_enrollments
        );
        DBMS_OUTPUT.PUT_LINE(
            'Graded enrollments: ' || v_graded_count
        );
        DBMS_OUTPUT.PUT_LINE(
            'Average score: ' || NVL(TO_CHAR(v_average), 'N/A')
        );
        DBMS_OUTPUT.PUT_LINE(
            'Grades A/B/C/D/F: ' ||
            v_a_count || '/' ||
            v_b_count || '/' ||
            v_c_count || '/' ||
            v_d_count || '/' ||
            v_f_count
        );

        v_department_courses := v_department_courses + 1;
        v_department_enrollments :=
            v_department_enrollments + v_total_enrollments;
        v_department_graded :=
            v_department_graded + v_graded_count;
    END LOOP;

    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('================================');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT REPORT TOTAL');
    DBMS_OUTPUT.PUT_LINE(
        'Courses: ' || v_department_courses
    );
    DBMS_OUTPUT.PUT_LINE(
        'Enrollments: ' || v_department_enrollments
    );
    DBMS_OUTPUT.PUT_LINE(
        'Graded enrollments: ' || v_department_graded
    );
    DBMS_OUTPUT.PUT_LINE('================================');
END;
/
