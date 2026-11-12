-- ============================================================
-- File    : 04_batch_and_reports.sql
-- Phase   : 3 - Batch processing and reports with cursors
-- Author  : Marvin Sharangabo | ID: 29729
-- Course  : INSY 8311 - Database Development with PL/SQL
-- ============================================================
SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student who has
--            enough graded courses, and counts the results
-- Params   : p_min_graded IN  NUMBER (default 1)
--            p_changed    OUT NUMBER
--            p_unchanged  OUT NUMBER
-- Rules    : R7, R8 (through pr_recalculate_gpa), R9
-- Author   : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    v_graded  NUMBER;
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    -- Cursor FOR loop: one turn per Active student
    FOR r_student IN (SELECT student_id
                      FROM   students
                      WHERE  status = 'Active'
                      ORDER  BY student_id)
    LOOP
        -- How many graded courses does this student have?
        SELECT COUNT(*) INTO v_graded
        FROM   enrollments
        WHERE  student_id = r_student.student_id
        AND    score IS NOT NULL;

        IF v_graded >= p_min_graded THEN
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

            IF v_new_gpa <> v_old_gpa THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints a report of the courses of one department
--            (or of all departments) with seats, averages and grades
-- Params   : p_department IN courses.department%TYPE
--            (default NULL = all departments)
-- Rules    : R3 (fn_seats_left), R6 (fn_letter_grade), R9
-- Author   : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
)
IS
    -- Outer cursor: the courses of the department (all if NULL)
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
        FROM   courses
        WHERE  department = p_department
        OR     p_department IS NULL
        ORDER  BY course_code;

    -- Inner cursor with a parameter: the enrollments of one course
    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score
        FROM   enrollments
        WHERE  course_id = p_course_id;

    v_course c_courses%ROWTYPE;

    -- Counters for one course
    v_graded NUMBER;
    v_sum    NUMBER;
    v_a      NUMBER;
    v_b      NUMBER;
    v_c      NUMBER;
    v_d      NUMBER;
    v_f      NUMBER;

    -- Counters for the whole department
    v_total_courses NUMBER := 0;
    v_total_graded  NUMBER := 0;
    v_total_sum     NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: '
                         || NVL(p_department, 'All departments') || ' =====');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        -- Start every course from zero
        v_graded := 0;
        v_sum    := 0;
        v_a := 0;  v_b := 0;  v_c := 0;  v_d := 0;  v_f := 0;

        -- Inner loop: go through the enrollments of this course
        FOR r_enr IN c_enrollments(v_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN
                v_graded := v_graded + 1;
                v_sum    := v_sum + r_enr.score;

                CASE fn_letter_grade(r_enr.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    ELSE          v_f := v_f + 1;
                END CASE;
            END IF;
        END LOOP;

        -- Print the course
        DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('   Instructor : ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('   Seats left : ' || fn_seats_left(v_course.course_id));
        DBMS_OUTPUT.PUT_LINE('   Graded     : ' || v_graded);

        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('   Average    : ' || ROUND(v_sum / v_graded, 2));
        ELSE
            DBMS_OUTPUT.PUT_LINE('   Average    : no graded scores');
        END IF;

        DBMS_OUTPUT.PUT_LINE('   Grades     : A=' || v_a || '  B=' || v_b
                             || '  C=' || v_c || '  D=' || v_d || '  F=' || v_f);

        -- Add this course to the department totals
        v_total_courses := v_total_courses + 1;
        v_total_graded  := v_total_graded + v_graded;
        v_total_sum     := v_total_sum + v_sum;
    END LOOP;
    CLOSE c_courses;

    -- Department total line
    IF v_total_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_total_courses || ' courses, '
                             || v_total_graded || ' graded, average '
                             || ROUND(v_total_sum / v_total_graded, 2));
    ELSE
        DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_total_courses
                             || ' courses, no graded scores');
    END IF;
END pr_course_report;
/

-- ------------------------------------------------------------
-- Test 3.1: call pr_recalculate_all_gpas twice.
-- The caller rolls back after each call, so both calls start
-- from the same data and nothing is saved.
-- ------------------------------------------------------------
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    -- Call 1: default p_min_graded (1)
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    ROLLBACK;

    -- Call 2: named notation, at least 3 graded courses
    pr_recalculate_all_gpas(p_min_graded => 3,
                            p_changed    => v_changed,
                            p_unchanged  => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Min 3 graded          : changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    ROLLBACK;
END;
/

-- ------------------------------------------------------------
-- Test 3.2: call pr_course_report three ways
-- ------------------------------------------------------------
BEGIN
    pr_course_report('Computer Science');           -- positional notation
    DBMS_OUTPUT.PUT_LINE(' ');
    pr_course_report(p_department => 'English');    -- named notation
    DBMS_OUTPUT.PUT_LINE(' ');
    pr_course_report;                               -- no argument: all departments
END;
/