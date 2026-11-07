-- ===========================================
-- PHASE 0: Setup and SQL Baseline (`01_setup_and_baseline.sql`)
-- ===========================================
-- 1. Drop existing audit log table and sequence if they exist
BEGIN EXECUTE IMMEDIATE 'DROP TABLE registrar_log CASCADE CONSTRAINTS';
EXCEPTION
WHEN OTHERS THEN NULL;
END;
/ BEGIN EXECUTE IMMEDIATE 'DROP SEQUENCE registrar_log_seq';
EXCEPTION
WHEN OTHERS THEN NULL;
END;
/ -- 2. Create Audit Table (Rule R8)
CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL CONSTRAINT chk_registrar_action CHECK (
        action IN (
            'ENROLL',
            'ENROLL_REJECTED',
            'SCORE',
            'SCORE_REJECTED',
            'GPA_UPDATE'
        )
    ),
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE
);
-- 3. Create Sequence
CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE;
/ -- ===========================================
-- BASELINE QUERY 1: Course Capacity Overview
-- ===========================================
SET LINESIZE 200;
SET PAGESIZE 100;
SELECT c.course_code,
    c.course_name,
    c.max_students,
    NVL(e.active_count, 0) AS active_enrollments,
    c.max_students - NVL(e.active_count, 0) AS seats_left,
    ROUND(
        (NVL(e.active_count, 0) / c.max_students) * 100,
        1
    ) AS fill_rate_pct
FROM courses c
    LEFT JOIN (
        SELECT course_id,
            COUNT(*) AS active_count
        FROM enrollments
        WHERE status = 'Active'
        GROUP BY course_id
    ) e ON c.course_id = e.course_id
ORDER BY fill_rate_pct DESC;
-- ===========================================
-- BASELINE QUERY 2: GPA Discrepancy Check
-- ===========================================
SELECT s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    ROUND(
        NVL(
            (
                SELECT AVG(en.score) / 25
                FROM enrollments en
                WHERE en.student_id = s.student_id
                    AND en.score IS NOT NULL
            ),
            s.gpa
        ),
        2
    ) AS calculated_gpa
FROM students s
WHERE ABS(
        s.gpa - NVL(
            (
                SELECT AVG(en.score) / 25
                FROM enrollments en
                WHERE en.student_id = s.student_id
                    AND en.score IS NOT NULL
            ),
            s.gpa
        )
    ) > 0.5;
-- ===========================================
-- BASELINE QUERY 3: Ungraded Enrollments
-- ===========================================
SELECT s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    (
        SELECT COUNT(*)
        FROM enrollments en
        WHERE en.student_id = s.student_id
            AND en.score IS NULL
    ) AS ungraded_count
FROM students s
WHERE EXISTS (
        SELECT 1
        FROM enrollments en
        WHERE en.student_id = s.student_id
            AND en.score IS NULL
    );