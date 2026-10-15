SET SERVEROUTPUT ON;

-- =========================================================================
-- SECTION A: Recap of Previous Chapters
-- =========================================================================

-- ==========================================
-- TASK A1: SQL Query with Ranking
-- Student: Elissa & Marvin ID: 29729 & 29736
-- ==========================================
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.score) AS graded_courses,
       ROUND(AVG(e.score), 1) AS avg_score,
       MAX(e.score) AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS rnk
FROM students s 
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rnk;




-- ==========================================
-- TASK A2: PL/SQL Fundamentals.
-- Student: Elissa & Marvin   ID: 29729 & 29736
-- ==========================================
-- Explanation: Uses a numeric FOR loop from 101 to 115, SELECT INTO with %TYPE 
-- variables, a CASE statement to categorize demand, and IF statements to count each label.
DECLARE
    v_course_code courses.course_code%TYPE;
    v_credits     courses.credits%TYPE;
    v_enrolled    NUMBER;
    v_max         courses.max_students%TYPE;
    v_fill_rate   NUMBER;
    v_demand      VARCHAR2(20);
    
    v_low_count   NUMBER := 0;
    v_mod_count   NUMBER := 0;
    v_high_count  NUMBER := 0;
BEGIN
    FOR i IN 101..115 LOOP
        -- Retrieve course details for the current course ID
        SELECT course_code, credits, max_students
        INTO v_course_code, v_credits, v_max
        FROM courses
        WHERE course_id = i;
        
        -- Count how many students are enrolled in this course
        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = i;
        
        -- Calculate fill rate percentage
        IF v_max > 0 THEN
            v_fill_rate := ROUND((v_enrolled / v_max) * 100, 1);
        ELSE
            v_fill_rate := 0;
        END IF;
        
        -- Categorize course demand using a CASE statement
        v_demand := CASE
            WHEN v_fill_rate < 20 THEN 'Low Demand'
            WHEN v_fill_rate < 50 THEN 'Moderate Demand'
            ELSE 'High Demand'
        END;
        
        -- Use IF statements to increment category counters
        IF v_demand = 'Low Demand' THEN
            v_low_count := v_low_count + 1;
        ELSIF v_demand = 'Moderate Demand' THEN
            v_mod_count := v_mod_count + 1;
        ELSE
            v_high_count := v_high_count + 1;
        END IF;
        
        -- Print line per course output
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' | Credits: ' || v_credits || 
                             ' | Enrolled: ' || v_enrolled || '/' || v_max || 
                             ' | Fill Rate: ' || v_fill_rate || '% (' || v_demand || ')');
    END LOOP;
    
    -- Print summary counts after loop execution
    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Low Demand Count: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand Count: ' || v_mod_count);
    DBMS_OUTPUT.PUT_LINE('High Demand Count: ' || v_high_count);
END;
/



-- =========================================================================
-- SECTION B: Implicit Cursors
-- =========================================================================

-- ==========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student: Elissa & Marvin  ID: 29729 & 29736
-- ==========================================
-- Explanation: Updates math course graded enrollments in a single statement, 
-- evaluates implicit cursor attributes, and ends with ROLLBACK (COMMIT would have 
-- permanently saved the status updates to the database).
DECLARE
BEGIN
    UPDATE enrollments
    SET status = 'Completed'
    WHERE course_id IN (SELECT course_id FROM courses WHERE department = 'Mathematics')
      AND score IS NOT NULL;
      
    IF SQL%FOUND THEN
        DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) marked as Completed');
    ELSE
        DBMS_OUTPUT.PUT_LINE('No enrollments updated');
    END IF;
    
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Changes rolled back.');
END;
/


-- ==========================================
-- TASK B2: SQL%NOTFOUND
-- Student: Elissa & Marvin  ID: 29729 & 29736      
-- ==========================================
-- Explanation: Deletes an enrollment matching specified student and course IDs, 
-- checking SQL%NOTFOUND. Ends with ROLLBACK. 
-- SQL%ISOPEN always returns FALSE for implicit cursors because Oracle manages 
-- their open and close cycle automatically..
DECLARE
    v_student_id NUMBER := 1050; 
    v_course_id  NUMBER := 999; -- Non-existent course ID to demonstrate SQL%NOTFOUND
    --v_course_id  NUMBER := 105; Also try using courser_id 105 to see a successful deletion.
BEGIN
    DELETE FROM enrollments
    WHERE student_id = v_student_id AND course_id = v_course_id;
    
    IF SQL%NOTFOUND THEN
        DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    ELSE
        DBMS_OUTPUT.PUT_LINE('Enrollment removed');
    END IF;
    
    ROLLBACK;
END;
/


