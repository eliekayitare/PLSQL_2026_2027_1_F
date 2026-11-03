-- ===========================================================
-- Assignment 4: AUCA Registrar Module
-- Phase 0: Setup and SQL baseline
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- Run as the lecturer user in XEPDB1 (run the whole file with F5)
-- ===========================================================
set serveroutput on
set linesize 200
set pagesize 100
column student_name format a25
column course_name  format a32
column course_code  format a10
column constraint_name format a30
column sequence_name   format a22

-- ===========================================================
-- TASK 0.1: The log table and the sequence
-- ===========================================================
prompt
prompt ===== 0.1 Log table and sequence =====

-- the file can be run again and again: the old table and sequence are dropped first
-- error -942 (table does not exist) and -2289 (sequence does not exist) are expected the first time, so only those are ignored
begin
  execute immediate 'drop table registrar_log purge';
exception
  when others then
    if sqlcode != -942 then
      raise;
    end if;
end;
/

begin
  execute immediate 'drop sequence registrar_log_seq';
exception
  when others then
    if sqlcode != -2289 then
      raise;
    end if;
end;
/

-- logged_by and logged_at fill themselves with USER and SYSDATE (rule R8)
-- the CHECK constraint only lets the five allowed actions in
create table registrar_log (
  log_id     number primary key,
  action     varchar2(30) not null,
  student_id number,
  course_id  number,
  details    varchar2(400),
  logged_by  varchar2(30) default user,
  logged_at  date default sysdate,
  constraint ck_registrar_log_action
    check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

create sequence registrar_log_seq start with 1 increment by 1;

-- proof that the table, the constraints and the sequence exist
desc registrar_log

select constraint_name, constraint_type
from user_constraints
where table_name = 'REGISTRAR_LOG'
order by constraint_type;

select sequence_name, min_value, increment_by
from user_sequences
where sequence_name = 'REGISTRAR_LOG_SEQ';

-- proof that the CHECK constraint works: this insert must fail with ORA-02290
prompt ===== 0.1 Proof: a wrong action is refused (ORA-02290 is expected) =====
insert into registrar_log (log_id, action) values (1, 'HELLO');

-- ===========================================================
-- TASK 0.2(a): Capacity overview
-- ===========================================================
prompt
prompt ===== 0.2(a) Capacity overview =====

-- LEFT JOIN keeps courses with no enrollments; the status test is in the ON clause so those courses are not lost
-- seats left = max_students minus Active enrollments; fill rate is in percent with 1 decimal
select c.course_code,
       c.course_name,
       c.max_students,
       count(e.enrollment_id) as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(count(e.enrollment_id) / c.max_students * 100, 1) as fill_rate_pct
from courses c
left join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_pct desc;

-- ===========================================================
-- TASK 0.2(b): GPA check
-- ===========================================================
prompt
prompt ===== 0.2(b) GPA check (stored gpa differs by more than 0.5 from rule R7) =====

-- rule R7: average of the graded scores / 25, rounded to 2 decimals and never above 4.00
-- only graded enrollments (score is not null) are used, HAVING keeps the students whose gap is bigger than 0.5
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       s.gpa as stored_gpa,
       least(round(avg(e.score) / 25, 2), 4) as r7_gpa
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name, s.gpa
having abs(s.gpa - least(round(avg(e.score) / 25, 2), 4)) > 0.5
order by s.student_id;

-- ===========================================================
-- TASK 0.2(c): Waiting for grades
-- ===========================================================
prompt
prompt ===== 0.2(c) Students waiting for grades =====

-- EXISTS finds students with at least one enrollment without a score (no join, as the task asks)
-- the scalar subquery counts the ungraded courses of each of those students
select s.student_id,
       s.first_name || ' ' || s.last_name as student_name,
       (select count(*)
        from enrollments e2
        where e2.student_id = s.student_id
        and e2.score is null) as ungraded_courses
from students s
where exists (select 1
              from enrollments e
              where e.student_id = s.student_id
              and e.score is null)
order by ungraded_courses desc, s.student_id;
