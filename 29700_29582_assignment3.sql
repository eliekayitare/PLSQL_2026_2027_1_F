-- =====================================================================
-- TASK A1: SQL Ranking Query
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SELECT 
    s.first_name || ' ' || s.last_name as full_name,
    COUNT(e.score) AS graded_courses_count,
    ROUND(AVG(e.score), 1) AS avg_score,
    MAX(e.score) AS highest_score,
    RANK() OVER (ORDER BY AVG(e.score) DESC) as rank_num
FROM STUDENTS s
JOIN ENROLLMENTS e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rank_num;
  
-- =====================================================================
-- TASK A2: PL/SQL Fundamentals 
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_course_code COURSES.course_code%TYPE;
    v_credits COURSES.credits%TYPE;
    v_max_students COURSES.max_students%TYPE;
    v_enrolled NUMBER;
    v_fill_rate NUMBER(5,1);
    v_label VARCHAR2(20);
    
    v_low NUMBER := 0;
    v_mod NUMBER := 0;
    v_high NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Course | Credits | Enrolled | Fill Rate | Demand');
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');

    FOR i IN 101..115 LOOP
        BEGIN
            SELECT course_code, credits, max_students
            INTO v_course_code, v_credits, v_max_students
            FROM COURSES
            WHERE course_id = i;
            
            SELECT COUNT(*)
            INTO v_enrolled
            FROM ENROLLMENTS
            WHERE course_id = i;
            
            IF v_max_students >  0 THEN
                v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);
            ELSE
                v_fill_rate := 0;
            END IF;
            
            CASE
                WHEN v_fill_rate < 20 THEN 
                    v_label := 'Low Demand';
                    v_low := v_low + 1;
                WHEN v_fill_rate < 50 THEN 
                    v_label := 'Moderate Demand';
                    v_mod := v_mod + 1;
                ELSE 
                    v_label := 'High Demand';
                    v_high := v_high + 1;
            END CASE;
            
            DBMS_OUTPUT.PUT_LINE(v_course_code || ' | ' || v_credits || ' | ' || v_enrolled || ' | ' || v_fill_rate || '% | ' || v_label);
            
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand Count: ' || v_low);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand Count: ' || v_mod);
    DBMS_OUTPUT.PUT_LINE('High Demand Count: ' || v_high);
END;
/

-- =====================================================================
-- TASK B1: Implicit Cursors - SQL%ROWCOUNT and SQL%FOUND
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

BEGIN
    UPDATE ENROLLMENTS
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id 
          FROM COURSES 
          WHERE department = 'Mathematics'
      );
      
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;
    
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- =====================================================================
-- TASK B2: Implicit Cursors - SQL%NOTFOUND
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    v_student_id NUMBER := 1050;
    v_course_id NUMBER := 999;
BEGIN
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
END;
/

DECLARE
    v_student_id NUMBER := 1050;
    v_course_id NUMBER := 105;
BEGIN
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    ROLLBACK;
END;
/
-- =====================================================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE and %ROWTYPE
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_cohort IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM STUDENTS
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;
        
    v_student c_cohort%ROWTYPE;
    v_count NUMBER := 0;
    v_total_gpa NUMBER := 0;
    v_avg_gpa NUMBER;
BEGIN
    OPEN c_cohort;
    LOOP
        FETCH c_cohort INTO v_student;
        EXIT WHEN c_cohort%NOTFOUND;
        
        v_count := v_count + 1;
        v_total_gpa := v_total_gpa + NVL(v_student.gpa, 0);
        
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student.full_name || ' (' || v_student.student_id || ') | ' || v_student.email || ' | GPA ' || v_student.gpa);
    END LOOP;
    CLOSE c_cohort;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Total Students: ' || v_count);
    IF v_count > 0 THEN
        v_avg_gpa := ROUND(v_total_gpa / v_count, 2);
    ELSE
        v_avg_gpa := 0;
    END IF;
    DBMS_OUTPUT.PUT_LINE('Cohort Average GPA: ' || v_avg_gpa);
END;
/

-- =====================================================================
-- TASK C2: Cursor Attributes (%ISOPEN, %ROWCOUNT)
-- Students: Nyakare Shania | Id: 29700
-- Students: Uwase Cynthia | Id: 29582
-- =====================================================================
SET SERVEROUTPUT ON;

DECLARE
    CURSOR c_emp IS
        SELECT employee_id, first_name, last_name, salary
        FROM EMPLOYEES
        ORDER BY salary DESC;
        
    v_emp c_emp%ROWTYPE;
BEGIN
    IF c_emp%ISOPEN THEN 
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED'); 
    END IF;
    
    OPEN c_emp;
    
    IF c_emp%ISOPEN THEN 
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED'); 
    END IF;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Top 5 Earners:');
    LOOP
        FETCH c_emp INTO v_emp;
        EXIT WHEN c_emp%NOTFOUND OR c_emp%ROWCOUNT > 5;
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || v_emp.last_name || ' - Salary: ' || v_emp.salary);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Value of %ROWCOUNT after loop: ' || c_emp%ROWCOUNT);
    CLOSE c_emp;
    
    IF c_emp%ISOPEN THEN 
        DBMS_OUTPUT.PUT_LINE('Cursor is OPEN');
    ELSE 
        DBMS_OUTPUT.PUT_LINE('Cursor is CLOSED'); 
    END IF;
END;
/

