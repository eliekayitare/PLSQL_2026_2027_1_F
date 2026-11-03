-- ===========================================================
-- Assignment 4: AUCA Registrar Module
-- Phase 4: Registration Day test
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- One transaction: nothing is committed, the script ends with ROLLBACK
-- ===========================================================
set serveroutput on
set linesize 200
set pagesize 100
column object_name format a30
column object_type format a15
column status      format a10
column action      format a20

-- ===========================================================
-- STEP 1: Prepare the test data
-- ===========================================================
prompt
prompt ===== Step 1: student 1049 Suspended, course 115 limited to 3 seats =====

update students
set status = 'Suspended'
where student_id = 1049;

update courses
set max_students = 3
where course_id = 115;

-- ===========================================================
-- STEP 2: Seven enrollment requests
-- ===========================================================
prompt
prompt ===== Step 2: Enrollment requests =====

declare
  v_message varchar2(200);
begin
  for r in (select 1 as n, 1010 as student_id, 103 as course_id from dual
            union all select 2, 1001, 101 from dual
            union all select 3, 1016, 110 from dual
            union all select 4, 1049, 104 from dual
            union all select 5, 1020, 115 from dual
            union all select 6, 9999, 101 from dual
            union all select 7, 1030, 999 from dual
            order by 1)
  loop
    pr_enroll_student(r.student_id, r.course_id, v_message);
    dbms_output.put_line('T' || r.n || ' (student ' || r.student_id || ', course ' || r.course_id || '): ' || v_message);
  end loop;
end;
/

-- ===========================================================
-- STEP 3: Four score entries
-- ===========================================================
prompt
prompt ===== Step 3: Score entries =====

-- the enrollment id of student 1010 in course 103 is found with a select, not typed
declare
  v_id      number;
  v_message varchar2(200);
begin
  select enrollment_id
  into v_id
  from enrollments
  where student_id = 1010
  and course_id = 103;

  pr_record_score(v_id, 87.3, v_message);
  dbms_output.put_line('T8  (enrollment ' || v_id || ', score 87.3): ' || v_message);

  pr_record_score(3, 91.2, v_message);
  dbms_output.put_line('T9  (enrollment 3, score 91.2): ' || v_message);

  pr_record_score(5, 105, v_message);
  dbms_output.put_line('T10 (enrollment 5, score 105): ' || v_message);

  pr_record_score(9999, 80, v_message);
  dbms_output.put_line('T11 (enrollment 9999, score 80): ' || v_message);
end;
/

-- ===========================================================
-- STEP 4: Recalculate the GPA of students 1001 and 1010
-- ===========================================================
prompt
prompt ===== Step 4: GPA recalculation =====

declare
  v_old number;
  v_new number;
begin
  pr_recalculate_gpa(1001, v_old, v_new);
  dbms_output.put_line('T12 (student 1001): ' || to_char(v_old, 'fm0.00') || ' -> ' || to_char(v_new, 'fm0.00'));

  pr_recalculate_gpa(1010, v_old, v_new);
  dbms_output.put_line('T13 (student 1010): ' || to_char(v_old, 'fm0.00') || ' -> ' || to_char(v_new, 'fm0.00'));
end;
/

-- ===========================================================
-- STEP 5: Course report for Computer Science
-- ===========================================================
prompt
prompt ===== Step 5: Course report =====

begin
  pr_course_report('Computer Science');
end;
/

-- ===========================================================
-- STEP 6: Checks before the rollback
-- ===========================================================
prompt
prompt ===== Step 6a: Log rows of this run per action =====

select action, count(*) as log_rows
from registrar_log
group by action
order by action;

prompt
prompt ===== Step 6b: Status of all functions and procedures =====

select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
and (object_name like 'FN\_%' escape '\' or object_name like 'PR\_%' escape '\')
order by object_type, object_name;

-- ===========================================================
-- STEP 7: Rollback and proof that nothing was kept
-- ===========================================================
rollback;

prompt
prompt ===== Step 7: After the rollback =====

select count(*) as enrollments_after_rollback
from enrollments;

select count(*) as log_rows_after_rollback
from registrar_log;
