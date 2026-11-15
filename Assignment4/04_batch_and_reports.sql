
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : Recalculates GPA for eligible active students
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed OUT NUMBER,
--           p_unchanged OUT NUMBER
-- Rules   : R7, R8, R9

-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas
(
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_graded_count NUMBER;
    v_old_gpa      students.gpa%TYPE;
    v_new_gpa      students.gpa%TYPE;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    -- Loop through all Active students
    FOR student_rec IN
    (
        SELECT student_id
        FROM students
        WHERE status = 'Active'
    )
    LOOP
        -- Count the student's graded courses
        SELECT COUNT(*)
        INTO v_graded_count
        FROM enrollments
        WHERE student_id = student_rec.student_id
          AND score IS NOT NULL;

        -- Process only students meeting the minimum
        IF v_graded_count >= p_min_graded THEN

            -- Recalculate the student's GPA
            pr_recalculate_gpa(
                student_rec.student_id,
                v_old_gpa,
                v_new_gpa
            );

            -- Count whether the GPA changed
            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;

        END IF;
    END LOOP;
END;
/
SELECT object_name, status
FROM user_objects
WHERE object_name = 'PR_RECALCULATE_ALL_GPAS'
AND object_type = 'PROCEDURE';

SET SERVEROUTPUT ON;

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('Students changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Students unchanged: ' || v_unchanged);
END;
/

SET SERVEROUTPUT ON;

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('Students changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Students unchanged: ' || v_unchanged);
END;
/
SET SERVEROUTPUT ON;

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('Students changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Students unchanged: ' || v_unchanged);
END;
/
SET SERVEROUTPUT ON;

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('Students changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Students unchanged: ' || v_unchanged);
END;
/
DESC COURSES;
DESC DEPARTMENTS;

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : Displays course and grade reports
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Rules   : R6, R7, R9
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_course_report
(
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Variables for course information
    v_course_id   courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor  courses.instructor%TYPE;
    v_department  courses.department%TYPE;

    -- Variables for enrollment information
    v_score       enrollments.score%TYPE;
    v_grade       enrollments.grade%TYPE;

    -- Course statistics
    v_seats_left  NUMBER;
    v_enrolled    NUMBER;
    v_graded      NUMBER;
    v_total_score NUMBER;
    v_average     NUMBER;

    -- Grade distribution
    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;

    -- Department totals
    v_total_courses    NUMBER := 0;
    v_total_enrolled   NUMBER := 0;
    v_total_graded     NUMBER := 0;
    v_total_a          NUMBER := 0;
    v_total_b          NUMBER := 0;
    v_total_c          NUMBER := 0;
    v_total_d          NUMBER := 0;
    v_total_f          NUMBER := 0;

    -- Explicit outer cursor
    CURSOR c_courses IS
        SELECT course_id,
               course_code,
               course_name,
               instructor,
               department
        FROM courses
        WHERE p_department IS NULL
           OR UPPER(TRIM(department)) =
              UPPER(TRIM(p_department))
        ORDER BY department, course_code;

    -- Parameterized inner cursor
    CURSOR c_enrollments
    (
        p_course_id courses.course_id%TYPE
    )
    IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = 'Active';

BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('          AUCA COURSE REPORT');
    DBMS_OUTPUT.PUT_LINE('========================================');

    IF p_department IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('Department: ALL DEPARTMENTS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department: ' || p_department);
    END IF;

    DBMS_OUTPUT.PUT_LINE('========================================');

    -- Open the outer cursor
    OPEN c_courses;

    LOOP
        -- Fetch one course
        FETCH c_courses INTO
            v_course_id,
            v_course_code,
            v_course_name,
            v_instructor,
            v_department;

        EXIT WHEN c_courses%NOTFOUND;

        -- Reset course statistics
        v_enrolled := 0;
        v_graded := 0;
        v_total_score := 0;

        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        -- Calculate available seats
        v_seats_left := fn_seats_left(v_course_id);

        -- Open inner cursor for this course
        OPEN c_enrollments(v_course_id);

        LOOP
            -- Fetch enrollment information
            FETCH c_enrollments INTO v_score, v_grade;

            EXIT WHEN c_enrollments%NOTFOUND;

            v_enrolled := v_enrolled + 1;

            -- Process only graded enrollments
            IF v_score IS NOT NULL THEN

                v_graded := v_graded + 1;
                v_total_score := v_total_score + v_score;

                -- Grade distribution using CASE
                CASE
                    WHEN v_score >= 90 THEN
                        v_a := v_a + 1;

                    WHEN v_score >= 80 THEN
                        v_b := v_b + 1;

                    WHEN v_score >= 70 THEN
                        v_c := v_c + 1;

                    WHEN v_score >= 60 THEN
                        v_d := v_d + 1;

                    ELSE
                        v_f := v_f + 1;
                END CASE;

            END IF;

        END LOOP;

        -- Close inner cursor
        CLOSE c_enrollments;

        -- Calculate average score
        IF v_graded > 0 THEN
            v_average := ROUND(v_total_score / v_graded, 2);
        ELSE
            v_average := NULL;
        END IF;

        -- Display course report
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('Course Code: ' || v_course_code);
        DBMS_OUTPUT.PUT_LINE('Course Name: ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
        DBMS_OUTPUT.PUT_LINE('Seats Left: ' || v_seats_left);
        DBMS_OUTPUT.PUT_LINE('Active Enrollments: ' || v_enrolled);
        DBMS_OUTPUT.PUT_LINE('Number Graded: ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Average Score: ' ||
            NVL(TO_CHAR(v_average), 'No grades'));

        DBMS_OUTPUT.PUT_LINE('Grade Distribution:');
        DBMS_OUTPUT.PUT_LINE('A: ' || v_a);
        DBMS_OUTPUT.PUT_LINE('B: ' || v_b);
        DBMS_OUTPUT.PUT_LINE('C: ' || v_c);
        DBMS_OUTPUT.PUT_LINE('D: ' || v_d);
        DBMS_OUTPUT.PUT_LINE('F: ' || v_f);

        DBMS_OUTPUT.PUT_LINE('----------------------------------------');

        -- Update department totals
        v_total_courses := v_total_courses + 1;
        v_total_enrolled := v_total_enrolled + v_enrolled;
        v_total_graded := v_total_graded + v_graded;

        v_total_a := v_total_a + v_a;
        v_total_b := v_total_b + v_b;
        v_total_c := v_total_c + v_c;
        v_total_d := v_total_d + v_d;
        v_total_f := v_total_f + v_f;

    END LOOP;

    -- Close outer cursor
    CLOSE c_courses;

    -- Display department totals
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('========================================');
    DBMS_OUTPUT.PUT_LINE('          DEPARTMENT TOTALS');
    DBMS_OUTPUT.PUT_LINE('========================================');

    DBMS_OUTPUT.PUT_LINE('Total Courses: ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Total Active Enrollments: ' || v_total_enrolled);
    DBMS_OUTPUT.PUT_LINE('Total Graded: ' || v_total_graded);

    DBMS_OUTPUT.PUT_LINE('Total Grade Distribution:');
    DBMS_OUTPUT.PUT_LINE('A: ' || v_total_a);
    DBMS_OUTPUT.PUT_LINE('B: ' || v_total_b);
    DBMS_OUTPUT.PUT_LINE('C: ' || v_total_c);
    DBMS_OUTPUT.PUT_LINE('D: ' || v_total_d);
    DBMS_OUTPUT.PUT_LINE('F: ' || v_total_f);

    DBMS_OUTPUT.PUT_LINE('========================================');

END;
/
SELECT object_name, status
FROM user_objects
WHERE object_name = 'PR_COURSE_REPORT'
AND object_type = 'PROCEDURE';

SET SERVEROUTPUT ON;
BEGIN
    pr_course_report('Computer Science');
END;
/
SET SERVEROUTPUT ON;
BEGIN
    pr_course_report(
        p_department => 'English'
    );
END;
/
SET SERVEROUTPUT ON;
BEGIN
    pr_course_report;
END;
/

