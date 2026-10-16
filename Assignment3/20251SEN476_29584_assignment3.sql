SET SERVEROUTPUT ON;

-- ===========================================
-- TASK A1: SQL Query for Graded Student Results
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS graded_courses,
       ROUND(AVG(e.score), 1) AS average_score,
       MAX(e.score) AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS score_rank
FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY score_rank;


-- ===========================================
-- TASK A2: Course Fill Rate Using a Numeric FOR Loop
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
DECLARE
    v_course_code courses.course_code%TYPE;
    v_credits courses.credits%TYPE;
    v_max_students courses.max_students%TYPE;
    v_enrolled NUMBER;
    v_fill_rate NUMBER;
    v_demand VARCHAR2(30);
    v_low_count NUMBER := 0;
    v_moderate_count NUMBER := 0;
    v_high_count NUMBER := 0;
BEGIN
    FOR v_course_id IN 101..115 LOOP
        SELECT c.course_code, c.credits, c.max_students,
               (SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id)
        INTO v_course_code, v_credits, v_max_students, v_enrolled
        FROM courses c
        WHERE c.course_id = v_course_id;

        v_fill_rate := CASE WHEN v_max_students > 0
                            THEN ROUND(v_enrolled / v_max_students * 100, 1)
                            ELSE 0 END;
        v_demand := CASE
                        WHEN v_fill_rate < 20 THEN 'Low Demand'
                        WHEN v_fill_rate < 50 THEN 'Moderate Demand'
                        ELSE 'High Demand'
                    END;

        IF v_demand = 'Low Demand' THEN
            v_low_count := v_low_count + 1;
        ELSIF v_demand = 'Moderate Demand' THEN
            v_moderate_count := v_moderate_count + 1;
        ELSE
            v_high_count := v_high_count + 1;
        END IF;

        DBMS_OUTPUT.PUT_LINE(v_course_code || ' | Credits: ' || v_credits ||
            ' | Enrolled: ' || v_enrolled || ' | Fill rate: ' || v_fill_rate ||
            '% | ' || v_demand);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Low Demand: ' || v_low_count);
    DBMS_OUTPUT.PUT_LINE('Moderate Demand: ' || v_moderate_count);
    DBMS_OUTPUT.PUT_LINE('High Demand: ' || v_high_count);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('A course ID from 101 to 115 was not found.');
END;
/






-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- COMMIT would permanently save the update; ROLLBACK restores the original data.
-- Student 1: Dushimimana Rukundo Bless | ID: 20251SEN476
-- Student 2: Nurssah Ufitinema | ID: 29584
-- ===========================================
BEGIN
    UPDATE enrollments
    SET status = 'Completed'
    WHERE score IS NOT NULL
      AND course_id IN (
          SELECT course_id
          FROM courses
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




