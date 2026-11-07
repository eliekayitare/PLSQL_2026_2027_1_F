-- ============================================================================
-- SCRIPT: 04_batch_and_reports.sql
-- PHASE : Phase 3 - Batch Processing and Reports with Cursors
-- ============================================================================

-- ============================================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : Batch recalculates GPAs using a simple cursor FOR loop
-- Params   : p_min_graded IN  NUMBER DEFAULT 1
--            p_changed    OUT NUMBER
--            p_unchanged  OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN  NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) IS
    v_graded_count NUMBER;
    v_old_gpa      NUMBER(3,2);
    v_new_gpa      NUMBER(3,2);
BEGIN
    p_changed   := 0;
    p_unchanged := 0;

    FOR r_stud IN (SELECT student_id FROM students WHERE status = 'Active') LOOP
        SELECT COUNT(*) 
          INTO v_graded_count
          FROM enrollments
         WHERE student_id = r_stud.student_id
           AND score IS NOT NULL;

        IF v_graded_count >= p_min_graded THEN
            pr_recalculate_gpa(r_stud.student_id, v_old_gpa, v_new_gpa);
            
            IF v_old_gpa != v_new_gpa OR (v_old_gpa IS NULL AND v_new_gpa IS NOT NULL) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- ============================================================================
-- PROCEDURE: pr_course_report
-- Purpose  : Prints course enrollment details using explicit outer cursor
--            and parameterized inner cursor
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
-- Rules    : R3, R9
-- Author   : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN courses.department%TYPE DEFAULT NULL
) IS
    -- Explicit outer cursor over courses
    CURSOR cur_courses IS
        SELECT course_id, course_code, course_name, instructor
          FROM courses
         WHERE p_department IS NULL OR department = p_department;

    -- Explicit inner cursor with parameter over enrollments
    CURSOR cur_enrollments (cp_course_id courses.course_id%TYPE) IS
        SELECT grade, score 
          FROM enrollments
         WHERE course_id = cp_course_id;
    
    r_course       cur_courses%ROWTYPE;
    v_seats        NUMBER;
    v_graded       NUMBER;
    v_total_score  NUMBER;
    v_a            NUMBER;
    v_b            NUMBER;
    v_c            NUMBER;
    v_d            NUMBER;
    v_f            NUMBER;

    -- Department total accumulators
    v_dept_courses NUMBER := 0;
    v_dept_graded  NUMBER := 0;
    v_dept_score   NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

    OPEN cur_courses;
    LOOP 
        FETCH cur_courses INTO r_course;
        EXIT WHEN cur_courses%NOTFOUND;

        v_dept_courses := v_dept_courses + 1;
        v_seats        := fn_seats_left(r_course.course_id);
        v_graded       := 0;
        v_total_score  := 0;
        v_a            := 0;
        v_b            := 0;
        v_c            := 0;
        v_d            := 0;
        v_f            := 0;

        FOR r_enr IN cur_enrollments(r_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN 
                v_graded      := v_graded + 1;
                v_total_score := v_total_score + r_enr.score;

                CASE r_enr.grade
                    WHEN 'A' THEN v_a := v_a + 1;
                    WHEN 'B' THEN v_b := v_b + 1;
                    WHEN 'C' THEN v_c := v_c + 1;
                    WHEN 'D' THEN v_d := v_d + 1;
                    WHEN 'F' THEN v_f := v_f + 1;
                    ELSE NULL;
                END CASE; 
            END IF;
        END LOOP;

        -- Accumulate into department summary
        v_dept_graded := v_dept_graded + v_graded;
        v_dept_score  := v_dept_score + v_total_score;

        DBMS_OUTPUT.PUT_LINE('Course: ' || r_course.course_code || ' - ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || r_course.instructor || ' | Seats Left: ' || v_seats);

        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded || 
                                 ' | Average: ' || ROUND(v_total_score / v_graded, 1) ||
                                 ' | [A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f || ']');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Graded: 0 | Average: N/A | [A:0 B:0 C:0 D:0 F:0]');
        END IF;
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END LOOP;
    CLOSE cur_courses;

    -- Department total line
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL:');
    DBMS_OUTPUT.PUT_LINE('  Total Courses Processed: ' || v_dept_courses);
    DBMS_OUTPUT.PUT_LINE('  Total Graded Enrollments: ' || v_dept_graded);
    IF v_dept_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE('  Department Average Score: ' || ROUND(v_dept_score / v_dept_graded, 1));
    ELSE
        DBMS_OUTPUT.PUT_LINE('  Department Average Score: N/A');
    END IF;
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
END pr_course_report;
/

SET SERVEROUTPUT ON;
DECLARE
    v_c NUMBER;
    v_u NUMBER;
BEGIN
    -- Call with default parameter
    pr_recalculate_all_gpas(p_changed => v_c, p_unchanged => v_u);
    DBMS_OUTPUT.PUT_LINE('Default (min 1): Changed=' || v_c || ', Unchanged=' || v_u);
    ROLLBACK;

    -- Call with named notation
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_c, p_unchanged => v_u);
    DBMS_OUTPUT.PUT_LINE('Named (min 3): Changed=' || v_c || ', Unchanged=' || v_u);
    ROLLBACK;

    -- Reports
    pr_course_report('Computer Science');
    pr_course_report(p_department => 'English');
    pr_course_report();
END;
/