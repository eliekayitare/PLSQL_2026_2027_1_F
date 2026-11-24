-- Run as the lecturer user in XEPDB1
set serveroutput on size unlimited

-- ===========================================
-- TASK 0.1: REGISTRAR_LOG table and sequence (works with or without Assignment 4)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_count number;
begin
  -- create the table only when it is missing, so an existing Assignment 4 table is kept
  select count(*) into v_count from user_tables where table_name = 'REGISTRAR_LOG';
  if v_count = 0 then
    execute immediate q'[create table registrar_log (
      log_id     number primary key,
      action     varchar2(30) not null,
      student_id number,
      course_id  number,
      details    varchar2(400),
      logged_by  varchar2(30) default user,
      logged_at  date default sysdate,
      constraint ck_registrar_log_action check
        (action in ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
    )]';
    dbms_output.put_line('REGISTRAR_LOG created');
  else
    dbms_output.put_line('REGISTRAR_LOG already exists, kept as it is');
  end if;

  -- same idea for the sequence
  select count(*) into v_count from user_sequences where sequence_name = 'REGISTRAR_LOG_SEQ';
  if v_count = 0 then
    execute immediate 'create sequence registrar_log_seq start with 1 increment by 1';
    dbms_output.put_line('REGISTRAR_LOG_SEQ created');
  else
    dbms_output.put_line('REGISTRAR_LOG_SEQ already exists, kept as it is');
  end if;
end;
/
-- Checked user_tables and user_sequences first and used execute immediate for the create statements, because ddl cannot be written directly inside a plsql block. This way the script runs the same whether or not Assignment 4 was done.

-- ===========================================
-- TASK 0.2(a): Tuition baseline (students 1001 to 1010)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select s.student_id, s.first_name || ' ' || s.last_name as full_name,
count(e.enrollment_id) as active_enrollments,
nvl(sum(c.credits), 0) as total_credits,
nvl(sum(c.credits), 0) * 150000 as tuition_rwf
from students s
left join enrollments e on e.student_id = s.student_id and e.status = 'Active'
left join courses c on c.course_id = e.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;
-- Left joins keep the students with no enrollments (they show 0), and the Active filter sits in the join condition so it does not remove those students.

-- ===========================================
-- TASK 0.2(b): Grade distribution of Computer Science courses
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select c.course_code,
count(case when e.score >= 90 then 1 end) as a_count,
count(case when e.score >= 80 and e.score < 90 then 1 end) as b_count,
count(case when e.score >= 70 and e.score < 80 then 1 end) as c_count,
count(case when e.score >= 60 and e.score < 70 then 1 end) as d_count,
count(case when e.score < 60 then 1 end) as f_count,
count(case when e.enrollment_id is not null and e.score is null then 1 end) as ungraded
from courses c
left join enrollments e on e.course_id = c.course_id
where c.department = 'Computer Science'
group by c.course_code
order by c.course_code;
-- The grade is worked out from the score with case (rule R6), not taken from the stored grade column, and count(case ...) counts each band in one pass.

-- ===========================================
-- TASK 0.2(c): Current standalone objects
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
order by object_type, object_name;
-- These are the objects the packages will replace. Anything that is not from the Registrar Module (for example a function made in class) stays untouched.
