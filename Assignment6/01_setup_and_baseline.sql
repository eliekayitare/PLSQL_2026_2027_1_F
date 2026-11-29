-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL baseline
-- Purpose : creates ENROLLMENT_AUDIT and its sequence, then captures
--           the three data-quality baselines the triggers are
--           measured against
-- Objects : table ENROLLMENT_AUDIT, sequence ENROLLMENT_AUDIT_SEQ
-- Rules   : R7 (audit table), R1/R4/R5 (baseline queries)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Run AFTER the Assignment 5 packages are installed and BEFORE any
-- Assignment 6 trigger exists.
--
-- The audit table is built with CREATE TABLE AS SELECT ... WHERE 1=0
-- so its enrollment columns have exactly the same data types as
-- ENROLLMENTS. The primary key, action check and defaults are added
-- afterwards. The script is idempotent: a second run leaves the table
-- and sequence untouched.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN table_name   FORMAT A24 HEADING 'TABLE'
COLUMN column_name  FORMAT A20 HEADING 'COLUMN'
COLUMN data_type    FORMAT A18 HEADING 'TYPE'
COLUMN nullable     FORMAT A4  HEADING 'NULL'
COLUMN course_code  FORMAT A10 HEADING 'CODE'
COLUMN student_name FORMAT A28 HEADING 'STUDENT'
COLUMN stored_grade FORMAT A6  HEADING 'STORED'
COLUMN correct_grade FORMAT A7 HEADING 'CORRECT'
COLUMN score        FORMAT 999.99 HEADING 'SCORE'
COLUMN max_students FORMAT 9999 HEADING 'MAX'
COLUMN active_enrollments FORMAT 9999 HEADING 'ACTIVE'
COLUMN problem      FORMAT A12 HEADING 'PROBLEM'
COLUMN grade_mismatches FORMAT 9999 HEADING 'GRADE_MISMATCH'
COLUMN capacity_problems FORMAT 9999 HEADING 'OVER_CAPACITY'
COLUMN formatting_problems FORMAT 9999 HEADING 'BAD_FORMAT'


-- ---------------------------------------------------------------
-- 0.1  The audit table and sequence (R7)
-- ---------------------------------------------------------------
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM   user_tables
    WHERE  table_name = 'ENROLLMENT_AUDIT';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE q'[
            CREATE TABLE enrollment_audit AS
            SELECT CAST(0 AS NUMBER)             AS audit_id,
                   e.enrollment_id               AS enrollment_id,
                   e.student_id                  AS student_id,
                   e.course_id                   AS course_id,
                   CAST('I' AS CHAR(1))          AS action,
                   e.status                      AS old_status,
                   e.status                      AS new_status,
                   e.score                       AS old_score,
                   e.score                       AS new_score,
                   e.grade                       AS old_grade,
                   e.grade                       AS new_grade,
                   CAST(NULL AS VARCHAR2(30))    AS changed_by,
                   CAST(NULL AS TIMESTAMP(6))    AS changed_at
            FROM   enrollments e
            WHERE  1 = 0]';

        EXECUTE IMMEDIATE
            'ALTER TABLE enrollment_audit ADD CONSTRAINT pk_enrollment_audit PRIMARY KEY (audit_id)';

        EXECUTE IMMEDIATE
            'ALTER TABLE enrollment_audit ADD CONSTRAINT ck_enrollment_audit_action CHECK (action IN (''I'', ''U'', ''D''))';

        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already present.');
    END IF;

    -- The old_* columns must accept NULL for an INSERT and the new_*
    -- columns must accept NULL for a DELETE. CTAS copies the source
    -- NOT NULL flags on some Oracle versions and not others, so only
    -- the NOT NULL ones are relaxed: MODIFY (col NULL) on an already
    -- nullable column raises ORA-01451.
    FOR r IN (SELECT column_name
              FROM   user_tab_columns
              WHERE  table_name = 'ENROLLMENT_AUDIT'
              AND    column_name IN ('OLD_STATUS', 'NEW_STATUS',
                                     'OLD_SCORE', 'NEW_SCORE',
                                     'OLD_GRADE', 'NEW_GRADE')
              AND    nullable = 'N')
    LOOP
        EXECUTE IMMEDIATE
            'ALTER TABLE enrollment_audit MODIFY (' ||
            r.column_name || ' NULL)';
    END LOOP;

    -- R7 needs the author and the moment of every change.
    EXECUTE IMMEDIATE
        'ALTER TABLE enrollment_audit MODIFY (changed_by DEFAULT USER, changed_at DEFAULT SYSTIMESTAMP)';

    EXECUTE IMMEDIATE
        'COMMENT ON TABLE enrollment_audit IS ''Old/new values for every ENROLLMENTS change (R7).''';

    SELECT COUNT(*) INTO v_count
    FROM   user_sequences
    WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE NOCYCLE';
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already present, left untouched.');
    END IF;
