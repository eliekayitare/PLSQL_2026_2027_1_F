-- Names and id:
-- Assignment 3:


-- Section A
-- Question 1
SELECT 
s.first_name || ' ' || s.last_name AS full_name,
COUNT(e.score) AS number_of_graded_courses,
ROUND(AVG(e.score), 1) AS average_score,
MAX(e.score) AS highest_score,
RANK() OVER (ORDER BY AVG(e.score) DESC) AS rank_position
FROM 
STUDENTS s
JOIN 
ENROLLMENTS e ON s.student_id = e.student_id
WHERE 
e.score IS NOT NULL
GROUP BY 
s.student_id, s.first_name, s.last_name
HAVING 
AVG(e.score) >= 85
ORDER BY 
rank_position;


-- Question 2:

SET SERVEROUTPUT ON;

DECLARE
v_course_code  COURSES.course_code%TYPE;
v_credits      COURSES.credits%TYPE;
v_max_students COURSES.max_students%TYPE;
v_enrolled     NUMBER := 0;
v_fill_rate    NUMBER := 0;
v_label        VARCHAR2(30);
    
    
    v_low_count    NUMBER := 0;
    v_mod_count    NUMBER := 0;
    v_high_count   NUMBER := 0;
BEGIN
    
    FOR i IN 101..115 LOOP
        
        SELECT course_code, credits, max_students
        INTO v_course_code, v_credits, v_max_students
        FROM COURSES
        WHERE course_id = i;

        
        SELECT COUNT(*)
        INTO v_enrolled
        FROM ENROLLMENTS
        WHERE course_id = i;

        
        IF v_max_students > 0 THEN
            v_fill_rate := ROUND((v_enrolled / v_max_students) * 100, 1);
        ELSE
            v_fill_rate := 0;
        END IF;

        
        v_label := CASE 
            WHEN v_fill_rate < 20 THEN 'Low Demand'
            WHEN v_fill_rate < 50 THEN 'Moderate Demand'
            ELSE 'High Demand'
        END;

        
        IF v_label = 'Low Demand' THEN
            v_low_count := v_low_count + 1;
        ELSIF v_label = 'Moderate Demand' THEN
            v_mod_count := v_mod_count + 1;
        ELSE
            v_high_count := v_high_count + 1;
        END IF;

        
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || 
                     ' | Credits: ' || v_credits || 
                     ' | Enrolled: ' || v_enrolled ||
                     ' | Fill Rate: ' || v_fill_rate || '%' || 
                     ' | Label: ' || v_label);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Summary Counts ---');
    DBMS_OUTPUT.PUT_LINE('Low Demand Courses: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand Courses: ' || v_mod_count);
    DBMS_OUTPUT.PUT_LINE('High Demand Courses: ' || v_high_count);
END;
/


--SECTION B
--Question 1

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
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollments marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;

    
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

--Question 2


SET SERVEROUTPUT ON;

DECLARE
    v_student_id ENROLLMENTS.student_id%TYPE := 1050;
    
    v_course_id  ENROLLMENTS.course_id%TYPE := 999; 
BEGIN
   
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    --SQL%NOTFOUND to check if anything was deleted
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/

-- with course id=105
SET SERVEROUTPUT ON;

DECLARE
    v_student_id ENROLLMENTS.student_id%TYPE := 1050;
    
    v_course_id  ENROLLMENTS.course_id%TYPE := 105; 
BEGIN
   
    DELETE FROM ENROLLMENTS
    WHERE student_id = v_student_id
      AND course_id = v_course_id;

    --SQL%NOTFOUND to check if anything was deleted
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;

    
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back');
END;
/


-- Section C
--question 1


SET SERVEROUTPUT ON;

DECLARE
    
    CURSOR c_students IS
        SELECT student_id, first_name || ' ' || last_name AS full_name, email, gpa
        FROM STUDENTS
        WHERE enrollment_date = DATE '2024-09-01'
        ORDER BY gpa DESC;

    
    v_student_rec c_students%ROWTYPE;

    
    v_count      NUMBER := 0;
    v_total_gpa  NUMBER := 0;
    v_avg_gpa    NUMBER := 0;
BEGIN
    
    OPEN c_students;

    
    LOOP
        FETCH c_students INTO v_student_rec;
        EXIT WHEN c_students%NOTFOUND;

        
        v_count := v_count + 1;
        v_total_gpa := v_total_gpa + NVL(v_student_rec.gpa, 0);

        
        DBMS_OUTPUT.PUT_LINE(v_count || '. ' || v_student_rec.full_name || 
                             ' (' || v_student_rec.student_id || ') | ' || 
                             v_student_rec.email || ' | GPA ' || v_student_rec.gpa);
    END LOOP;

    
    CLOSE c_students;

    
    IF v_count > 0 THEN
        v_avg_gpa := ROUND(v_total_gpa / v_count, 2);
    ELSE
        v_avg_gpa := 0;
    END IF;

    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Cohort Summary ---');
    DBMS_OUTPUT.PUT_LINE('Total Students: ' || v_count);
    DBMS_OUTPUT.PUT_LINE('Average GPA: ' || v_avg_gpa);

EXCEPTION
   
    WHEN OTHERS THEN
        IF c_students%ISOPEN THEN
            CLOSE c_students;
        END IF;
        RAISE;
END;
/


-- question 2

SET SERVEROUTPUT ON;

DECLARE
    -- Declare an explicit cursor over EMPLOYEES ordered by salary, highest first
    CURSOR c_emp IS
        SELECT first_name, last_name, salary
        FROM EMPLOYEES
        ORDER BY salary DESC;

    v_emp c_emp%ROWTYPE;
BEGIN
    
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state before opening: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state before opening: FALSE');
    END IF;

    
    OPEN c_emp;

    -- Print the state again after opening
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after opening: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after opening: FALSE');
    END IF;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- Top 5 Earners ---');

    
    LOOP
        FETCH c_emp INTO v_emp;
        
        EXIT WHEN c_emp%ROWCOUNT > 5 OR c_emp%NOTFOUND;

        
        DBMS_OUTPUT.PUT_LINE(c_emp%ROWCOUNT || '. ' || v_emp.first_name || ' ' || 
                             v_emp.last_name || ' | Salary: ' || v_emp.salary);
    END LOOP;

    
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Value of %ROWCOUNT after loop: ' || c_emp%ROWCOUNT);

    
    CLOSE c_emp;

    --  Print the state a third time after closing
    IF c_emp%ISOPEN THEN
        DBMS_OUTPUT.PUT_LINE('Cursor state after closing: TRUE');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Cursor state after closing: FALSE');
    END IF;

EXCEPTION
    
    WHEN OTHERS THEN
        IF c_emp%ISOPEN THEN
            CLOSE c_emp;
        END IF;
        RAISE;
END;
/