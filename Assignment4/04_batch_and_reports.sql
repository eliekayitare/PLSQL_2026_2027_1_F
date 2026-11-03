-- ===========================================
-- PHASE 3: Batch Processing and Reports with Cursors
-- Author : Nsabimana Gervais | ID: 29193
-- ===========================================

-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates GPAs for all active students with minimum graded courses
-- Params : p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
)
IS
    CURSOR c_active_students IS
        SELECT DISTINCT s.student_id
        FROM students s
        WHERE s.status = 'Active';
    
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
    v_graded_count NUMBER;
    v_changed_count NUMBER := 0;
    v_unchanged_count NUMBER := 0;
BEGIN
    FOR rec IN c_active_students LOOP
        -- Count graded courses for this student
        SELECT COUNT(*)
        INTO v_graded_count
        FROM enrollments
        WHERE student_id = rec.student_id
        AND score IS NOT NULL;
        
        IF v_graded_count >= p_min_graded THEN
            pr_recalculate_gpa(rec.student_id, v_old_gpa, v_new_gpa);
            IF v_old_gpa != v_new_gpa THEN
                v_changed_count := v_changed_count + 1;
            ELSE
                v_unchanged_count := v_unchanged_count + 1;
            END IF;
        END IF;
    END LOOP;
    
    p_changed := v_changed_count;
    p_unchanged := v_unchanged_count;
EXCEPTION
    WHEN OTHERS THEN
        p_changed := 0;
        p_unchanged := 0;
END pr_recalculate_all_gpas;
/

-- PROCEDURE: pr_course_report
-- Purpose : generates course report with enrollment details
-- Params : p_department IN VARCHAR2 DEFAULT NULL (NULL means all departments)
CREATE OR REPLACE PROCEDURE pr_course_report(p_department IN VARCHAR2 DEFAULT NULL)
IS
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, department, max_students
        FROM courses
        WHERE p_department IS NULL OR department = p_department
        ORDER BY department, course_code;
    
    CURSOR c_enrollments(p_c_id NUMBER) IS
        SELECT e.enrollment_id, e.student_id, e.score, e.grade, s.first_name, s.last_name
        FROM enrollments e
        JOIN students s ON e.student_id = s.student_id
        WHERE e.course_id = p_c_id
        ORDER BY e.enrollment_id;
    
    v_seats_left NUMBER;
    v_graded_count NUMBER := 0;
    v_total_score NUMBER := 0;
    v_avg_score NUMBER := 0;
    v_grade_a NUMBER := 0;
    v_grade_b NUMBER := 0;
    v_grade_c NUMBER := 0;
    v_grade_d NUMBER := 0;
    v_grade_f NUMBER := 0;
    v_dept_total_courses NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=================================================');
    IF p_department IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT: ALL DEPARTMENTS');
    ELSE
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT: ' || p_department);
    END IF;
    DBMS_OUTPUT.PUT_LINE('=================================================');
    
    FOR c_rec IN c_courses LOOP
        v_dept_total_courses := v_dept_total_courses + 1;
        v_seats_left := fn_seats_left(c_rec.course_id);
        v_graded_count := 0;
        v_total_score := 0;
        v_grade_a := 0;
        v_grade_b := 0;
        v_grade_c := 0;
        v_grade_d := 0;
        v_grade_f := 0;
        
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('Course: ' || c_rec.course_code || ' - ' || c_rec.course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || c_rec.instructor || ' | Department: ' || c_rec.department);
        DBMS_OUTPUT.PUT_LINE('Max Students: ' || c_rec.max_students || ' | Seats Left: ' || NVL(v_seats_left, 0));
        DBMS_OUTPUT.PUT_LINE('Enrollments:');
        
        FOR e_rec IN c_enrollments(c_rec.course_id) LOOP
            IF e_rec.score IS NOT NULL THEN
                v_graded_count := v_graded_count + 1;
                v_total_score := v_total_score + e_rec.score;
                CASE e_rec.grade
                    WHEN 'A' THEN v_grade_a := v_grade_a + 1;
                    WHEN 'B' THEN v_grade_b := v_grade_b + 1;
                    WHEN 'C' THEN v_grade_c := v_grade_c + 1;
                    WHEN 'D' THEN v_grade_d := v_grade_d + 1;
                    WHEN 'F' THEN v_grade_f := v_grade_f + 1;
                    ELSE NULL;
                END CASE;
            END IF;
            DBMS_OUTPUT.PUT_LINE('  ' || e_rec.student_id || ' - ' || e_rec.first_name || ' ' || e_rec.last_name || 
                               ' | Score: ' || NVL(TO_CHAR(e_rec.score), 'N/A') || ' | Grade: ' || NVL(e_rec.grade, 'N/A'));
        END LOOP;
        
        IF v_graded_count > 0 THEN
            v_avg_score := ROUND(v_total_score / v_graded_count, 2);
        ELSE
            v_avg_score := 0;
        END IF;
        
        DBMS_OUTPUT.PUT_LINE('---');
        DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded_count || ' | Average Score: ' || v_avg_score);
        DBMS_OUTPUT.PUT_LINE('Grade Distribution: A=' || v_grade_a || ', B=' || v_grade_b || ', C=' || v_grade_c || ', D=' || v_grade_d || ', F=' || v_grade_f);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('=================================================');
    DBMS_OUTPUT.PUT_LINE('Total Courses in Report: ' || v_dept_total_courses);
    DBMS_OUTPUT.PUT_LINE('=================================================');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
END pr_course_report;
/

-- Test Phase 3
DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Test pr_recalculate_all_gpas (default) ===');
    pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Changed: ' || v_changed || ', Unchanged: ' || v_unchanged);
    
    DBMS_OUTPUT.PUT_LINE('=== Test pr_recalculate_all_gpas (p_min_graded => 3) ===');
    pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
    DBMS_OUTPUT.PUT_LINE('Changed: ' || v_changed || ', Unchanged: ' || v_unchanged);
END;
/
