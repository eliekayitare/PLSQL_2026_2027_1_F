-- =====================================================================
-- ARMS - check the loaded dataset and answer the first questions.
-- Run after: EXEC pkg_load.run_load(p_user_id => 1);
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- ---------------------------------------------------------------------
-- 1. How many rows does each table have?
-- ---------------------------------------------------------------------
SELECT 'STUDENTS'             AS table_name, COUNT(*) AS row_count FROM Students             UNION ALL
SELECT 'STUDENT_PROFILES',     COUNT(*) FROM Student_Profiles     UNION ALL
SELECT 'COURSES',              COUNT(*) FROM Courses              UNION ALL
SELECT 'INSTRUCTORS',          COUNT(*) FROM Instructors          UNION ALL
SELECT 'TERMS',                COUNT(*) FROM Terms                UNION ALL
SELECT 'TEACHING_ASSIGNMENTS', COUNT(*) FROM Teaching_Assignments UNION ALL
SELECT 'ENROLLMENTS',          COUNT(*) FROM Enrollments          UNION ALL
SELECT 'GRADES',               COUNT(*) FROM Grades               UNION ALL
SELECT 'ASSESSMENTS',          COUNT(*) FROM Assessments          UNION ALL
SELECT 'ASSESSMENT_RESULTS',   COUNT(*) FROM Assessment_Results   UNION ALL
SELECT 'LOAD_REJECTS',         COUNT(*) FROM Load_Rejects;

-- ---------------------------------------------------------------------
-- 2. Prove the tables and their keys exist (PK, FK and CHECK per table)
-- ---------------------------------------------------------------------
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END) AS pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END) AS fk,
       COUNT(CASE WHEN constraint_type = 'C' AND search_condition_vc NOT LIKE '%IS NOT NULL'
                  THEN 1 END)                          AS chk
FROM   user_constraints
WHERE  table_name NOT LIKE 'STG%'
AND    table_name NOT LIKE 'BIN$%'
GROUP  BY table_name
ORDER  BY table_name;

-- ---------------------------------------------------------------------
-- 3. The load: last run, rejects by reason, and a few rejected rows
-- ---------------------------------------------------------------------
SELECT run_id, status, rows_read, rows_loaded, rows_rejected, loaded_by,
       TO_CHAR(started_at, 'DD-MON-YYYY HH24:MI:SS') AS started_at,
       ROUND((CAST(finished_at AS DATE) - CAST(started_at AS DATE)) * 86400) AS seconds
FROM   Load_Runs
ORDER  BY run_id DESC
FETCH FIRST 3 ROWS ONLY;

SELECT reason, source_file, COUNT(*) AS rejected
FROM   Load_Rejects
WHERE  run_id = (SELECT MAX(run_id) FROM Load_Runs WHERE status = 'DONE')
GROUP  BY reason, source_file
ORDER  BY rejected DESC;

SELECT reason, source_key, raw_value
FROM   Load_Rejects
WHERE  run_id = (SELECT MAX(run_id) FROM Load_Runs WHERE status = 'DONE')
ORDER  BY reject_id
FETCH FIRST 5 ROWS ONLY;

-- ---------------------------------------------------------------------
-- 4. First answers from the data
-- ---------------------------------------------------------------------
-- Q1. Pass rate of each course offering (Distinction + Pass)
SELECT c.title, e.term,
       COUNT(*)                                                            AS students,
       ROUND(100 * AVG(CASE WHEN e.final_result IN ('Distinction', 'Pass')
                            THEN 1 ELSE 0 END), 1)                         AS pass_pct,
       ROUND(100 * AVG(CASE WHEN e.final_result = 'Withdrawn'
                            THEN 1 ELSE 0 END), 1)                         AS withdrawn_pct
FROM   Enrollments e
JOIN   Courses c ON c.course_id = e.course_id
WHERE  e.final_result IS NOT NULL
GROUP  BY c.title, e.term
ORDER  BY c.title, e.term;

-- Q2. Average score per assessment type
SELECT a.assessment_type, COUNT(*) AS scores, ROUND(AVG(ar.score), 1) AS avg_score
FROM   Assessment_Results ar
JOIN   Assessments a ON a.assessment_id = ar.assessment_id
GROUP  BY a.assessment_type
ORDER  BY avg_score DESC;

-- Q3. Does earlier education change the result?
SELECT p.highest_education,
       COUNT(*)                                                            AS enrollments,
       ROUND(100 * AVG(CASE WHEN e.final_result IN ('Distinction', 'Pass')
                            THEN 1 ELSE 0 END), 1)                         AS pass_pct
FROM   Enrollments e
JOIN   Student_Profiles p ON p.student_id = e.student_id
GROUP  BY p.highest_education
ORDER  BY pass_pct DESC;

-- Q4. Grade distribution
SELECT TRIM(grade) AS grade, COUNT(*) AS students,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct
FROM   Grades
WHERE  course_id > 100
GROUP  BY TRIM(grade)
ORDER  BY grade;

-- Q5. Students who retook a course: how many passed the second time?
SELECT COUNT(*) AS retakes,
       SUM(CASE WHEN final_result IN ('Distinction', 'Pass') THEN 1 ELSE 0 END) AS passed_on_retake
FROM   Enrollments
WHERE  prev_attempts > 0;

-- ---------------------------------------------------------------------
-- 5. Instructor feature on real data: a former student of 2013 comes back
-- ---------------------------------------------------------------------
-- Instructor 102 taught module BBB in 2013; in 2014 instructor 108 took over
SELECT ta.term_name, c.title, i.instructor_id, i.name
FROM   Teaching_Assignments ta
JOIN   Courses c     ON c.course_id     = ta.course_id
JOIN   Instructors i ON i.instructor_id = ta.instructor_id
WHERE  c.title = 'OU Module BBB'
ORDER  BY ta.term_name;

-- Logged in as user 101 (instructor101 = Dr. Jean Bosco Mugisha, module AAA)
EXEC pkg_instructor_records.find_student(101, '11391');
EXEC pkg_instructor_records.get_student_record(101, 11391);
