                                            PHASE 0
-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql (Phase 0)
-- Purpose : creates REGISTRAR_LOG + sequence, then runs the
--           three baseline SQL queries (snapshot of the data)
-- Rules   : R8 (log structure)
-- Author  : [Uwase cathy] | ID: [29078]
-- ===========================================
-- PHASE 0.1: CREATE REGISTRAR_LOG TABLE
--
--CREATE TABLE REGISTRAR_LOG (
--    log_id NUMBER PRIMARY KEY,
--    action VARCHAR2(30) NOT NULL,
--    student_id NUMBER,
--    course_id NUMBER,
--    details VARCHAR2(400),
--    logged_by VARCHAR2(30) DEFAULT USER,
--    logged_at DATE DEFAULT SYSDATE,
--
--    CONSTRAINT chk_log_action CHECK (
--        action IN (
--            'ENROLL',
--            'ENROLL_REJECTED',
--            'SCORE',
--            'SCORE_REJECTED',
--            'GPA_UPDATE'
--        )
--    )
--);


--CREATE SEQUENCE REGISTRAR_LOG_SEQ
--START WITH 1
--INCREMENT BY 1
--NOCACHE;

--
- ---------- 0.2 SQL baseline ----------
 
-- (a) Capacity overview: every course, highest fill rate first
--SELECT c.course_code,
--       c.course_name,
--       c.max_students,
--       COUNT(e.enrollment_id)                              AS active_enrollments,
--       c.max_students - COUNT(e.enrollment_id)             AS seats_left,
--       ROUND(COUNT(e.enrollment_id) / c.max_students * 100, 1) AS fill_rate_pct
--FROM   courses c
--       LEFT JOIN enrollments e
--              ON e.course_id = c.course_id
--             AND e.status = 'Active'
--GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
--ORDER  BY fill_rate_pct DESC;

--- (b) GPA check: stored GPA differs by more than 0.5 from the R7 GPA
--SELECT s.student_id,
--       s.first_name,
--       s.last_name,
--       s.gpa      AS stored_gpa,
--       r.r7_gpa    AS calculated_gpa
--FROM   students s
--JOIN (SELECT student_id,
--LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS r7_gpa
--FROM   enrollments
--WHERE  score IS NOT NULL
--GROUP  BY student_id) r
--ON r.student_id = s.student_id
--WHERE  ABS(s.gpa - r.r7_gpa) > 0.5
--ORDER  BY s.student_id;

--- (c) Waiting for grades: at least one enrollment without a score
--SELECT s.student_id,
--       s.first_name,
--       s.last_name,
--       (SELECT COUNT(*)
--        FROM   enrollments e2
--        WHERE  e2.student_id = s.student_id
--        AND    e2.score IS NULL) AS ungraded_courses
--FROM   students s
--WHERE  EXISTS (SELECT 1
--FROM   enrollments e
--WHERE  e.student_id = s.student_id
--AND    e.score IS NULL)
--ORDER  BY ungraded_courses DESC, s.student_id;


                                    
