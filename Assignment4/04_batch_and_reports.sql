-- ============================================================================
-- SCRIPT  : 04_batch_and_reports.sql
-- PURPOSE : Phase 3 - Batch Processing and Reports with Cursors
-- MODULE  : AUCA Registrar Module
-- RULES   : R3, R5, R6, R7, R8, R9
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 3.1 PROCEDURE: pr_recalculate_all_gpas
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : Iterates over Active students and updates GPAs for students meeting
--            the minimum graded courses threshold.
-- Params   : p_min_graded IN NUMBER DEFAULT 1
--            p_changed    OUT NUMBER
--            p_unchanged  OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
)
IS
    CURSOR c_active_students IS
        SELECT student_id, first_name || ' ' || last_name AS student_name
        FROM students
        WHERE status = 'Active'
        ORDER BY student_id;

    v_graded_courses NUMBER;
    v_old_gpa        students.gpa%TYPE;
    v_new_gpa        students.gpa%TYPE;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    -- Cursor FOR loop over active students
    FOR stu_rec IN c_active_students LOOP
        -- Count graded enrollments for this student
        SELECT COUNT(*)
        INTO v_graded_courses
        FROM enrollments
        WHERE student_id = stu_rec.student_id
          AND score IS NOT NULL;

        -- Process GPA recalculation if eligible
        IF v_graded_courses >= p_min_graded THEN
            pr_recalculate_gpa(stu_rec.student_id, v_old_gpa, v_new_gpa);

            IF (v_old_gpa IS NULL AND v_new_gpa IS NOT NULL) OR 
               (v_old_gpa IS NOT NULL AND v_new_gpa IS NULL) OR 
               (v_old_gpa != v_new_gpa) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ----------------------------------------------------------------------------
-- 3.2 PROCEDURE: pr_course_report
-- ----------------------------------------------------------------------------
-- ============================================================================
-- PROCEDURE: pr_course_report
-- Purpose  : Generates formatted enrollment and grade distribution reports
--            using explicit and parameterized cursors.
-- Params   : p_department IN VARCHAR2 DEFAULT NULL
-- Rules    : R3, R6, R9
-- Author   : Iradukunda Diane  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_course_report(
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Explicit outer cursor over courses
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, department, instructor, max_students
        FROM courses
        WHERE (p_department IS NULL OR department = p_department)
        ORDER BY department, course_code;

    -- Parameterized inner cursor over enrollments for a given course
    CURSOR c_enrollments(cp_course_id courses.course_id%TYPE) IS
        SELECT score, grade, status
        FROM enrollments
        WHERE course_id = cp_course_id;

    v_course_rec c_courses%ROWTYPE;

    -- Per-course accumulators
    v_seats_left   NUMBER;
    v_graded_count NUMBER;
    v_score_sum    NUMBER;
    v_course_avg   NUMBER;
    v_cnt_a        NUMBER;
    v_cnt_b        NUMBER;
    v_cnt_c        NUMBER;
    v_cnt_d        NUMBER;
    v_cnt_f        NUMBER;

    -- Summary totals across the report
    v_tot_courses     NUMBER := 0;
    v_tot_graded      NUMBER := 0;
    v_dept_score_sum  NUMBER := 0;
    v_overall_avg     NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================================================================');
    DBMS_OUTPUT.PUT_LINE('AUCA REGISTRAR MODULE: COURSE PERFORMANCE & ENROLLMENT REPORT');
    IF p_department IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Department Filter: ' || p_department);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department Filter: ALL DEPARTMENTS');
    END IF;
    DBMS_OUTPUT.PUT_LINE('========================================================================================');

    -- Manual lifecycle for explicit outer cursor: OPEN
    OPEN c_courses;
    LOOP
        -- Manual lifecycle: FETCH
        FETCH c_courses INTO v_course_rec;
        EXIT WHEN c_courses%NOTFOUND;

        v_tot_courses := v_tot_courses + 1;

        -- Reset course accumulators
        v_seats_left   := fn_seats_left(v_course_rec.course_id);
        v_graded_count := 0;
        v_score_sum    := 0;
        v_cnt_a        := 0;
        v_cnt_b        := 0;
        v_cnt_c        := 0;
        v_cnt_d        := 0;
        v_cnt_f        := 0;

        -- Iterate through parameterized inner cursor
        FOR e_rec IN c_enrollments(v_course_rec.course_id) LOOP
            IF e_rec.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_score_sum    := v_score_sum + e_rec.score;

                -- Grade distribution using CASE statement
                CASE e_rec.grade
                    WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                    WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                    WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                    WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                    WHEN 'F' THEN v_cnt_f := v_cnt_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;

        -- Calculate course average
        IF v_graded_count > 0 THEN
            v_course_avg := ROUND(v_score_sum / v_graded_count, 1);
            v_tot_graded := v_tot_graded + v_graded_count;
            v_dept_score_sum := v_dept_score_sum + v_score_sum;
        ELSE
            v_course_avg := NULL;
        END IF;

        -- Print course details line
        DBMS_OUTPUT.PUT_LINE('Course: ' || RPAD(v_course_rec.course_code, 8) || 
                             ' - ' || RPAD(v_course_rec.course_name, 30) ||
                             ' | Inst: ' || RPAD(NVL(v_course_rec.instructor, 'TBD'), 18) ||
                             ' | Seats Left: ' || LPAD(NVL(TO_CHAR(v_seats_left), 'N/A'), 2));
        DBMS_OUTPUT.PUT_LINE('   Graded: ' || LPAD(v_graded_count, 2) || 
                             ' | Avg Score: ' || LPAD(NVL(TO_CHAR(v_course_avg, '990.0'), '  N/A '), 6) ||
                             ' | Distribution -> [A:' || v_cnt_a || ' B:' || v_cnt_b || 
                             ' C:' || v_cnt_c || ' D:' || v_cnt_d || ' F:' || v_cnt_f || ']');
        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------------------------------------');
    END LOOP;

    -- Manual lifecycle: CLOSE
    CLOSE c_courses;

    -- Department Summary Line
    IF v_tot_courses = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No courses found for the specified department criteria.');
    ELSE
        IF v_tot_graded > 0 THEN
            v_overall_avg := ROUND(v_dept_score_sum / v_tot_graded, 1);
        END IF;
        DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL:');
        DBMS_OUTPUT.PUT_LINE('  Total Courses Evaluated: ' || v_tot_courses);
        DBMS_OUTPUT.PUT_LINE('  Total Graded Submissions: ' || v_tot_graded);
        DBMS_OUTPUT.PUT_LINE('  Overall Department Average: ' || 
                             NVL(TO_CHAR(v_overall_avg, '990.0'), 'N/A'));
    END IF;
    DBMS_OUTPUT.PUT_LINE('========================================================================================' || CHR(10));
