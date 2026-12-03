-- =====================================================================
-- 01_setup_and_baseline.sql  --  PHASE 0: audit table and SQL baseline
-- Run order: first. Safe to run more than once.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;
set linesize 200
set pagesize 100
column student_name  format a20
column course_code   format a11
column stored_grade  format a12
column correct_grade format a13
column first_name    format a12
column last_name     format a12
column email         format a28
column query         format a22

-- ===========================================
-- TASK 0.1: ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ
-- Purpose : the audit trail written by trg_enrollments_audit (R7).
--           Status, score and grade use the same data types as
--           ENROLLMENTS (VARCHAR2(20), NUMBER(5,2), VARCHAR2(2)).
--           Created only when missing, so the script can run again.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
declare
    v_count number;
begin
    select count(*) into v_count
    from user_tables
    where table_name = 'ENROLLMENT_AUDIT';

    if v_count = 0 then
        -- DDL cannot be written directly in PL/SQL, so it runs as dynamic SQL
        execute immediate q'[
            create table enrollment_audit (
                audit_id      number        primary key,
                enrollment_id number,
                student_id    number,
                course_id     number,
                action        char(1)       not null
                              constraint chk_enrollment_audit_action
                              check (action in ('I', 'U', 'D')),
                old_status    varchar2(20),
                new_status    varchar2(20),
                old_score     number(5,2),
                new_score     number(5,2),
                old_grade     varchar2(2),
                new_grade     varchar2(2),
                changed_by    varchar2(30)  default user,
                changed_at    timestamp     default systimestamp
            )]';
        dbms_output.put_line('ENROLLMENT_AUDIT created');
    else
        dbms_output.put_line('ENROLLMENT_AUDIT already exists - kept');
    end if;

    select count(*) into v_count
    from user_sequences
    where sequence_name = 'ENROLLMENT_AUDIT_SEQ';

    if v_count = 0 then
        execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1';
        dbms_output.put_line('ENROLLMENT_AUDIT_SEQ created');
    else
        dbms_output.put_line('ENROLLMENT_AUDIT_SEQ already exists - kept');
    end if;
end;
/

-- ===========================================
-- TASK 0.2a: Grade mismatches
-- Purpose : graded enrollments whose stored grade is not the grade
--           that R5 gives for the score (correct grade with CASE)
-- Rules   : R5
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select e.enrollment_id,
       s.first_name || ' ' || s.last_name  as student_name,
       c.course_code,
       e.score,
       e.grade                             as stored_grade,
       case
           when e.score >= 90 then 'A'
           when e.score >= 80 then 'B'
           when e.score >= 70 then 'C'
           when e.score >= 60 then 'D'
           else 'F'
       end                                 as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses  c on c.course_id  = e.course_id
where e.score is not null
  and nvl(e.grade, '-') <> case
                               when e.score >= 90 then 'A'
                               when e.score >= 80 then 'B'
                               when e.score >= 70 then 'C'
                               when e.score >= 60 then 'D'
                               else 'F'
                           end
order by e.enrollment_id;

-- ===========================================
-- TASK 0.2b: Capacity check
-- Purpose : courses with more Active enrollments than max_students
--           (GROUP BY + HAVING). An empty result means no course is
--           over capacity, which is a valid answer.
-- Rules   : R4
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select c.course_code,
       c.max_students,
       count(*) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id
where e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order by c.course_code;

-- ===========================================
-- TASK 0.2c: Formatting check
-- Purpose : students whose e-mail is not in lower case, or whose first
--           or last name is not in proper case
-- Rules   : R1
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select student_id, first_name, last_name, email
from students
where email      <> lower(email)
   or first_name <> initcap(first_name)
   or last_name  <> initcap(last_name)
order by student_id;

-- ===========================================
-- SUMMARY: number of rows returned by each baseline query
-- (recorded in the README and compared again in Phase 5)
-- ===========================================
select 'Grade mismatches' as query, count(*) as rows_returned
from enrollments
where score is not null
  and nvl(grade, '-') <> case
                             when score >= 90 then 'A'
                             when score >= 80 then 'B'
                             when score >= 70 then 'C'
                             when score >= 60 then 'D'
                             else 'F'
                         end
union all
select 'Courses over capacity', count(*)
from (select c.course_id
      from courses c
      join enrollments e on e.course_id = c.course_id
      where e.status = 'Active'
      group by c.course_id, c.max_students
      having count(*) > c.max_students)
union all
select 'Formatting problems', count(*)
from students
where email      <> lower(email)
   or first_name <> initcap(first_name)
   or last_name  <> initcap(last_name);

clear columns
