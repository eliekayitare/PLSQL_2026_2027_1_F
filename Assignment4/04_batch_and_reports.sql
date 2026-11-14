-- =============================================================================
-- SCRIPT  : 04_batch_and_reports.sql
-- PURPOSE : Phase 3 - Batch Processing & Reporting Cursors
-- RULES   : R7, R8, R9
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

-- =============================================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : Batch recalculates GPAs for active students with min graded courses
-- Params   : p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed   OUT NUMBER,
    p_unchanged OUT NUMBER
) IS
    v_old_gpa    STUDENTS.gpa%TYPE;
    v_new_gpa    STUDENTS.gpa%TYPE;
    v_graded_cnt NUMBER;
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r_student IN (
        SELECT student_id 
        FROM STUDENTS 
        WHERE status = 'Active'
    ) LOOP
        SELECT COUNT(*)
        INTO v_graded_cnt
        FROM ENROLLMENTS
        WHERE student_id = r_student.student_id 
          AND score IS NOT NULL;

        IF v_graded_cnt >= p_min_graded THEN
            pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

            IF v_old_gpa IS NULL OR v_new_gpa <> v_old_gpa THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- Verification Call for pr_recalculate_all_gpas
SET SERVEROUTPUT ON;
DECLARE
    v_chg   NUMBER;
    v_unchg NUMBER;
BEGIN
    -- Call 1: Default positional parameter (p_min_graded = 1)
    pr_recalculate_all_gpas(1, v_chg, v_unchg);
    DBMS_OUTPUT.PUT_LINE('Default Call (>=1 graded): Changed = ' || v_chg || ', Unchanged = ' || v_unchg);

    -- Call 2: Named notation (p_min_graded => 3)
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_chg, p_unchanged => v_unchg);
    DBMS_OUTPUT.PUT_LINE('Named Call (>=3 graded)   : Changed = ' || v_chg || ', Unchanged = ' || v_unchg);
END;
/

-- =============================================================================
-- PROCEDURE: pr_course_report
-- Purpose  : Generates formatted department course report using explicit cursors
-- Params   : p_department IN VARCHAR2 DEFAULT NULL
-- Rules    : R6, R9
-- Author   : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
) IS
    -- Outer explicit cursor for courses
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, department
        FROM COURSES
        WHERE p_department IS NULL OR department = p_department
        ORDER BY course_code;

    -- Inner explicit parameterized cursor for enrollments
    CURSOR c_enrollments (cp_course_id NUMBER) IS
        SELECT score, grade
        FROM ENROLLMENTS
        WHERE course_id = cp_course_id;

    r_course c_courses%ROWTYPE;
    r_enroll c_enrollments%ROWTYPE;

    v_seats_left   NUMBER;
    v_graded_cnt   NUMBER;
    v_score_sum    NUMBER;
    v_avg_score    NUMBER;
    
    -- Grade distribution counters
    v_cnt_a NUMBER; v_cnt_b NUMBER; v_cnt_c NUMBER; v_cnt_d NUMBER; v_cnt_f NUMBER;

    -- Department totals
    v_dept_courses NUMBER := 0;
    v_dept_graded  NUMBER := 0;
    v_dept_sum     NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================================================');
    DBMS_OUTPUT.PUT_LINE('COURSE ENROLLMENT REPORT - DEPARTMENT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('================================================================================');

    OPEN c_courses;
    LOOP
        FETCH c_courses INTO r_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_dept_courses := v_dept_courses + 1;
        v_seats_left   := fn_seats_left(r_course.course_id);
        v_graded_cnt   := 0;
        v_score_sum    := 0;
        v_cnt_a := 0; v_cnt_b := 0; v_cnt_c := 0; v_cnt_d := 0; v_cnt_f := 0;

        OPEN c_enrollments(r_course.course_id);
        LOOP
            FETCH c_enrollments INTO r_enroll;
            EXIT WHEN c_enrollments%NOTFOUND;

            IF r_enroll.score IS NOT NULL THEN
                v_graded_cnt := v_graded_cnt + 1;
                v_score_sum  := v_score_sum + r_enroll.score;

                CASE r_enroll.grade
                    WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                    WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                    WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                    WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                    WHEN 'F' THEN v_cnt_f := v_cnt_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
        END LOOP;
        CLOSE c_enrollments;

        v_dept_graded := v_dept_graded + v_graded_cnt;
        v_dept_sum    := v_dept_sum + v_score_sum;

        IF v_graded_cnt > 0 THEN
            v_avg_score := ROUND(v_score_sum / v_graded_cnt, 2);
        ELSE
            v_avg_score := NULL;
        END IF;

        DBMS_OUTPUT.PUT_LINE('Course     : ' || r_course.course_code || ' - ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor : ' || r_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Seats Left : ' || NVL(TO_CHAR(v_seats_left), 'N/A') || 
                             ' | Graded: ' || v_graded_cnt || 
                             ' | Avg Score: ' || NVL(TO_CHAR(v_avg_score, '990.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Grades     : A:' || v_cnt_a || ' B:' || v_cnt_b || 
                             ' C:' || v_cnt_c || ' D:' || v_cnt_d || ' F:' || v_cnt_f);
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
    END LOOP;
    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('DEPARTMENT SUMMARY TOTALS:');
    DBMS_OUTPUT.PUT_LINE('Total Courses Processed : ' || v_dept_courses);
    DBMS_OUTPUT.PUT_LINE('Total Graded Enrollments: ' || v_dept_graded);
    IF v_dept_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE('Overall Department Avg  : ' || ROUND(v_dept_sum / v_dept_graded, 2));
    END IF;
    DBMS_OUTPUT.PUT_LINE('================================================================================');
END pr_course_report;
/

-- Three Required Procedure Execution Demonstrations
BEGIN
    -- 1. Positional notation
    pr_course_report('Computer Science');

    -- 2. Named notation
    pr_course_report(p_department => 'English');

    -- 3. Default argument (All Departments)
    pr_course_report();
END;
/
