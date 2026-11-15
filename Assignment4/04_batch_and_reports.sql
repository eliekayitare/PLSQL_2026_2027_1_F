-- ============================================================================
-- Script : 04_batch_and_reports.sql
-- Purpose: Phase 3 - Batch Processing and Reports with Cursors
-- Author : Chance Irene Irakoze | ID: 28345
-- ============================================================================

-- 1. Recalculate All GPAs Batch Procedure
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) IS
    v_old_gpa    students.gpa%TYPE;
    v_new_gpa    students.gpa%TYPE;
    v_graded_cnt NUMBER;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    -- Cursor FOR loop over all Active students
    FOR r_student IN (
        SELECT student_id 
        FROM students 
        WHERE UPPER(status) = 'ACTIVE'
    ) LOOP
        -- Check how many graded courses this student has
        SELECT COUNT(*)
        INTO v_graded_cnt
        FROM enrollments
        WHERE student_id = r_student.student_id
          AND score IS NOT NULL;

        -- Process only if student meets the minimum graded threshold
        IF v_graded_cnt >= p_min_graded THEN
            pr_recalculate_gpa(
                p_student_id => r_student.student_id,
                p_old_gpa    => v_old_gpa,
                p_new_gpa    => v_new_gpa
            );

            -- Compare old and new GPA to count changes
            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END pr_recalculate_all_gpas;
/

-- 2. Course Report Procedure
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
) IS
    -- Outer cursor for courses, filtered by department if specified
    CURSOR c_courses IS
        SELECT c.course_id, c.course_code, c.course_name, c.instructor, d.department_name
        FROM courses c
        JOIN departments d ON c.department_id = d.department_id
        WHERE p_department IS NULL 
           OR UPPER(d.department_name) = UPPER(p_department)
        ORDER BY c.course_code;

    -- Inner cursor with a parameter for course enrollments
    CURSOR c_enrollments (cp_course_id NUMBER) IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = cp_course_id;

    v_seats_left   NUMBER;
    v_graded_count NUMBER;
    v_avg_score    NUMBER;
    v_cnt_a        NUMBER;
    v_cnt_b        NUMBER;
    v_cnt_c        NUMBER;
    v_cnt_d        NUMBER;
    v_cnt_f        NUMBER;
    
    v_dept_courses NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('============================================================');
    DBMS_OUTPUT.PUT_LINE('AUCA REGISTRAR MODULE - COURSE REPORT');
    IF p_department IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Department Filter: ' || p_department);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department Filter: ALL DEPARTMENTS');
    END IF;
    DBMS_OUTPUT.PUT_LINE('============================================================');

    FOR r_course IN c_courses LOOP
        v_dept_courses := v_dept_courses + 1;
        v_seats_left := fn_seats_left(r_course.course_id);
        
        -- Reset counters for this course
        v_graded_count := 0;
        v_avg_score := 0;
        v_cnt_a := 0;
        v_cnt_b := 0;
        v_cnt_c := 0;
        v_cnt_d := 0;
        v_cnt_f := 0;

        -- Inner loop over course enrollments
        FOR r_enr IN c_enrollments(r_course.course_id) LOOP
            IF r_enr.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_avg_score := v_avg_score + r_enr.score;
                
                -- Count grade distribution using CASE logic inside loop
                IF r_enr.grade = 'A' THEN v_cnt_a := v_cnt_a + 1;
                ELSIF r_enr.grade = 'B' THEN v_cnt_b := v_cnt_b + 1;
                ELSIF r_enr.grade = 'C' THEN v_cnt_c := v_cnt_c + 1;
                ELSIF r_enr.grade = 'D' THEN v_cnt_d := v_cnt_d + 1;
                ELSIF r_enr.grade = 'F' THEN v_cnt_f := v_cnt_f + 1;
                END IF;
            END IF;
        END LOOP;

        IF v_graded_count > 0 THEN
            v_avg_score := ROUND(v_avg_score / v_graded_count, 2);
        ELSE
            v_avg_score := NULL;
        END IF;

        -- Print course details
        DBMS_OUTPUT.PUT_LINE('Course     : ' || r_course.course_code || ' - ' || r_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor : ' || r_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Seats Left : ' || NVL(TO_CHAR(v_seats_left), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Graded     : ' || v_graded_count || ' | Avg Score: ' || NVL(TO_CHAR(v_avg_score), 'None'));
        DBMS_OUTPUT.PUT_LINE('Grades     : A:' || v_cnt_a || ' B:' || v_cnt_b || ' C:' || v_cnt_c || ' D:' || v_cnt_d || ' F:' || v_cnt_f);
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Total Courses Reported in ' || NVL(p_department, 'All Departments') || ': ' || v_dept_courses);
    DBMS_OUTPUT.PUT_LINE('============================================================');
END pr_course_report;
/