-- ======================================================================
-- phase 0 : setup and sql baseline (10 points)
-- script  : 01_setup_and_baseline.sql
-- Name:Musabwa Kagisha Jemuel
-- Id:20251SEN172
-- ======================================================================

set serveroutput on size unlimited
set linesize 200
set pagesize 100
set feedback on

-- ----------------------------------------------------------------------
-- 0.1 the audit table and its sequence
-- ----------------------------------------------------------------------
declare
  v_count pls_integer;

  function coltype(p_column in varchar2) return varchar2 is
    v_type varchar2(100);
  begin
    select case
             when data_type = 'NUMBER' then
               'number'
               || case when data_precision is not null
                       then '(' || data_precision
                            || case when nvl(data_scale, 0) > 0
                                    then ',' || data_scale end
                            || ')'
                  end
             when data_type in ('VARCHAR2', 'CHAR', 'NVARCHAR2', 'NCHAR') then
               lower(data_type) || '(' || char_length || ')'
             else lower(data_type)
           end
    into   v_type
    from   user_tab_columns
    where  table_name  = 'ENROLLMENTS'
    and    column_name = upper(p_column);
    return v_type;
  end coltype;
begin
  select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';
  if v_count = 0 then
    execute immediate
      'create table enrollment_audit ('
      || 'audit_id number constraint pk_enrollment_audit primary key, '
      || 'enrollment_id ' || coltype('enrollment_id') || ', '
      || 'student_id '    || coltype('student_id')    || ', '
      || 'course_id '     || coltype('course_id')     || ', '
      || 'action char(1) not null constraint ck_enrollment_audit_action '
      ||   'check (action in (''I'', ''U'', ''D'')), '
      || 'old_status '    || coltype('status')        || ', '
      || 'new_status '    || coltype('status')        || ', '
      || 'old_score '     || coltype('score')         || ', '
      || 'new_score '     || coltype('score')         || ', '
      || 'old_grade '     || coltype('grade')         || ', '
      || 'new_grade '     || coltype('grade')         || ', '
      || 'changed_by varchar2(30) default user, '
      || 'changed_at timestamp default systimestamp)';
    dbms_output.put_line('enrollment_audit created');
  else
    dbms_output.put_line('enrollment_audit already exists - kept');
  end if;

  select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  if v_count = 0 then
    execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1 nocache';
    dbms_output.put_line('enrollment_audit_seq created');
  else
    dbms_output.put_line('enrollment_audit_seq already exists - kept');
  end if;
end;
/

-- ----------------------------------------------------------------------
-- 0.2 sql baseline: how clean is the data before any trigger exists?
-- ----------------------------------------------------------------------
column student_name format a25
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade                            as stored_grade,
       case when e.score >= 90 then 'A'
            when e.score >= 80 then 'B'
            when e.score >= 70 then 'C'
            when e.score >= 60 then 'D'
            else 'F' end                  as correct_grade
from   enrollments e
       join students s on s.student_id = e.student_id
       join courses c  on c.course_id  = e.course_id
where  e.score is not null
and    nvl(e.grade, '-') <> case when e.score >= 90 then 'A'
                                 when e.score >= 80 then 'B'
                                 when e.score >= 70 then 'C'
                                 when e.score >= 60 then 'D'
                                 else 'F' end
order  by e.enrollment_id;

-- query 2: capacity check
select c.course_code,
       c.max_students,
       count(*) as active_enrollments
from   courses c
       join enrollments e on e.course_id = c.course_id
where  e.status = 'Active'
group  by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order  by c.course_code;

-- query 3: formatting check
select student_id, first_name, last_name, email
from   students
where  email <> lower(email)
or     first_name <> initcap(first_name)
or     last_name  <> initcap(last_name)
order  by student_id;
