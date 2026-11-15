-- =====================================================================
-- ASSIGNMENT 4 - REGISTRAR MODULE
-- Phase 4: Registration Day Integration Test
-- Student: Nyange Arnold | ID: 23094
-- File   : 05_registration_day_test.sql
-- Runs every step in one transaction and ends with ROLLBACK, so the
-- script can be re-run with the same results.
-- =====================================================================

set serveroutput on
set define off

prompt ================= REGISTRATION DAY TEST =================

declare
   v_message varchar2(200);
   v_old     number;
   v_new     number;
   v_eid     enrollments.enrollment_id%type;
begin
   -- ----------------------------------------------------------------
   -- STEP 1: test conditions
   -- ----------------------------------------------------------------
   update students set status = 'Suspended' where student_id = 1049;
   update courses  set max_students = 3      where course_id  = 115;

   dbms_output.put_line('Step 1: student 1049 suspended, course 115 max = 3');
   dbms_output.put_line('');

   -- ----------------------------------------------------------------
   -- STEP 2: seven enrollment requests
   -- ----------------------------------------------------------------
   dbms_output.put_line('Step 2: enrollment requests');
   for req in (
      select seq, student_id, course_id
        from (
           select 1 seq, 1010 student_id, 103 course_id from dual
           union all select 2, 1001, 101 from dual
           union all select 3, 1016, 110 from dual
           union all select 4, 1049, 104 from dual
           union all select 5, 1020, 115 from dual
           union all select 6, 9999, 101 from dual
           union all select 7, 1030, 999 from dual
        )
       order by seq
   ) loop
      pr_enroll_student(req.student_id, req.course_id, v_message);
      dbms_output.put_line('T' || req.seq || ': ' || v_message);
   end loop;
   dbms_output.put_line('');

   -- ----------------------------------------------------------------
   -- STEP 3: record scores
   -- ----------------------------------------------------------------
   dbms_output.put_line('Step 3: record scores');

   select enrollment_id
     into v_eid
     from enrollments
    where student_id = 1010
      and course_id  = 103;

   pr_record_score(v_eid, 87.3, v_message);
   dbms_output.put_line('T8: ' || v_message);

   pr_record_score(3, 91.2, v_message);
   dbms_output.put_line('T9: ' || v_message);

   pr_record_score(5, 105, v_message);
   dbms_output.put_line('T10: ' || v_message);

   pr_record_score(9999, 80, v_message);
   dbms_output.put_line('T11: ' || v_message);
   dbms_output.put_line('');

   -- ----------------------------------------------------------------
   -- STEP 4: recalculate GPAs
   -- ----------------------------------------------------------------
   dbms_output.put_line('Step 4: recalculate GPAs');

   pr_recalculate_gpa(1001, v_old, v_new);
   dbms_output.put_line('T12: GPA 1001 ' || to_char(v_old, '0.00') ||
                        ' -> ' || to_char(v_new, '0.00'));

   pr_recalculate_gpa(1010, v_old, v_new);
   dbms_output.put_line('T13: GPA 1010 ' || to_char(v_old, '0.00') ||
                        ' -> ' || to_char(v_new, '0.00'));
   dbms_output.put_line('');

   -- ----------------------------------------------------------------
   -- STEP 5: course report
   -- ----------------------------------------------------------------
   dbms_output.put_line('Step 5: course report');
   pr_course_report('Computer Science');
end;
/

-- ----------------------------------------------------------------
-- STEP 6: verification queries
-- ----------------------------------------------------------------
prompt ===== STEP 6: LOG ROWS PER ACTION FOR THIS RUN =====
select action, count(*) as rows_logged
from registrar_log
group by action
order by action;

prompt ===== STEP 6: OBJECT STATUS OF THIS MODULE (ALL MUST BE VALID) =====
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
  and (object_name like 'FN\_%' escape '\'
       or object_name like 'PR\_%' escape '\')
order by object_type, object_name;

prompt ===== STEP 6: INVALID MODULE OBJECT COUNT (MUST BE 0) =====
select count(*) as invalid_objects
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
  and (object_name like 'FN\_%' escape '\'
       or object_name like 'PR\_%' escape '\')
  and status <> 'VALID';

-- ----------------------------------------------------------------
-- STEP 7: cleanup and proof the baseline is unchanged
-- ----------------------------------------------------------------
rollback;

prompt ===== STEP 7: AFTER ROLLBACK (75 ENROLLMENTS, 0 LOG ROWS) =====
select count(*) as enrollments_after_rollback from enrollments;

select count(*) as log_rows_after_rollback from registrar_log;