END;
/

DESC enrollment_audit;

SELECT sequence_name, last_number
FROM   user_sequences
WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';


-- ---------------------------------------------------------------
-- 0.2  Baseline 1: stored grade is not the grade R5 gives
-- ---------------------------------------------------------------
-- The CASE below is the R5 mapping written out in ordinary SQL.
-- It is deliberately not a call to reg_util_pkg: this baseline must
-- show the data before any trigger or package rule is applied.
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score IS NULL THEN NULL
           WHEN e.score >= 90   THEN 'A'
           WHEN e.score >= 80   THEN 'B'
           WHEN e.score >= 70   THEN 'C'
           WHEN e.score >= 60   THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM   enrollments e
       JOIN students s ON s.student_id = e.student_id
       JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    (e.grade IS NULL
        OR e.grade <> CASE
                         WHEN e.score >= 90 THEN 'A'
                         WHEN e.score >= 80 THEN 'B'
                         WHEN e.score >= 70 THEN 'C'
                         WHEN e.score >= 60 THEN 'D'
                         ELSE 'F'
                     END)
ORDER  BY e.enrollment_id;


-- ---------------------------------------------------------------
-- 0.3  Baseline 2: Active enrollments exceed max_students
-- ---------------------------------------------------------------
-- UPPER() is used because the lab data's status case is not
-- guaranteed. An empty result is a valid, healthy baseline.
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
       JOIN enrollments e ON e.course_id = c.course_id
WHERE  UPPER(e.status) = 'ACTIVE'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;


-- ---------------------------------------------------------------
-- 0.4  Baseline 3: names or e-mail not in canonical form
-- ---------------------------------------------------------------
SELECT s.student_id,
       s.first_name,
       s.last_name,
       s.email,
       CASE
           WHEN s.email IS NULL OR s.email <> LOWER(s.email)
               THEN 'EMAIL'
           WHEN s.first_name IS NULL
                OR s.first_name <> INITCAP(TRIM(s.first_name))
               THEN 'FIRST_NAME'
           WHEN s.last_name IS NULL
                OR s.last_name <> INITCAP(TRIM(s.last_name))
               THEN 'LAST_NAME'
           ELSE 'OTHER'
       END AS problem
FROM   students s
WHERE  s.email IS NULL
   OR  s.email <> LOWER(s.email)
   OR  s.first_name IS NULL
   OR  s.first_name <> INITCAP(TRIM(s.first_name))
   OR  s.last_name IS NULL
   OR  s.last_name <> INITCAP(TRIM(s.last_name))
ORDER  BY s.student_id;


-- ---------------------------------------------------------------
-- 0.5  The numbers for the README (run the three queries again
--      after 07 and compare)
-- ---------------------------------------------------------------
SELECT
    (SELECT COUNT(*)
     FROM   enrollments e
     WHERE  e.score IS NOT NULL
     AND    (e.grade IS NULL
             OR e.grade <> CASE
                               WHEN e.score >= 90 THEN 'A'
                               WHEN e.score >= 80 THEN 'B'
                               WHEN e.score >= 70 THEN 'C'
                               WHEN e.score >= 60 THEN 'D'
                               ELSE 'F'
                           END)) AS grade_mismatches,
    (SELECT COUNT(*)
     FROM   (SELECT c.course_id
             FROM   courses c
                    JOIN enrollments e ON e.course_id = c.course_id
             WHERE  UPPER(e.status) = 'ACTIVE'
             GROUP  BY c.course_id, c.max_students
             HAVING COUNT(*) > c.max_students)) AS capacity_problems,
    (SELECT COUNT(*)
     FROM   students s
     WHERE  s.email IS NULL
        OR  s.email <> LOWER(s.email)
        OR  s.first_name IS NULL
        OR  s.first_name <> INITCAP(TRIM(s.first_name))
        OR  s.last_name IS NULL
        OR  s.last_name <> INITCAP(TRIM(s.last_name))) AS formatting_problems
FROM dual;

-- Record these three numbers in the README. The expected healthy
-- readings are 0, 0 and 0. A non-zero baseline is not a failure of
-- Assignment 6; it is the size of the problem the triggers must fix.