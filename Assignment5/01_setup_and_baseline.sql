-- ======================================================================
-- phase 0:setup and sql baseline (10 points)
-- script:01_setup_and_baseline.sql
-- Name:Musabwa Kagisha Jemuel
-- Id:20251SEN172
-- ======================================================================

set serveroutput on size unlimited
set linesize 200
set pagesize 100
set feedback on

declare
  v_count pls_integer;
begin
  select count(*) into v_count from user_tables where table_name = 'REGISTRAR_LOG';
  if v_count = 0 then
    execute immediate
      'create table registrar_log ('
      || 'log_id number constraint pk_registrar_log primary key, '
      || 'action varchar2(30) not null '
      || 'constraint ck_registrar_log_action check (action in ('
      || '''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'', ''SCORE_REJECTED'', ''GPA_UPDATE'')), '
      || 'student_id number, '
      || 'course_id number, '
      || 'details varchar2(400), '
      || 'logged_by varchar2(128) default user, '
      || 'logged_at date default sysdate)';
    dbms_output.put_line('registrar_log created');
  else
    dbms_output.put_line('registrar_log already exists - kept');
  end if;

  select count(*) into v_count from user_sequences where sequence_name = 'REGISTRAR_LOG_SEQ';
  if v_count = 0 then
    execute immediate 'create sequence registrar_log_seq start with 1 increment by 1 nocache';
    dbms_output.put_line('registrar_log_seq created');
  else
    dbms_output.put_line('registrar_log_seq already exists - kept');
  end if;
end;
/

-- ----------------------------------------------------------------------
-- 0.2 sql baseline 
-- ----------------------------------------------------------------------
column full_name format a30
select s.student_id,
       s.first_name || ' ' || s.last_name        as full_name,
       count(e.enrollment_id)                    as active_enrollments,
       nvl(sum(c.credits), 0)                    as total_credits,
       nvl(sum(c.credits), 0) * 150000           as tuition
from   students s
       left join enrollments e on e.student_id = s.student_id and e.status = 'Active'
       left join courses c     on c.course_id  = e.course_id
where  s.student_id between 1001 and 1010
group  by s.student_id, s.first_name, s.last_name
order  by s.student_id;

select c.course_code,
       sum(case when e.score >= 90 then 1 else 0 end)                        as a_count,
       sum(case when e.score >= 80 and e.score < 90 then 1 else 0 end)       as b_count,
       sum(case when e.score >= 70 and e.score < 80 then 1 else 0 end)       as c_count,
       sum(case when e.score >= 60 and e.score < 70 then 1 else 0 end)       as d_count,
       sum(case when e.score < 60 then 1 else 0 end)                         as f_count,
       sum(case when e.enrollment_id is not null and e.score is null
                then 1 else 0 end)                                           as ungraded
from   courses c
       left join enrollments e on e.course_id = c.course_id
where  c.course_code like 'CS%'
group  by c.course_code
order  by c.course_code;

column object_name format a35
select object_name, object_type, status
from   user_objects
where  object_type in ('FUNCTION', 'PROCEDURE')
order  by object_type, object_name;
