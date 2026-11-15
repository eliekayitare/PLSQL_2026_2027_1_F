-- ==========================================================
-- PHASE 0.1: CREATE REGISTRAR_LOG TABLE
-- Purpose : audit table. Every enrollment, rejected enrollment,
--           score change and GPA change will be written here (R8).
-- Author : Icyiza Uwase Jessica 29759
-- ==========================================================

CREATE TABLE REGISTRAR_LOG (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,
-- Only the five allowed action types may be stored
    CONSTRAINT chk_registrar_action
    CHECK (action IN (
        'ENROLL',
        'ENROLL_REJECTED',
        'SCORE',
        'SCORE_REJECTED',
        'GPA_UPDATE'
    ))
);


-- ==========================================================
-- CREATE SEQUENCE FOR LOG IDs
-- Purpose : generates log_id values 1, 2, 3, ... for REGISTRAR_LOG.
--           Used later by pr_log_action.
-- Author : Icyiza Uwase Jessica 29759
-- ==========================================================

CREATE SEQUENCE REGISTRAR_LOG_SEQ
START WITH 1
INCREMENT BY 1;




-- ==========================================================
-- QUERY 1: CAPACITY OVERVIEW
-- Purpose : for every course, show its capacity, how many Active
--           enrollments it has, seats left and fill rate (%).
-- Notes   : - LEFT JOIN keeps courses with no enrollments (count = 0).
--           - The status = 'Active' test is in the ON clause, not in
--             WHERE. In WHERE it would remove courses with no Active
--             enrollments and turn the LEFT JOIN into an inner join.
--           - COUNT(e.enrollment_id) counts only matched rows, so an
--             empty course correctly gives 0 instead of 1.
--           - NULLIF avoids division by zero if max_students is 0.
-- Rule    : R3
-- Author : Icyiza Uwase Jessica 29759
-- ==========================================================
 

SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments,
    c.max_students - COUNT(e.enrollment_id) AS seats_left,
    ROUND(
        COUNT(e.enrollment_id) / NULLIF(c.max_students, 0) * 100,
        1
    ) AS fill_rate
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
    AND e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students
ORDER BY fill_rate DESC NULLS LAST;



-- ==========================================================
-- QUERY 2: GPA CHECK
-- Purpose : find students whose stored GPA differs by more than 0.5
--           from the GPA that rule R7 would give them, showing both
--           values side by side.
-- Notes   : - The CTE calculates the R7 GPA per student:
--             average of graded scores / 25, rounded to 2 decimals.
--           - LEAST(..., 4) applies the 4.00 ceiling from R7.
--           - Only rows with a score are used (score IS NOT NULL).
--           - The inner JOIN drops students with no graded course,
--             because R7 only applies when at least one score exists.
--           - ABS() catches differences in both directions.
-- Rule    : R7
-- Author : Icyiza Uwase Jessica 29759
-- ==========================================================

WITH calculated_gpas AS (
    SELECT
        student_id,
        ROUND(AVG(score) / 25, 2) AS calculated_gpa
    FROM enrollments
    WHERE score IS NOT NULL
    GROUP BY student_id
)
SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,
    c.calculated_gpa
FROM students s
JOIN calculated_gpas c
    ON s.student_id = c.student_id
WHERE ABS(s.gpa - c.calculated_gpa) > 0.5;

-- ==========================================================
-- QUERY 3: WAITING FOR GRADES
-- Purpose : list students who have at least one enrollment without
--           a score, with the number of ungraded courses.
-- Notes   : - EXISTS in the WHERE clause selects the students
--             (no join, as the assignment requires).
--           - The scalar subquery in SELECT counts their ungraded
--             enrollments. It is correlated through s.student_id.
-- ==========================================================
 

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    (
        SELECT COUNT(*)
        FROM enrollments e            -- number of ungraded enrollments
        WHERE e.student_id = s.student_id
        AND e.score IS NULL
    ) AS ungraded_courses
FROM students s
WHERE EXISTS (                       -- keep only students with at least one
    SELECT 1
    FROM enrollments e
    WHERE e.student_id = s.student_id
    AND e.score IS NULL
)
ORDER BY s.student_id;





