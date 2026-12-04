-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 5.1: integration test (P1-P15)
-- Student: Nyange Arnold | ID: 23094
-- File   : 06_integration_test.sql
-- NOTE   : every test is rolled back at the end, so the lab DB returns
--          to its pre-test state.
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 100

column action format a16
column details format a32

-- Reset the package counters before the scenario starts.
begin
   registrar_pkg.reset_session;
end;
/

-- ====================================================================
-- P1-P6: enrollment rules R1-R4 and the two overloads
-- ====================================================================
declare
   v_msg varchar2(200);
begin
   dbms_output.put_line('===== P1-P6: ENROLLMENT =====');

   -- P1: valid enrollment by course id, CS202 has free seats
   registrar_pkg.enroll_student(1010, 103, v_msg);
   dbms_output.put_line('P1: ' || v_msg);

   -- P2: duplicate, Alice is already in CS101
   registrar_pkg.enroll_student(1001, 101, v_msg);
   dbms_output.put_line('P2: ' || v_msg);

   -- P3: 500-level course, Jack has GPA 2.8
   registrar_pkg.enroll_student(1016, 110, v_msg);
   dbms_output.put_line('P3: ' || v_msg);

   -- Suspended student (set inside test, restored by final ROLLBACK)
   update students set status = 'Suspended' where student_id = 1049;
   registrar_pkg.enroll_student(1049, 104, v_msg);
   dbms_output.put_line('P4: ' || v_msg);

   -- Course with no free seats: temporarily set ENG101 max to its
   -- active count of 3 (the final ROLLBACK restores max_students = 35)
   update courses set max_students = 3 where course_id = 115;
   registrar_pkg.enroll_student(1020, 115, v_msg);
   dbms_output.put_line('P5: ' || v_msg);

   -- Valid enrollment by course code (overload), note the message
   registrar_pkg.enroll_student(1030, 'CS301', v_msg);
   dbms_output.put_line('P6: ' || v_msg);

   -- Unknown course by code
   registrar_pkg.enroll_student(1030, 'XX999', v_msg);
   dbms_output.put_line('P6b: ' || v_msg);
end;
/

-- ====================================================================
-- P7: free seats proof, CS202 now has 14 seats left
-- ====================================================================
select reg_util_pkg.seats_left(103) as seats_after_p1
from dual;

-- ====================================================================
-- P8-P9: score rounding, letter grade and invalid score
-- ====================================================================
declare
   v_enrollment_id enrollments.enrollment_id%type;
   v_msg           varchar2(200);
   v_score         enrollments.score%type;
   v_grade         enrollments.grade%type;
begin
   dbms_output.put_line('===== P8-P9: SCORES =====');

   select min(e.enrollment_id)
     into v_enrollment_id
     from enrollments e
    where e.student_id = 1001
      and e.score is null;

   -- P8: 87.3 rounds to 87.5 and gets B
   registrar_pkg.record_score(v_enrollment_id, 87.3, v_msg);
   dbms_output.put_line('P8: ' || v_msg);

   select score, grade
     into v_score, v_grade
     from enrollments
    where enrollment_id = v_enrollment_id;
   dbms_output.put_line('P8 stored: score=' || v_score || ' grade=' || v_grade);

   -- P9: outside 0-100, rejected and score unchanged
   registrar_pkg.record_score(v_enrollment_id, 105, v_msg);
   dbms_output.put_line('P9: ' || v_msg);

   select score into v_score from enrollments where enrollment_id = v_enrollment_id;
   dbms_output.put_line('P9 stored: score=' || v_score);
end;
/

-- ====================================================================
-- P10: GPA recalculation for Alice (old GPA 3.80, new GPA 3.53)
-- ====================================================================
declare
   v_old number;
   v_new number;
begin
   registrar_pkg.recalculate_gpa(1001, v_old, v_new);
   dbms_output.put_line('P10: old=' || v_old || ' new=' || v_new);
end;
/

-- ====================================================================
-- P11: audit log (every action and rejection logged)
-- ====================================================================
select action, count(*) as rows_logged
from registrar_log
group by action
order by action;

-- ====================================================================
-- P12: session counters (1 enrolled, 5 rejected, 1 score, 1 score
-- rejection, 1 GPA update)
-- ====================================================================
begin
   registrar_pkg.print_session_summary;
end;
/

-- ====================================================================
-- P13: report_pkg after the scenario (Jack now owes 1,500,000)
-- ====================================================================
select reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)) as jack_tuition
from dual;

begin
   report_pkg.course_report('Computer Science');
end;
/

begin
   report_pkg.student_transcript(1001);
end;
/

-- ====================================================================
-- P14: privacy proof - calling a private routine from outside fails
-- with PLS-00302. Uncomment the next line only to see the error.
-- begin
--    registrar_pkg.can_enroll(1010, 103);
-- end;
-- ====================================================================

-- ====================================================================
-- P15: caller controls the transaction, no COMMIT inside the packages
-- ====================================================================
rollback;

select count(*) as enrollments_1010
from enrollments
where student_id = 1010 and course_id = 103;

select status as student_1049_status
from students
where student_id = 1049;

select count(*) as log_rows_after_rollback
from registrar_log;
