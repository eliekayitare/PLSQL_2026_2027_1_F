
Open a brand new Notepad, copy everything in the box below, paste it in, and save it as `01_setup_and_baseline.sql` (Make sure to change "Save as type" to **All Files (*.*)**).

```sql
-- ==========================================
-- Phase 0: Setup and SQL Baseline
-- ==========================================

-- 0.1 The log table
CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1;

CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,
    CONSTRAINT chk_action CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

-- 0.2 SQL baseline (recap of SQL)

-- Query 1: Capacity overview
SELECT 
    course_code, 
    course_name, 
    max_students, 
    (SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id AND status = 'Active') AS active_enrollments, 
    fn_seats_left(course_id) AS seats_left, 
    ROUND(((SELECT COUNT(*) FROM enrollments e WHERE e.course_id = c.course_id AND status = 'Active') / max_students) * 100, 1) AS fill_rate
FROM courses c
ORDER BY fill_rate DESC;

-- Query 2: GPA check
SELECT s.student_id, s.gpa AS stored_gpa, ROUND(AVG(e.score)/25, 2) AS calculated_gpa
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.gpa
HAVING ABS(s.gpa - ROUND(AVG(e.score)/25, 2)) > 0.5;

-- Query 3: Waiting for grades
SELECT student_id, first_name, last_name,
    (SELECT COUNT(*) FROM enrollments e WHERE e.student_id = s.student_id AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1 FROM enrollments e WHERE e.student_id = s.student_id AND e.score IS NULL)
ORDER BY ungraded_courses DESC;
```

