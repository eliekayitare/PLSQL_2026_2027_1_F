-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL baseline
-- Purpose : guarantees REGISTRAR_LOG and its sequence exist, then
--           captures the snapshot Registrar Module 2.0 is measured
--           against
-- Objects : table REGISTRAR_LOG, sequence REGISTRAR_LOG_SEQ
--           (created only when missing, so this runs unchanged on a
--           fresh lab database and on the Assignment 4 database)
-- Rules   : R7, R8, R10
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Keep the output of Q1-Q4. The integration test and the README
-- compare against these numbers.
-- The module reads every threshold from REG_CONSTANTS_PKG. The
-- literals in the Phase 0 queries (0.5, 25, 4.00, 150000) exist only
-- because the packages do not exist yet at this point.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET LINESIZE 200
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN course_code        FORMAT A10  HEADING 'CODE'
COLUMN course_name        FORMAT A32  HEADING 'COURSE'
COLUMN max_students       FORMAT 9999 HEADING 'MAX'
COLUMN active_enrollments FORMAT 9999 HEADING 'ACTIVE'
COLUMN seats_left         FORMAT 9999 HEADING 'SEATS'
COLUMN fill_rate_pct      FORMAT 990.9 HEADING 'FILL%'
COLUMN student_name       FORMAT A26  HEADING 'STUDENT'
COLUMN stored_gpa         FORMAT 9.99 HEADING 'STORED'
COLUMN r7_gpa             FORMAT 9.99 HEADING 'R7_GPA'
COLUMN abs_diff           FORMAT 9.99 HEADING 'DIFF'
COLUMN ungraded_courses   FORMAT 9999 HEADING 'UNGRADED'
COLUMN active_credit_rows FORMAT 99999 HEADING 'CREDIT_ROWS'
COLUMN active_credits     FORMAT 999999 HEADING 'CREDITS'
COLUMN total_tuition      FORMAT 9999999999 HEADING 'TOTAL_TUITION'


-- ---------------------------------------------------------------
-- 0.1  The audit table (R8), created only when missing
-- ---------------------------------------------------------------
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM   user_tables
    WHERE  table_name = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE registrar_log (
                log_id      NUMBER          CONSTRAINT pk_registrar_log PRIMARY KEY,
                action      VARCHAR2(30)    NOT NULL,
                student_id  NUMBER,
                course_id   NUMBER,
                details     VARCHAR2(400),
                logged_by   VARCHAR2(30)    DEFAULT USER,
                logged_at   DATE            DEFAULT SYSDATE,
                CONSTRAINT ck_registrar_log_action CHECK (
                    action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                               'SCORE_REJECTED', 'GPA_UPDATE')
                )
            )]';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already present, left untouched.');
    END IF;

    SELECT COUNT(*) INTO v_count
    FROM   user_sequences
    WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE NOCYCLE';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already present, left untouched.');
    END IF;
END;
/

SELECT (SELECT COUNT(*) FROM students)      AS students,
       (SELECT COUNT(*) FROM courses)       AS courses,
       (SELECT COUNT(*) FROM enrollments)   AS enrollments,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows
FROM   dual;

-- The integration test assumes an empty log for clean action counts.
-- If log_rows is not 0, clear it before running 06 and say so in the report.


-- ---------------------------------------------------------------
-- 0.2  Baseline snapshot
-- ---------------------------------------------------------------

-- Q1. Capacity overview: every course appears, fill rate in percent
--     with one decimal, highest first.
WITH active_counts AS (
    SELECT course_id, COUNT(*) AS active_enrollments
    FROM   enrollments
    WHERE  UPPER(status) = 'ACTIVE'
    GROUP  BY course_id
)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       NVL(a.active_enrollments, 0) AS active_enrollments,
       c.max_students - NVL(a.active_enrollments, 0) AS seats_left,
       ROUND(100 * NVL(a.active_enrollments, 0)
             / NULLIF(c.max_students, 0), 1) AS fill_rate_pct
FROM   courses c
       LEFT JOIN active_counts a ON a.course_id = c.course_id
ORDER  BY fill_rate_pct DESC NULLS LAST,
          c.course_code;

-- Q2. GPA check: stored GPA against what R7 gives.
WITH r7 AS (
    SELECT student_id,
           LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS r7_gpa
    FROM   enrollments
    WHERE  score IS NOT NULL
    GROUP  BY student_id
)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa AS stored_gpa,
       r.r7_gpa,
       ABS(s.gpa - r.r7_gpa) AS abs_diff
FROM   students s
       JOIN r7 r ON r.student_id = s.student_id
WHERE  s.gpa IS NULL
   OR  ABS(s.gpa - r.r7_gpa) > 0.5
ORDER  BY abs_diff DESC NULLS LAST,
          s.student_id;

-- Q3. Waiting for grades: students with at least one ungraded
--     enrollment, counted with a subquery, not a join.
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC,
          s.student_id;

-- Q4. Tuition baseline for R10: 150,000 per credit over Active
--     enrollments. The module will compute the same figure through
--     REG_CONSTANTS_PKG.C_TUITION_PER_CREDIT.
SELECT COUNT(*) AS active_credit_rows,
       SUM(NVL(c.credits, 0)) AS active_credits,
       SUM(NVL(c.credits, 0)) * 150000 AS total_tuition
FROM   enrollments e
       JOIN courses c ON c.course_id = e.course_id
WHERE  UPPER(e.status) = 'ACTIVE';
