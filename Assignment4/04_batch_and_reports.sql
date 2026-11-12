-- ============================================================
-- Project : INSY 8311 - Assignment 4: Registrar Module
-- File    : 04_batch_and_reports.sql
-- Phase   : 3 - Batch processing and reports with cursors
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student who has
--            at least p_min_graded graded courses
-- Params   : p_min_graded IN  NUMBER DEFAULT 1
--            p_changed    OUT NUMBER  (how many GPAs changed)
--            p_unchanged  OUT NUMBER  (how many stayed the same)
-- Rules    : R7 (through pr_recalculate_gpa), R8, R9
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    c_active CONSTANT students.status%TYPE := 'Active';
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR rec IN (SELECT s.student_id
                FROM   students s
                WHERE  s.status = c_active
                AND   (SELECT COUNT(*)
                       FROM   enrollments e
                       WHERE  e.student_id = s.student_id
                       AND    e.score IS NOT NULL) >= p_min_graded
                ORDER  BY s.student_id)
    LOOP
        pr_recalculate_gpa(rec.student_id, v_old_gpa, v_new_gpa);

        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ============================================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints one line per course (instructor, seats left,
--            graded count, average, A/B/C/D/F distribution) and a
--            department total line
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
--            (NULL means all departments)
-- Rules    : R3 (seats through fn_seats_left), R6 (through
--            fn_letter_grade), R9. Read-only.
-- Author   : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
)
IS
    -- Outer cursor: the courses of the department
    CURSOR c_courses IS
        SELECT course_id, course_code, instructor, department
        FROM   courses
        WHERE  p_department IS NULL
        OR     department = p_department
        ORDER  BY department, course_code;

    -- Inner cursor with a parameter: the enrollments of one course
    CURSOR c_enrollments (p_course_id enrollments.course_id%TYPE) IS
        SELECT score
        FROM   enrollments
        WHERE  course_id = p_course_id;

    v_course        c_courses%ROWTYPE;
    v_enrolled      NUMBER;
    v_graded        NUMBER;
    v_score_sum     NUMBER;
    v_a             NUMBER;
    v_b             NUMBER;
    v_c             NUMBER;
    v_d             NUMBER;
    v_f             NUMBER;
    v_average_text  VARCHAR2(10);
    v_tot_courses   NUMBER := 0;
    v_tot_enrolled  NUMBER := 0;
    v_tot_graded    NUMBER := 0;
    v_tot_sum       NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Course report: ' || NVL(p_department, 'ALL DEPARTMENTS') || ' ===');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_enrolled  := 0;
        v_graded    := 0;
        v_score_sum := 0;
        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        FOR r IN c_enrollments(v_course.course_id) LOOP
            v_enrolled := v_enrolled + 1;

            IF r.score IS NOT NULL THEN
                v_graded    := v_graded + 1;
                v_score_sum := v_score_sum + r.score;

                CASE fn_letter_grade(r.score)
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    ELSE          v_f := v_f + 1;
                END CASE;
            END IF;
        END LOOP;

        v_average_text := CASE
                              WHEN v_graded > 0
                              THEN TO_CHAR(ROUND(v_score_sum / v_graded, 2), 'FM990.00')
                              ELSE 'n/a'
                          END;

        DBMS_OUTPUT.PUT_LINE(v_course.course_code
            || ' | ' || v_course.department
            || ' | ' || v_course.instructor
            || ' | seats left: ' || NVL(TO_CHAR(fn_seats_left(v_course.course_id)), 'n/a')
            || ' | graded: ' || v_graded
            || ' | avg: ' || v_average_text
            || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
            || ' D=' || v_d || ' F=' || v_f);

        v_tot_courses  := v_tot_courses + 1;
        v_tot_enrolled := v_tot_enrolled + v_enrolled;
        v_tot_graded   := v_tot_graded + v_graded;
        v_tot_sum      := v_tot_sum + v_score_sum;
    END LOOP;
    CLOSE c_courses;

    v_average_text := CASE
                          WHEN v_tot_graded > 0
                          THEN TO_CHAR(ROUND(v_tot_sum / v_tot_graded, 2), 'FM990.00')
                          ELSE 'n/a'
                      END;

    DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'ALL DEPARTMENTS')
        || ': ' || v_tot_courses || ' courses, ' || v_tot_enrolled || ' enrollments, '
        || v_tot_graded || ' graded, avg: ' || v_average_text);
END pr_course_report;
/

-- ------------------------------------------------------------
-- Test 3.1: pr_recalculate_all_gpas, called twice.
-- ROLLBACK after each call so both calls start from the same stored
-- GPAs and so Phase 4 still starts from the original data.
-- ------------------------------------------------------------
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    -- Call 1: default for p_min_graded (OUT parameters passed by name)
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Default (p_min_graded = 1): changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    ROLLBACK;

    -- Call 2: named notation
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Named (p_min_graded => 3): changed = ' || v_changed
                         || ', unchanged = ' || v_unchanged);
    ROLLBACK;
END;
/

-- ------------------------------------------------------------
-- Test 3.2: pr_course_report (positional, named, no argument)
-- ------------------------------------------------------------
BEGIN
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report;
END;
/
