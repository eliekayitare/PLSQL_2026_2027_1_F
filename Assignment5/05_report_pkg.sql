CREATE OR REPLACE PACKAGE report_pkg AS
   
    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
    
    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
    
    PROCEDURE student_transcript(p_student_id IN NUMBER);
   
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
    
END report_pkg;
/
   
CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
      
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM ENROLLMENTS e
        JOIN COURSES c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
        AND e.status = reg_constants_pkg.c_status_active;
        
        RETURN tuition_for_credits(v_total_credits);
        
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 0;
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_student_name VARCHAR2(100);
        v_total_credits NUMBER := 0;
        v_gpa NUMBER;
        v_tuition NUMBER;
        
        CURSOR enrollment_cur IS
            SELECT 
                c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.grade
            FROM ENROLLMENTS e
            JOIN COURSES c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;
            
    BEGIN
        SELECT first_name || ' ' || last_name, gpa
        INTO v_student_name, v_gpa
        FROM STUDENTS
        WHERE student_id = p_student_id;
        
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT FOR: ' || v_student_name);
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE(RPAD('Code', 10) || RPAD('Course', 30) || 
                           RPAD('Credits', 10) || RPAD('Score', 10) || 'Grade');
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        
        FOR enr IN enrollment_cur LOOP
            v_total_credits := v_total_credits + enr.credits;
            
            DBMS_OUTPUT.PUT_LINE(
                RPAD(enr.course_code, 10) ||
                RPAD(enr.course_name, 30) ||
                RPAD(enr.credits, 10) ||
                RPAD(NVL(TO_CHAR(enr.score), 'Not graded'), 10) ||
                NVL(enr.grade, '-')
            );
        END LOOP;
        
        v_tuition := tuition_for_student(p_student_id);
        
        DBMS_OUTPUT.PUT_LINE('----------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('========================================');
        
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student not found: ' || p_student_id);
    END student_transcript;
 
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        
        CURSOR course_cur IS
            SELECT 
                course_id,
                course_code,
                course_name,
                department,
                max_students
            FROM COURSES
            WHERE p_department IS NULL OR department = p_department
            ORDER BY course_code;
            
        CURSOR enrollment_cur(p_course_id NUMBER) IS
            SELECT score
            FROM ENROLLMENTS
            WHERE course_id = p_course_id;
            
        v_seats_available NUMBER;
        v_count_a NUMBER;
        v_count_b NUMBER;
        v_count_c NUMBER;
        v_count_d NUMBER;
        v_count_f NUMBER;
        v_count_ungraded NUMBER;
        v_grade VARCHAR2(1);
        
    BEGIN
        DBMS_OUTPUT.PUT_LINE('========================================');
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        IF p_department IS NOT NULL THEN
            DBMS_OUTPUT.PUT_LINE('Department: ' || p_department);
        ELSE
            DBMS_OUTPUT.PUT_LINE('All Departments');
        END IF;
        DBMS_OUTPUT.PUT_LINE('========================================');
        
        FOR course_rec IN course_cur LOOP
            
            v_count_a := 0;
            v_count_b := 0;
            v_count_c := 0;
            v_count_d := 0;
            v_count_f := 0;
            v_count_ungraded := 0;
            
            v_seats_available := reg_util_pkg.seats_left(course_rec.course_id);
            
            DBMS_OUTPUT.PUT_LINE('');
            DBMS_OUTPUT.PUT_LINE('Course: ' || course_rec.course_code || ' - ' || 
                               course_rec.course_name);
            DBMS_OUTPUT.PUT_LINE('Seats available: ' || NVL(TO_CHAR(v_seats_available), 'N/A'));
            
            FOR enr IN enrollment_cur(course_rec.course_id) LOOP
                IF enr.score IS NULL THEN
                    v_count_ungraded := v_count_ungraded + 1;
                ELSE
            
                    v_grade := reg_util_pkg.letter_grade(enr.score);
                    
                    CASE v_grade
                        WHEN 'A' THEN v_count_a := v_count_a + 1;
                        WHEN 'B' THEN v_count_b := v_count_b + 1;
                        WHEN 'C' THEN v_count_c := v_count_c + 1;
                        WHEN 'D' THEN v_count_d := v_count_d + 1;
                        WHEN 'F' THEN v_count_f := v_count_f + 1;
                        ELSE NULL;
                    END CASE;
                END IF;
            END LOOP;
            
            DBMS_OUTPUT.PUT_LINE('Grade Distribution: A=' || v_count_a || 
                               ' B=' || v_count_b || 
                               ' C=' || v_count_c || 
                               ' D=' || v_count_d || 
                               ' F=' || v_count_f || 
                               ' Ungraded=' || v_count_ungraded);
        END LOOP;
        
        DBMS_OUTPUT.PUT_LINE('========================================');
        
    END course_report;

END report_pkg;
/

SHOW ERRORS;

PROMPT report_pkg specification and body created successfully!
PROMPT
PROMPT Testing tuition functions against Phase 0 baseline:
PROMPT

SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    report_pkg.tuition_for_student(s.student_id) AS calculated_tuition
FROM STUDENTS s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;
