--============================================================
-----FILE   : 01_setup_and_baseline.sql
-----Phase  : 0 (Setup and SQL baseline)
----Author : Nurssah Ufitinema | ID: 29584
------============================================================
------Phase 0: Setup and SQL Baseline
SET SERVEROUTPUT ON;

----=========================================================
-- 0.1 The audit table and its sequence
-----=========================================================

------first we remove the old table and sequence if they exist,
-----so this script can be run many times without errors.
---942 means "table does not exist", -2289 means "sequence does not exist".
--          We ignore only these two errors, any other error is still raised.
BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE enrollment_audit';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN
            RAISE;
        END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE enrollment_audit_seq';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -2289 THEN
            RAISE;
        END IF;
END;
/

-------the sequence gives a new number for every audit row (audit_id).
CREATE SEQUENCE enrollment_audit_seq
    START WITH 1
    INCREMENT BY 1
    NOCACHE;

-----the table keeps the history of every change on ENROLLMENTS.
------The data types are the same as in ENROLLMENTS.
CREATE TABLE enrollment_audit (
    audit_id      NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
    enrollment_id NUMBER,
    student_id    NUMBER,
    course_id     NUMBER,
-------action is one letter: I = insert, U = update, D = delete.
    action        CHAR(1)       CONSTRAINT chk_enrollment_audit_action
                                CHECK (action IN ('I', 'U', 'D')),
    old_status    VARCHAR2(20),
    new_status    VARCHAR2(20),
    old_score     NUMBER(5,2),
    new_score     NUMBER(5,2),
    old_grade     VARCHAR2(2),
    new_grade     VARCHAR2(2),
------ these two columns fill themselves with the user name and the time.
    changed_by    VARCHAR2(30)  DEFAULT USER,
    changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP
);

---- quick check that the table was created with the right columns.
DESCRIBE enrollment_audit;

----------------------------------------------------------------
----0.2 SQL baseline: three queries, run BEFORE any trigger exists.
----Keep the output (screenshot) and count the rows for your README.
----------------------------------------------------------------

----Query 1: Grade mismatches
---- we look at every enrollment that has a score (a graded enrollment).
---- the CASE expression gives the correct grade from the score (rule R5).
---- the row is shown when the stored grade is empty or different from the correct grade.
SELECT enrollments.enrollment_id,
       students.first_name || ' ' || students.last_name AS student_name,
       courses.course_code,
       enrollments.score,
       enrollments.grade AS stored_grade,
       CASE
           WHEN enrollments.score >= 90 THEN 'A'
           WHEN enrollments.score >= 80 THEN 'B'
           WHEN enrollments.score >= 70 THEN 'C'
           WHEN enrollments.score >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM   enrollments
       JOIN students ON enrollments.student_id = students.student_id
       JOIN courses  ON enrollments.course_id  = courses.course_id
WHERE  enrollments.score IS NOT NULL
AND    (   enrollments.grade IS NULL
        OR enrollments.grade <>
           CASE
               WHEN enrollments.score >= 90 THEN 'A'
               WHEN enrollments.score >= 80 THEN 'B'
               WHEN enrollments.score >= 70 THEN 'C'
               WHEN enrollments.score >= 60 THEN 'D'
               ELSE 'F'
           END)
ORDER BY enrollments.enrollment_id;

----Query 2: Capacity check
---- we count the Active enrollments of each course (GROUP BY).
---- HAVING keeps only the courses where the count is bigger than max_students.
---- an empty result is a valid answer (it means no course is over capacity).
SELECT courses.course_code,
       courses.max_students,
       COUNT(*) AS active_enrollments
FROM   courses
       JOIN enrollments ON enrollments.course_id = courses.course_id
WHERE  enrollments.status = 'Active'
GROUP BY courses.course_id, courses.course_code, courses.max_students
HAVING COUNT(*) > courses.max_students
ORDER BY courses.course_code;

----Query 3: Formatting check
---- LOWER(email) is the correct form of the e-mail.
----- INITCAP(name) is the correct form of a name (first letter big, the rest small).
------ a student is shown when one of the three values is different from its correct form.
SELECT students.student_id,
       students.first_name,
       students.last_name,
       students.email
FROM   students
WHERE  students.email      <> LOWER(students.email)
OR     students.first_name <> INITCAP(students.first_name)
OR     students.last_name  <> INITCAP(students.last_name)
ORDER BY students.student_id;