END pr_course_report;
/

-- ----------------------------------------------------------------------------
-- TEST DRIVER: Testing pr_recalculate_all_gpas and pr_course_report
-- ----------------------------------------------------------------------------
SET SERVEROUTPUT ON;

DECLARE
    v_chg   NUMBER;
    v_unchg NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('====================================================');
    DBMS_OUTPUT.PUT_LINE('TESTING TASK 3.1: pr_recalculate_all_gpas');
    DBMS_OUTPUT.PUT_LINE('====================================================');

    -- Test 1: Default call (p_min_graded = 1)
    pr_recalculate_all_gpas(p_changed => v_chg, p_unchanged => v_unchg);
    DBMS_OUTPUT.PUT_LINE('Run 1 (Default: min 1 graded course):');
    DBMS_OUTPUT.PUT_LINE('  Changed: ' || v_chg || ' | Unchanged: ' || v_unchg);

    -- Test 2: Named notation call (p_min_graded => 3)
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_chg, p_unchanged => v_unchg);
    DBMS_OUTPUT.PUT_LINE('Run 2 (Named Notation: p_min_graded => 3):');
    DBMS_OUTPUT.PUT_LINE('  Changed: ' || v_chg || ' | Unchanged: ' || v_unchg);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '====================================================');
    DBMS_OUTPUT.PUT_LINE('TESTING TASK 3.2: pr_course_report');
    DBMS_OUTPUT.PUT_LINE('====================================================');

    -- Call 1: Positional notation for 'Computer Science'
    DBMS_OUTPUT.PUT_LINE('--- Call 1: Positional Notation (''Computer Science'') ---');
    pr_course_report('Computer Science');

    -- Call 2: Named notation for 'English'
    DBMS_OUTPUT.PUT_LINE('--- Call 2: Named Notation (p_department => ''English'') ---');
    pr_course_report(p_department => 'English');

    -- Call 3: Default argument (All Departments)
    DBMS_OUTPUT.PUT_LINE('--- Call 3: Default Call (No Parameters) ---');
    pr_course_report;
    
    -- Rollback changes from GPA recalculations during test execution
    ROLLBACK;
END;
/
