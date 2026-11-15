-- PHASE 0.1: CREATE REGISTRAR LOG TABLE
CREATE TABLE registrar_log (
    log_id     NUMBER PRIMARY KEY,
    action     VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id  NUMBER,
    details    VARCHAR2(400),
    logged_by  VARCHAR2(30) DEFAULT USER,
    logged_at  DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_action
    CHECK (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);

-- CREATE REGISTRAR LOG SEQUENCE
CREATE SEQUENCE registrar_log_seq
START WITH 1
INCREMENT BY 1
MINVALUE 1
NOMAXVALUE
NOCACHE
NOCYCLE;

-- PHASE 0.2.1: CAPACITY OVERVIEW
SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    c.max_students - COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS seats_left,
    ROUND(COUNT(CASE WHEN e.status = 'Active' THEN 1 END) / c.max_students * 100, 1) AS fill_rate_percent
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_percent DESC;

-- PHASE 0.2.2: GPA CHECK
WITH calculated_gpa AS (
    SELECT student_id,
           ROUND(LEAST(AVG(score) / 25, 4), 2) AS new_gpa
    FROM enrollments
    WHERE score IS NOT NULL
    GROUP BY student_id
)
SELECT s.student_id, s.first_name, s.last_name,
       s.gpa AS stored_gpa,
       cg.new_gpa AS calculated_gpa
FROM students s
JOIN calculated_gpa cg
    ON s.student_id = cg.student_id
WHERE ABS(s.gpa - cg.new_gpa) > 0.5;

-- PHASE 0.2.3: WAITING FOR GRADES
SELECT
    s.student_id, s.first_name, s.last_name,
    (SELECT COUNT(*)
     FROM enrollments e
     WHERE e.student_id = s.student_id
     AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (
    SELECT 1 FROM enrollments e
    WHERE e.student_id = s.student_id
    AND e.score IS NULL
);
