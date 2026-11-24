-- Run after 05_report_pkg.sql. One transaction, ends with ROLLBACK, so it can be run again and again.
set serveroutput on size unlimited

-- ===========================================
-- TASK 5.1: Integration test P1 to P15
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
-- The order of the steps: test conditions, P1-P12, ROLLBACK, session summary again (README question 3),
-- reset_session (P13), then the checks after the rollback (P15).
declare
  v_start     date := sysdate;          -- picks out the log rows written by this run
  v_msg       varchar2(200);
  v_enr_id    enrollments.enrollment_id%type;
  v_old       number;
  v_new       number;
  v_count     number;
begin
  -- test conditions
  update students set status = 'Suspended' where student_id = 1049;
  update courses set max_students = 3 where course_id = 115;
  dbms_output.put_line('--- Test conditions: student 1049 suspended, course 115 limited to 3 seats');

  -- P1 to P6: enrollment requests
  dbms_output.put_line('--- Enrollment requests');
  registrar_pkg.enroll_student(1010, 103, v_msg);
  dbms_output.put_line('P1: ' || v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  dbms_output.put_line('P2: ' || v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  dbms_output.put_line('P3: ' || v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);
  dbms_output.put_line('P4: ' || v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  dbms_output.put_line('P5: ' || v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  dbms_output.put_line('P6: ' || v_msg);

  -- P7: both versions of seats_left
  dbms_output.put_line('--- Seats left');
  dbms_output.put_line('P7: seats_left(103) = ' || reg_util_pkg.seats_left(103) ||
                       ' | seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

  -- P8 to P9: scores (the enrollment created in P1 is found with SQL)
  dbms_output.put_line('--- Scores');
  select enrollment_id into v_enr_id
  from enrollments
  where student_id = 1010 and course_id = 103;
  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
  dbms_output.put_line('P8: ' || v_msg);
  registrar_pkg.record_score(5, 105, v_msg);
  dbms_output.put_line('P9: ' || v_msg);

  -- P10: GPA
  dbms_output.put_line('--- GPA');
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  dbms_output.put_line('P10 (student 1010): ' || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));

  -- P11: tuition
  dbms_output.put_line('--- Tuition');
  dbms_output.put_line('P11: 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
                       ' | 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  -- P12: session summary
  dbms_output.put_line('--- P12: session summary');
  registrar_pkg.print_session_summary;

  -- log rows per action for this run (before the rollback)
  dbms_output.put_line('--- Log rows per action for this run');
  for r in (select action, count(*) as total
            from registrar_log
            where logged_at >= v_start
            group by action
            order by action) loop
    dbms_output.put_line(rpad(r.action, 18) || r.total);
  end loop;

  -- P14 is a compile-time error, so it cannot sit inside this block. See the separate commented block below.

  -- ROLLBACK, then README question 3: the summary is printed again before reset_session
  rollback;
  dbms_output.put_line('--- ROLLBACK done. Summary again, before reset_session (README question 3)');
  registrar_pkg.print_session_summary;

  -- P13: reset_session, then the summary again
  registrar_pkg.reset_session;
  dbms_output.put_line('--- P13: after reset_session');
  registrar_pkg.print_session_summary;

  -- P15: the state of the data after the rollback
  dbms_output.put_line('--- P15: after ROLLBACK');
  select count(*) into v_count from enrollments;
  dbms_output.put_line('Enrollments: ' || v_count);
  select count(*) into v_count from registrar_log where logged_at >= v_start;
  dbms_output.put_line('Log rows from this test: ' || v_count);
end;
/

-- ===========================================
-- TASK P14: private routine called from outside the package
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
-- Uncomment the block below, run only this block, take the screenshot of the compilation error
-- (it should be PLS-00302: component 'CAN_ENROLL' must be declared), then comment the block out again.
-- declare
--   v_result varchar2(50);
-- begin
--   v_result := registrar_pkg.can_enroll(1010, 103);
-- end;
-- /
