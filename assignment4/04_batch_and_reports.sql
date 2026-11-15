-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates GPA for eligible active students
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed OUT NUMBER,
--           p_unchanged OUT NUMBER
-- Returns : counts of changed and unchanged GPAs
-- Rules   : R7, R8, R9
-- Author  :Uwera Justine| ID: 28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
)
IS
    v_graded_count NUMBER;
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    p_changed := 0;
    p_unchanged := 0;
    FOR student_rec IN (SELECT student_id FROM students  WHERE status = 'Active')
    LOOP
        SELECT COUNT(*) INTO v_graded_count  FROM enrollments  WHERE student_id = student_rec.student_id AND score IS NOT NULL;
        IF v_graded_count >= p_min_graded THEN
            pr_recalculate_gpa(student_rec.student_id, v_old_gpa, v_new_gpa);
            IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
                p_changed := p_changed + 1;
            ELSE
                p_unchanged := p_unchanged + 1;
            END IF;
        END IF;
    END LOOP;
END;
/
-- ===========================================
-- TEST: pr_recalculate_all_gpas
-- Purpose : tests GPA recalculation using default
--           and named minimum graded-course values
-- Author  : uwera Justine| ID:28866
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_changed NUMBER;
    v_unchanged NUMBER;
BEGIN
    -- Test 1: Default minimum (1 graded course)
    pr_recalculate_all_gpas(
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );
    DBMS_OUTPUT.PUT_LINE('Test 1 - Default minimum');
    DBMS_OUTPUT.PUT_LINE('Changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Unchanged: ' || v_unchanged);
    -- Test 2: Minimum of 3 graded courses
    pr_recalculate_all_gpas(
        p_min_graded => 3,
        p_changed => v_changed,
        p_unchanged => v_unchanged
    );
    DBMS_OUTPUT.PUT_LINE('Test 2 - Minimum 3 graded courses');
    DBMS_OUTPUT.PUT_LINE('Changed: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Unchanged: ' || v_unchanged);
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Test changes rolled back.');
END;
/
-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : displays course enrollment and grade reports
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Returns : course details, seats left, graded count,
--           average score, grade distribution and totals
-- Rules   : R5, R6, R8, R9
-- Author  : Uwera Justine| ID:28866
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    -- Outer cursor: retrieves courses
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor, department 
        FROM courses 
        WHERE p_department IS NULL OR department = p_department  
        ORDER BY course_code;
        
    -- Inner parameterized cursor: retrieves graded enrollments
    CURSOR c_enrollments (cp_course_id courses.course_id%TYPE ) IS
        SELECT score, grade  
        FROM enrollments 
        WHERE course_id = cp_course_id AND score IS NOT NULL;
        
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
    v_course_id courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_instructor courses.instructor%TYPE;
    v_department courses.department%TYPE;
    v_seats_left NUMBER;
    v_graded_count NUMBER;
    v_score_total NUMBER;
    v_average_score NUMBER;
    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;
    v_course_count NUMBER := 0;
    v_total_graded NUMBER := 0;
    v_total_score NUMBER := 0;
    v_overall_average NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('            COURSE REPORT');
    DBMS_OUTPUT.PUT_LINE('======================================');
    
    IF p_department IS NULL THEN
        DBMS_OUTPUT.PUT_LINE('Department: ALL');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department: ' || p_department);
    END IF;
    
    OPEN c_courses;
    LOOP
        FETCH c_courses INTO v_course_id, v_course_code, v_course_name, v_instructor, v_department;
        EXIT WHEN c_courses%NOTFOUND;
        
        v_course_count := v_course_count + 1;
        v_graded_count := 0;
        v_score_total := 0;
        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;
        
        v_seats_left := fn_seats_left(v_course_id);
        
        OPEN c_enrollments(v_course_id);
        LOOP
            FETCH c_enrollments INTO v_score, v_grade;
            EXIT WHEN c_enrollments%NOTFOUND;
            
            v_graded_count := v_graded_count + 1;
            v_score_total := v_score_total + v_score;
            
            -- Grade distribution using CASE with ELSE to prevent CASE_NOT_FOUND exception
            CASE v_grade
                WHEN 'A' THEN v_a := v_a + 1;
                WHEN 'B' THEN v_b := v_b + 1;
                WHEN 'C' THEN v_c := v_c + 1;
                WHEN 'D' THEN v_d := v_d + 1;
                WHEN 'F' THEN v_f := v_f + 1;
                ELSE NULL; -- Safely ignores NULL or unmapped grade values
            END CASE;
        END LOOP;
        CLOSE c_enrollments;
        
        IF v_graded_count > 0 THEN
            v_average_score := ROUND(v_score_total / v_graded_count, 2);
        ELSE
            v_average_score := NULL;
        END IF;
        
        v_total_graded := v_total_graded + v_graded_count;
        v_total_score := v_total_score + v_score_total;
        
        DBMS_OUTPUT.PUT_LINE('--------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' - ' || v_course_name);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
        DBMS_OUTPUT.PUT_LINE('Seats left: ' || v_seats_left);
        DBMS_OUTPUT.PUT_LINE('Graded enrollments: ' || v_graded_count);
        DBMS_OUTPUT.PUT_LINE('Average score: ' || NVL(TO_CHAR(v_average_score), 'N/A'));
        DBMS_OUTPUT.PUT_LINE(
            'Grades: A=' || v_a ||
            ', B=' || v_b ||
            ', C=' || v_c ||
            ', D=' || v_d ||
            ', F=' || v_f
        );
    END LOOP;
    CLOSE c_courses;
    
    IF v_total_graded > 0 THEN
        v_overall_average := ROUND(v_total_score / v_total_graded, 2);
    ELSE
        v_overall_average := NULL;
    END IF;
    
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('            REPORT TOTAL');
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('Courses reported: ' || v_course_count);
    DBMS_OUTPUT.PUT_LINE('Total graded enrollments: ' || v_total_graded);
    DBMS_OUTPUT.PUT_LINE('Overall average score: ' || NVL(TO_CHAR(v_overall_average), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('======================================');
END;
/
-- ===========================================
-- TEST: pr_course_report
-- Purpose : tests course reports using different parameters
-- Author  : [Uwera Justine | ID:28866
-- ===========================================
SET SERVEROUTPUT ON;
BEGIN
    -- Test 1: Computer Science using positional notation
    DBMS_OUTPUT.PUT_LINE('COMPUTER SCIENCE REPORT');
    pr_course_report('Computer Science');
    -- Test 2: English using named notation
    DBMS_OUTPUT.PUT_LINE('ENGLISH REPORT');
    pr_course_report(p_department => 'English');
    -- Test 3: All departments using default parameter
    DBMS_OUTPUT.PUT_LINE('ALL DEPARTMENTS REPORT');
    pr_course_report;
END;
/
