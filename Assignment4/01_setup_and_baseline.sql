SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 200

--Phase 0
-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql (Phase 0)
-- Purpose : creates REGISTRAR_LOG and REGISTRAR_LOG_SEQ, then runs the three
--           baseline SQL queries (capacity, GPA check, waiting for grades)
-- Author  : [Umuhire Kevine] | ID: [28877]
-- ===========================================
--------------------------------------------------------------------------------
-- 0.1  REGISTRAR_LOG table + sequence (re-runnable)
--------------------------------------------------------------------------------
BEGIN
EXECUTE IMMEDIATE 'DROP TABLE registrar_log PURGE';
EXCEPTION WHEN OTHERS THEN
IF SQLCODE != -942 THEN RAISE; END IF;   -- ORA-00942: table not found
END;
/
BEGIN
EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION WHEN OTHERS THEN
IF SQLCODE != -2289 THEN RAISE; END IF;  -- ORA-02289: sequence not found
END;
/
CREATE TABLE registrar_log (
log_id NUMBER CONSTRAINT pk_registrar_log PRIMARY KEY,
action VARCHAR2(30) NOT NULL,
student_id  NUMBER,
course_id NUMBER,
details VARCHAR2(400),
logged_by VARCHAR2(30) DEFAULT USER,
logged_at DATE DEFAULT SYSDATE,
CONSTRAINT ck_registrar_log_action CHECK (
action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')));

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE;
--------------------------------------------------------------------------------

-- (a) Capacity overview: every course, Active enrollments, seats left, fill rate
SELECT c.course_code,
c.course_name,
c.max_students,
COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
c.max_students - COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS seats_left,
ROUND(100 * COUNT(CASE WHEN e.status = 'Active' THEN 1 END)
/ NULLIF(c.max_students, 0), 1) AS fill_rate_pct
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC NULLS LAST;

-- (b) GPA check: stored GPA differs by more than 0.5 from the R7 GPA
--     R7: LEAST(ROUND(AVG(score)/25, 2), 4) over graded enrollments.
--     Students with no graded enrollment are left out on purpose, because R7
--     only recalculates the GPA when at least one graded course exists.
WITH calc AS (
SELECT s.student_id,s.first_name,s.last_name,s.gpa AS stored_gpa,
LEAST(ROUND(AVG(e.score) / 25, 2), 4) AS rule_gpa,
COUNT(e.score) AS graded_courses FROM students s
JOIN enrollments e ON e.student_id = s.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa)
SELECT student_id, first_name, last_name, stored_gpa, rule_gpa,
ROUND(ABS(stored_gpa - rule_gpa), 2) AS diff
FROM calc WHERE ABS(stored_gpa - rule_gpa) > 0.5
ORDER BY diff DESC;
-- (c) Waiting for grades: students with at least one ungraded enrollment (EXISTS, no join)
SELECT s.student_id,s.first_name,s.last_name,
(SELECT COUNT(*) FROM enrollments e
WHERE e.student_id = s.student_id AND e.score IS NULL) AS ungraded_courses
FROM students s
WHERE EXISTS (SELECT 1 FROM enrollments e
WHERE e.student_id = s.student_id AND e.score IS NULL)
ORDER BY ungraded_courses DESC, s.student_id;