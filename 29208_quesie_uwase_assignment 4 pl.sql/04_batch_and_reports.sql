-- ==========================================
-- Phase 3: Batch Processing and Reports
-- ==========================================

CREATE OR REPLACE PROCEDURE pr_gpa_audit (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed    OUT NUMBER,
    p_unchanged  OUT NUMBER
) IS
    CURSOR c_students IS
        SELECT s.student_id
        FROM students s
        WHERE (SELECT COUNT(*) FROM enrollments e WHERE e.student_id = s.student_id AND e.score IS NOT NULL) >= p_min_graded;
        
    v_student_id students.student_id%TYPE;
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    p_changed := 0;
    p_unchanged := 0;

    OPEN c_students;
    LOOP
        FETCH c_students INTO v_student_id;
        EXIT WHEN c_students%NOTFOUND;
        
        pr_recalc_gpa(v_student_id, v_old_gpa, v_new_gpa);
        
        IF v_old_gpa != v_new_gpa THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;
    END LOOP;
    CLOSE c_students;
END;
/

CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
) IS
    CURSOR c_courses IS
        SELECT course_id, course_code, course_name, instructor
        FROM courses
        WHERE (p_department IS NULL OR department = p_department)
        ORDER BY course_code;

    CURSOR c_enrollments (cp_course_id NUMBER) IS
        SELECT score, grade
        FROM enrollments
        WHERE course_id = cp_course_id AND score IS NOT NULL;

    v_grade VARCHAR2(2); 
    v_score NUMBER;
    v_count_a NUMBER;
    v_count_b NUMBER;
    v_count_c NUMBER;
    v_count_d NUMBER;
    v_count_f NUMBER;
    v_total_graded NUMBER;
    v_total_score NUMBER;
    v_avg NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- COURSE REPORT ---');
    IF p_department IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Department: ' || p_department);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Department: ALL');
    END IF;
    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');

    FOR r_course IN c_courses LOOP
        DBMS_OUTPUT.PUT_LINE('Course: ' || r_course.course_code || ' - ' || SUBSTR(r_course.course_name, 1, 50));
        
        BEGIN
            DBMS_OUTPUT.PUT_LINE('Instructor: ' || SUBSTR(r_course.instructor, 1, 30) || ' | Seats Left: ' || fn_seats_left(r_course.course_id));
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE('Instructor: ' || SUBSTR(r_course.instructor, 1, 30) || ' | Seats Left: ERROR');
        END;
        
        v_count_a := 0; v_count_b := 0; v_count_c := 0; v_count_d := 0; v_count_f := 0;
        v_total_graded := 0;
        v_total_score := 0;

        OPEN c_enrollments(r_course.course_id);
        LOOP
            FETCH c_enrollments INTO v_score, v_grade;
            EXIT WHEN c_enrollments%NOTFOUND;
            
            v_total_graded := v_total_graded + 1;
            v_total_score := v_total_score + NVL(v_score, 0);

            CASE SUBSTR(v_grade, 1, 1) 
                WHEN 'A' THEN v_count_a := v_count_a + 1;
                WHEN 'B' THEN v_count_b := v_count_b + 1;
                WHEN 'C' THEN v_count_c := v_count_c + 1;
                WHEN 'D' THEN v_count_d := v_count_d + 1;
                WHEN 'F' THEN v_count_f := v_count_f + 1;
                ELSE NULL;
            END CASE;
        END LOOP;
        CLOSE c_enrollments;

        IF v_total_graded > 0 THEN
            v_avg := ROUND(v_total_score / v_total_graded, 1);
            DBMS_OUTPUT.PUT_LINE('  Graded: ' || v_total_graded || ' | Avg Score: ' || v_avg);
        ELSE
            DBMS_OUTPUT.PUT_LINE('  Graded: 0 | Avg Score: N/A');
        END IF;
        
        DBMS_OUTPUT.PUT_LINE('  Grades: A=' || v_count_a || ' B=' || v_count_b || ' C=' || v_count_c || ' D=' || v_count_d || ' F=' || v_count_f);
        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------');
    END LOOP;
END;
/