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
