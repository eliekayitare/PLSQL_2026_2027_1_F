
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : Recalculate GPAs for Active students
--           who have at least the minimum number
--           of graded courses.
-- Params  : p_min_graded IN NUMBER DEFAULT 1
--           p_changed OUT NUMBER
--           p_unchanged OUT NUMBER
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;

BEGIN
    -- Initialize the counters
    p_changed := 0;
    p_unchanged := 0;

    -- Process Active students who meet the graded-course minimum
    FOR rec IN (
        SELECT s.student_id
        FROM students s
        WHERE s.status = 'Active'
          AND (
              SELECT COUNT(*)
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.score IS NOT NULL
          ) >= p_min_graded
    )
    LOOP
        -- Recalculate the student's GPA
        pr_recalculate_gpa(
            p_student_id => rec.student_id,
            p_old_gpa    => v_old_gpa,
            p_new_gpa    => v_new_gpa
        );

        -- Count changed and unchanged GPAs
        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;

    END LOOP;

END pr_recalculate_all_gpas;
/

SET SERVEROUTPUT ON;

DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    -- Test 1: Use the default minimum (1)
    pr_recalculate_all_gpas(
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('DEFAULT MINIMUM (1)');
    DBMS_OUTPUT.PUT_LINE('Changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Unchanged: ' || v_unchanged);

    -- Test 2: Require at least 3 graded courses
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed   => v_changed,
        p_unchanged => v_unchanged
    );

    DBMS_OUTPUT.PUT_LINE('MINIMUM 3 GRADED COURSES');
    DBMS_OUTPUT.PUT_LINE('Changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Unchanged: ' || v_unchanged);
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : Display a report for courses in a
--           selected department or all departments.
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Returns : No return value; displays report using
--           DBMS_OUTPUT.
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Explicit outer cursor for courses
    CURSOR c_courses IS
        SELECT course_id,
               course_code,
               course_name,
               instructor,
               department
        FROM courses
        WHERE p_department IS NULL
           OR UPPER(department) = UPPER(p_department)
        ORDER BY department, course_code;

    -- Parameterized inner cursor for graded enrollments
    CURSOR c_scores (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM enrollments
        WHERE course_id = p_course_id
          AND score IS NOT NULL;

    -- Course information
    v_course_id  courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_department courses.department%TYPE;

    -- Per-course calculations
    v_seats_left NUMBER;
    v_graded NUMBER := 0;
    v_total_score NUMBER := 0;
    v_average NUMBER;

    v_A NUMBER := 0;
    v_B NUMBER := 0;
    v_C NUMBER := 0;
    v_D NUMBER := 0;
    v_F NUMBER := 0;

    -- Department totals
    v_total_courses NUMBER := 0;
    v_total_graded NUMBER := 0;
    v_department_score NUMBER := 0;
    v_department_average NUMBER;

    v_total_A NUMBER := 0;
    v_total_B NUMBER := 0;
    v_total_C NUMBER := 0;
    v_total_D NUMBER := 0;
    v_total_F NUMBER := 0;

BEGIN
    DBMS_OUTPUT.PUT_LINE('==========================================');
    DBMS_OUTPUT.PUT_LINE('             COURSE REPORT');
    DBMS_OUTPUT.PUT_LINE('Department: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('==========================================');

    -- Open the explicit outer cursor
    OPEN c_courses;

    LOOP
        FETCH c_courses
        INTO v_course_id,
             v_course_code,
             v_course_name,
             v_instructor,
             v_department;

        EXIT WHEN c_courses%NOTFOUND;

        -- Reset per-course values
        v_graded := 0;
        v_total_score := 0;
        v_average := NULL;

        v_A := 0;
        v_B := 0;
        v_C := 0;
        v_D := 0;
        v_F := 0;

        -- Get available seats using the existing function
        v_seats_left := fn_seats_left(v_course_id);

        -- Process graded enrollments for this course
        FOR rec IN c_scores(v_course_id)
        LOOP
            v_graded := v_graded + 1;
            v_total_score := v_total_score + rec.score;

            -- Count each letter grade using CASE
            CASE fn_letter_grade(rec.score)
                WHEN 'A' THEN v_A := v_A + 1;
                WHEN 'B' THEN v_B := v_B + 1;
                WHEN 'C' THEN v_C := v_C + 1;
                WHEN 'D' THEN v_D := v_D + 1;
                WHEN 'F' THEN v_F := v_F + 1;
            END CASE;
        END LOOP;

        -- Calculate course average
        IF v_graded > 0 THEN
            v_average := ROUND(v_total_score / v_graded, 2);
        END IF;

        -- Display course information
        DBMS_OUTPUT.PUT_LINE('------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Course Code : ' || v_course_code);
        DBMS_OUTPUT.PUT_LINE('Course Name : ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor  : ' || NVL(v_instructor, 'Not assigned'));
        DBMS_OUTPUT.PUT_LINE('Department  : ' || v_department);
        DBMS_OUTPUT.PUT_LINE('Seats Left  : ' || v_seats_left);
        DBMS_OUTPUT.PUT_LINE('Graded      : ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Average     : ' || NVL(TO_CHAR(v_average), 'N/A'));
        DBMS_OUTPUT.PUT_LINE(
            'Grades      : A=' || v_A ||
            ', B=' || v_B ||
            ', C=' || v_C ||
            ', D=' || v_D ||
            ', F=' || v_F
        );

        -- Add course values to department totals
        v_total_courses := v_total_courses + 1;
        v_total_graded := v_total_graded + v_graded;
        v_department_score := v_department_score + v_total_score;

        v_total_A := v_total_A + v_A;
        v_total_B := v_total_B + v_B;
        v_total_C := v_total_C + v_C;
        v_total_D := v_total_D + v_D;
        v_total_F := v_total_F + v_F;

    END LOOP;

    -- Close the explicit outer cursor
    CLOSE c_courses;

    -- Calculate department average
    IF v_total_graded > 0 THEN
        v_department_average :=
            ROUND(v_department_score / v_total_graded, 2);
    END IF;

    -- Display department totals
    DBMS_OUTPUT.PUT_LINE('==========================================');
    DBMS_OUTPUT.PUT_LINE('          DEPARTMENT TOTAL');
    DBMS_OUTPUT.PUT_LINE('Courses     : ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Graded      : ' || v_total_graded);
    DBMS_OUTPUT.PUT_LINE(
        'Average     : ' ||
        NVL(TO_CHAR(v_department_average), 'N/A')
    );
    DBMS_OUTPUT.PUT_LINE(
        'Grades      : A=' || v_total_A ||
        ', B=' || v_total_B ||
        ', C=' || v_total_C ||
        ', D=' || v_total_D ||
        ', F=' || v_total_F
    );
    DBMS_OUTPUT.PUT_LINE('==========================================');

EXCEPTION
    WHEN OTHERS THEN
        IF c_courses%ISOPEN THEN
            CLOSE c_courses;
        END IF;

        DBMS_OUTPUT.PUT_LINE('Report error: ' || SQLERRM);
END pr_course_report;
/
