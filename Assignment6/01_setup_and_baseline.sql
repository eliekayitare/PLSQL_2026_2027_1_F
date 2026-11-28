-- Run as the lecturer user in XEPDB1, before any trigger of this assignment exists
set serveroutput on size unlimited

-- ===========================================
-- TASK 0.1: ENROLLMENT_AUDIT table and sequence
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_count number;
begin
  select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';
  if v_count = 0 then
    -- the old/new columns are copied from ENROLLMENTS, so they have exactly the same data types
    execute immediate q'[create table enrollment_audit as
      select enrollment_id, student_id, course_id,
             status as old_status, status as new_status,
             score  as old_score,  score  as new_score,
             grade  as old_grade,  grade  as new_grade
      from enrollments where 1 = 0]';
    execute immediate q'[alter table enrollment_audit add (
      audit_id   number,
      action     char(1),
      changed_by varchar2(30) default user,
      changed_at timestamp default systimestamp)]';
    execute immediate 'alter table enrollment_audit add constraint pk_enrollment_audit primary key (audit_id)';
    execute immediate q'[alter table enrollment_audit add constraint ck_enrollment_audit_action
      check (action in ('I','U','D'))]';
    dbms_output.put_line('ENROLLMENT_AUDIT created');
  else
    dbms_output.put_line('ENROLLMENT_AUDIT already exists, kept as it is');
  end if;

  select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  if v_count = 0 then
    execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1';
    dbms_output.put_line('ENROLLMENT_AUDIT_SEQ created');
  else
    dbms_output.put_line('ENROLLMENT_AUDIT_SEQ already exists, kept as it is');
  end if;
end;
/
-- Created the table from a select on enrollments with where 1 = 0 so the old and new columns copy the real data types, then added the audit columns, the primary key and a check constraint that only allows I, U or D. The block checks user_tables first so it can be rerun.

-- ===========================================
-- TASK 0.2(a): Grade mismatches (baseline)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select e.enrollment_id,
s.first_name || ' ' || s.last_name as student_name,
c.course_code, e.score, e.grade as stored_grade,
case
  when e.score >= 90 then 'A'
  when e.score >= 80 then 'B'
  when e.score >= 70 then 'C'
  when e.score >= 60 then 'D'
  else 'F'
end as correct_grade
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where e.score is not null
and nvl(e.grade, 'none') <> case
  when e.score >= 90 then 'A'
  when e.score >= 80 then 'B'
  when e.score >= 70 then 'C'
  when e.score >= 60 then 'D'
  else 'F'
end
order by e.enrollment_id;
-- The correct grade is worked out from the score with a case (rule R5) and compared with the stored grade; nvl makes a missing stored grade count as a mismatch.

-- ===========================================
-- TASK 0.2(b): Capacity check (baseline)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select c.course_code, c.max_students, count(e.enrollment_id) as active_enrollments
from courses c
join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.max_students
having count(e.enrollment_id) > c.max_students
order by c.course_code;
-- Group by course and having keeps only courses with more Active enrollments than seats. An empty result is a valid answer: it means no course is over capacity.

-- ===========================================
-- TASK 0.2(c): Formatting check (baseline)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select student_id, first_name, last_name, email
from students
where email <> lower(email)
or first_name <> initcap(first_name)
or last_name <> initcap(last_name)
order by student_id;
-- Compared each value with lower() or initcap() of itself; any row where they differ is not in the required format.
