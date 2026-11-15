-- ===========================================
-- PHASE 0.1: CREATE REGISTRAR_LOG TABLE
-- ===========================================
-- Purpose : Stores all Registrar Module activities
-- Rules   : R8
-- Author: Uwera Justine | ID: 28866
-- ===========================================
CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_action
    CHECK (
        action IN (
            'ENROLL',
            'ENROLL_REJECTED',
            'SCORE',
            'SCORE_REJECTED',
            'GPA_UPDATE'
        )
    )
);

-- sequence starting from 1
CREATE SEQUENCE registrar_log_seq
START WITH 1
INCREMENT BY 1
NOCACHE;
-- ===========================================
-- PHASE 0.2.1: CAPACITY OVERVIEW
-- Purpose : Shows course capacity and available seats
-- Author: Uwera Justine | ID: 28866
-- ===========================================
SELECT
    c.course_code,course_name, c.max_students, COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    c.max_students - COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS seats_left,
    CASE   WHEN c.max_students > 0 THEN ROUND( COUNT(CASE WHEN e.status = 'Active' THEN 1
    END) / c.max_students * 100,1)
        ELSE 0
    END AS fill_rate_percent
FROM courses c LEFT JOIN enrollments e ON c.course_id = e.course_id GROUP BY c.course_id, c.course_code, c.course_name,  c.max_students
ORDER BY fill_rate_percent DESC;
-- ===========================================
-- PHASE 0.2.2: GPA CHECK
-- Purpose : Compares stored GPA with calculated GPA
-- Rules   : R7
-- Author: Uwera Justine | ID: 28866
-- ===========================================
SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,
    LEAST(
        ROUND(AVG(e.score) / 25, 2),
        4.00
    ) AS calculated_gpa
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa
HAVING
    s.gpa IS NULL
    OR ABS( s.gpa - LEAST(  ROUND(AVG(e.score) / 25, 2),  4.00)
    ) > 0.5;
    
-- ===========================================
-- PHASE 0.2.3: WAITING FOR GRADES
-- Purpose : Finds students waiting for grades
-- Author: Uwera Justine | ID: 28866
-- ===========================================
SELECT
    s.student_id, s.first_name,  s.last_name,
    (
        SELECT COUNT(*)
        FROM enrollments e
        WHERE e.student_id = s.student_id
        AND e.score IS NULL
    ) AS ungraded_courses
FROM students s
WHERE EXISTS (
    SELECT 1
    FROM enrollments e
    WHERE e.student_id = s.student_id
    AND e.score IS NULL
)
ORDER BY s.student_id;    


SELECT COUNT(*) AS total_enrollments
FROM enrollments;

SELECT COUNT(*) AS total_students
FROM students;

SELECT COUNT(*) AS total_courses
FROM courses;