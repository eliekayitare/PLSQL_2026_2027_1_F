-- ============================================================================
-- File   : 04_batch_and_reports.sql
-- Purpose: Phase 3 - Batch GPA recalculation and department course reports
-- Rules  : R3, R6, R7, R8, R9
-- Author : Elissa Tuyumvire  ID: 29736
-- ============================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : Batch-recalculates GPAs for Active students meeting min graded count
-- Params   : p_min_graded IN  NUMBER DEFAULT 1,
--            p_changed    OUT NUMBER,
--            p_unchanged  OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) IS
    CURSOR c_active_students IS
        SELECT s.student_id
          FROM students s
         WHERE s.status = 'Active'
           AND (SELECT COUNT(*)
                  FROM enrollments e
                 WHERE e.student_id = s.student_id
                   AND e.score IS NOT NULL) >= p_min_graded
         ORDER BY s.student_id;

    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r_stu IN c_active_students LOOP
        pr_recalculate_gpa(r_stu.student_id, v_old_gpa, v_new_gpa);

        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ============================================================================
-- PROCEDURE: pr_course_report
-- Purpose  : Prints per-course enrollment, average, and grade distribution report
-- Params   : p_department IN departments.department_name%TYPE DEFAULT NULL
-- Rules    : R3, R6, R9
-- Author   : Elissa Tuyumvire  ID: 29736
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN departments.department_name%TYPE DEFAULT NULL
) IS
    -- Explicit outer cursor over courses in the requested department (or all)
    CURSOR c_courses IS
        SELECT c.course_id,
               c.course_code,
               c.course_name,
               NVL(d.department_name, 'Unassigned') AS department_name,
               NVL(emp.first_name || ' ' || emp.last_name, 'TBA') AS instructor_name
          FROM courses c
          LEFT JOIN departments d
            ON c.department_id = d.department_id
          LEFT JOIN employees emp
            ON c.instructor_id = emp.employee_id
         WHERE p_department IS NULL
            OR UPPER(d.department_name) = UPPER(p_department)
         ORDER BY c.course_code;

    -- Parameterized inner cursor over a single course's enrollments
    CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
        SELECT score,
               grade
          FROM enrollments
         WHERE course_id = p_course_id;

    v_course         c_courses%ROWTYPE;
    v_seats_left     NUMBER;
    v_graded_cnt     NUMBER;
    v_score_sum      NUMBER;
    v_avg_score      NUMBER;
    v_letter         VARCHAR2(2);
    v_cnt_a          NUMBER;
    v_cnt_b          NUMBER;
    v_cnt_c          NUMBER;
    v_cnt_d          NUMBER;
    v_cnt_f          NUMBER;

    -- Department total accumulators
    v_tot_courses    NUMBER := 0;
    v_tot_seats_left NUMBER := 0;
    v_tot_graded     NUMBER := 0;
    v_tot_score_sum  NUMBER := 0;
    v_tot_avg        NUMBER;
    v_tot_a          NUMBER := 0;
    v_tot_b          NUMBER := 0;
    v_tot_c          NUMBER := 0;
    v_tot_d          NUMBER := 0;
    v_tot_f          NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================================================');
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - DEPARTMENT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('================================================================================');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_seats_left := fn_seats_left(v_course.course_id);
        v_graded_cnt := 0;
        v_score_sum  := 0;
        v_cnt_a      := 0;
        v_cnt_b      := 0;
        v_cnt_c      := 0;
        v_cnt_d      := 0;
        v_cnt_f      := 0;

        FOR r_enr IN c_enrollments(v_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN
                v_graded_cnt := v_graded_cnt + 1;
                v_score_sum  := v_score_sum + r_enr.score;
                v_letter     := NVL(r_enr.grade, fn_letter_grade(r_enr.score));

                CASE v_letter
                    WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                    WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                    WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                    WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                    WHEN 'F' THEN v_cnt_f := v_cnt_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;

        IF v_graded_cnt > 0 THEN
            v_avg_score := ROUND(v_score_sum / v_graded_cnt, 2);
        ELSE
            v_avg_score := NULL;
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            v_course.course_code || ' - ' || v_course.course_name ||
            ' | Instructor: ' || v_course.instructor_name ||
            ' | Seats Left: ' || v_seats_left ||
            ' | Graded: ' || v_graded_cnt ||
            ' | Avg: ' || NVL(TO_CHAR(v_avg_score, 'FM990.00'), 'N/A') ||
            ' | Grades [A:' || v_cnt_a || ' B:' || v_cnt_b ||
            ' C:' || v_cnt_c || ' D:' || v_cnt_d || ' F:' || v_cnt_f || ']'
        );

        v_tot_courses    := v_tot_courses + 1;
        v_tot_seats_left := v_tot_seats_left + NVL(v_seats_left, 0);
        v_tot_graded     := v_tot_graded + v_graded_cnt;
        v_tot_score_sum  := v_tot_score_sum + v_score_sum;
        v_tot_a          := v_tot_a + v_cnt_a;
        v_tot_b          := v_tot_b + v_cnt_b;
        v_tot_c          := v_tot_c + v_cnt_c;
        v_tot_d          := v_tot_d + v_cnt_d;
        v_tot_f          := v_tot_f + v_cnt_f;
    END LOOP;
    CLOSE c_courses;

    IF v_tot_graded > 0 THEN
        v_tot_avg := ROUND(v_tot_score_sum / v_tot_graded, 2);
    ELSE
        v_tot_avg := NULL;
    END IF;

    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE(
        'DEPARTMENT TOTAL (' || NVL(p_department, 'ALL') || '): ' ||
        v_tot_courses || ' courses | Seats Left: ' || v_tot_seats_left ||
        ' | Graded: ' || v_tot_graded ||
        ' | Avg: ' || NVL(TO_CHAR(v_tot_avg, 'FM990.00'), 'N/A') ||
        ' | Grades [A:' || v_tot_a || ' B:' || v_tot_b ||
        ' C:' || v_tot_c || ' D:' || v_tot_d || ' F:' || v_tot_f || ']'
    );
    DBMS_OUTPUT.PUT_LINE('================================================================================');
END pr_course_report;
/

-- ----------------------------------------------------------------------------
-- Verification Block for Phase 3 
-- ----------------------------------------------------------------------------
DECLARE
    v_changed   NUMBER;
    v_unchanged NUMBER;
BEGIN
    -- 1. Call pr_recalculate_all_gpas with default (p_min_graded = 1)
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Batch GPA (default p_min_graded=1) -> Changed: ' || v_changed || ', Unchanged: ' || v_unchanged);
    ROLLBACK;

    -- 2. Call pr_recalculate_all_gpas with named notation (p_min_graded => 3)
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Batch GPA (named p_min_graded=>3)  -> Changed: ' || v_changed || ', Unchanged: ' || v_unchanged);
    ROLLBACK;

    -- 3. Call pr_course_report: positional, named, and no argument
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report();
END;
/