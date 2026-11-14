
-- =====================================================================
-- File    : 01_setup_and_baseline.sql
-- Phase   : 0 - Setup and SQL baseline
-- Author  : Umulisa Rugira Cynthia | ID: 29581
-- Course  : INSY 8311 - Database Development with PL/SQL
-- =====================================================================

SET SERVEROUTPUT ON;

-- =====================================================================
--0.1 : the log table 
-- =====================================================================

begin
    execute immediate 'drop table registrar_log purge';
exception
    when others then
        if sqlcode != -942 then   -- -942 = table or view does not exist
            raise;
        end if;
end;
/

begin
    execute immediate 'drop sequence registrar_log_seq';
exception
    when others then
        if sqlcode != -2289 then  -- -2289 = sequence does not exist
            raise;
        end if;
end;
/

create table registrar_log (
    log_id      number         constraint registrar_log_pk primary key,
    action      varchar2(30)   constraint registrar_log_action_nn not null,
    student_id  number,
    course_id   number,
    details     varchar2(400),
    logged_by   varchar2(30)   default user,
    logged_at   date           default sysdate,
    constraint registrar_log_action_ck
        check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                          'SCORE_REJECTED', 'GPA_UPDATE'))
);


-- 0.2 SQL baseline queries

-- Query 1: Capacity overview
-- Shows all courses (even with 0 enrollments) ordered by fill rate descending
SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments,
    c.max_students - COUNT(e.enrollment_id) AS seats_left,
    ROUND((COUNT(e.enrollment_id) / c.max_students) * 100, 1) AS fill_rate_percent
FROM courses c
LEFT JOIN enrollments e
    ON e.course_id = c.course_id
   AND e.status = 'Active'
GROUP BY c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_percent DESC;

-- Query 2: GPA check
-- Checks students whose stored GPA is different from Rule R7 calculated GPA by > 0.5
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    s.gpa AS stored_gpa,
    LEAST(4.00, ROUND(AVG(e.score) / 25, 2)) AS calculated_gpa,
    ABS(s.gpa - LEAST(4.00, ROUND(AVG(e.score) / 25, 2))) AS difference
FROM students s
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(4.00, ROUND(AVG(e.score) / 25, 2))) > 0.5;

-- Query 3: Waiting for grades
-- Uses subquery/EXISTS to find students the ones with ungraded enrollments
SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    (SELECT COUNT(*)
       FROM enrollments e
      WHERE e.student_id = s.student_id
        AND e.score IS NULL
    ) AS ungraded_courses
FROM students s
WHERE EXISTS (
    SELECT 1 
      FROM enrollments e
     WHERE e.student_id = s.student_id
       AND e.score IS NULL
)
ORDER BY s.student_id;