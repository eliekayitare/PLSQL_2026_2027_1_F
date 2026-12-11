-- Check whether REGISTRAR_LOG exists
SELECT table_name
FROM user_tables
WHERE table_name = 'REGISTRAR_LOG';

-- Check whether REGISTRAR_LOG_SEQ exists
SELECT sequence_name
FROM user_sequences
WHERE sequence_name = 'REGISTRAR_LOG_SEQ';


DESC REGISTRAR_LOG;


-- PHASE 0.1: COMPLETE LOG TABLE VERIFICATION

-- 1. Check primary key and constraints
SELECT constraint_name,
       constraint_type,
       status,
       search_condition
FROM user_constraints
WHERE table_name = 'REGISTRAR_LOG';

-- 2. Check column defaults
SELECT column_name,
       data_default
FROM user_tab_columns
WHERE table_name = 'REGISTRAR_LOG'
ORDER BY column_id;

-- 3. Check sequence configuration
SELECT sequence_name,
       increment_by,
       last_number
FROM user_sequences
WHERE sequence_name = 'REGISTRAR_LOG_SEQ';


-- =====================================================
-- PHASE 0.2: SQL BASELINE
-- STEP 1: INSPECT REQUIRED TABLE COLUMNS
-- =====================================================

SELECT table_name,
       column_name,
       data_type
FROM user_tab_columns
WHERE table_name IN (
    'STUDENTS',
    'ENROLLMENTS',
    'COURSES',
    'DEPARTMENTS'
)
ORDER BY table_name, column_id;


-- PHASE 0.2: COMPLETE TABLE COLUMN INSPECTION

SELECT table_name,
       LISTAGG(
           column_name || ' (' || data_type || ')',
           ', '
       ) WITHIN GROUP (ORDER BY column_id) AS columns
FROM user_tab_columns
WHERE table_name IN (
    'STUDENTS',
    'ENROLLMENTS',
    'COURSES',
    'DEPARTMENTS'
)
GROUP BY table_name
ORDER BY table_name;



SELECT column_id, column_name, data_type
FROM user_tab_columns
WHERE table_name = 'COURSES'
ORDER BY column_id;



-- =====================================================
-- PHASE 0.2: SQL BASELINE
-- =====================================================


-- -----------------------------------------------------
-- 0.2.1 TUITION BASELINE
-- Students 1001 to 1010
-- R10: RWF 150,000 per credit
-- -----------------------------------------------------

SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    COUNT(e.enrollment_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
    AND e.status = 'Active'
LEFT JOIN courses c
    ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
ORDER BY s.student_id;


-- -----------------------------------------------------
-- 0.2.2 GRADE DISTRIBUTION
-- Computer Science courses
-- R6: Letter grades calculated using CASE
-- -----------------------------------------------------

SELECT
    c.course_code,
    COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS grade_A,
    COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_B,
    COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_C,
    COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_D,
    COUNT(CASE WHEN e.score < 60 THEN 1 END) AS grade_F,
    COUNT(CASE WHEN e.score IS NULL THEN 1 END) AS ungraded
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;


-- -----------------------------------------------------
-- 0.2.3 CURRENT DATABASE OBJECTS
-- Identify standalone functions and procedures
-- -----------------------------------------------------

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
