-- Run after 05_report_pkg_audit.sql. One transaction, ends with ROLLBACK, so it can be run again and again.
-- The tests use plain INSERT, UPDATE and DELETE statements, not the registrar_pkg procedures,
-- to prove that the rules hold even when someone bypasses the module.
set serveroutput on size unlimited

-- ===========================================
-- TASK 5.1: Go-Live test G1 to G18
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_start           timestamp := systimestamp;   -- picks out the audit rows of this run
  v_enr_before      number;
  v_stu_before      number;
  v_max115_before   courses.max_students%type;
  v_new_student     students.student_id%type;
  v_g5              enrollments.enrollment_id%type;
  v_count           number;
  v_mismatch        number;
  v_updated         number;
  v_first           students.first_name%type;
  v_last            students.last_name%type;
  v_email           students.email%type;
  v_status          varchar2(30);
  v_date            date;
  v_score           enrollments.score%type;
  v_grade           enrollments.grade%type;
  v_i               number;
  v_u               number;
  v_d               number;
  v_code            number;
  v_msg             varchar2(4000);

  -- prints PASS or FAIL for one test
  procedure show_result (p_test in varchar2, p_ok in boolean, p_note in varchar2 default null) is
  begin
    dbms_output.put_line(p_test || ': ' || case when p_ok then 'PASS' else 'FAIL' end ||
                         case when p_note is not null then ' - ' || p_note end);
  end show_result;
begin
  -- the state before the tests, to compare with after the ROLLBACK
  select count(*) into v_enr_before from enrollments;
  select count(*) into v_stu_before from students;
  select max_students into v_max115_before from courses where course_id = 115;
  select max(student_id) + 1 into v_new_student from students;
  dbms_output.put_line('Before: ' || v_enr_before || ' enrollments, ' || v_stu_before ||
                       ' students, course 115 has ' || v_max115_before || ' seats');

  -- G1: touching every graded score makes the trigger recalculate the grades
  begin
    update enrollments set score = score where score is not null;
    v_updated := sql%rowcount;
    select count(*) into v_mismatch
    from enrollments e
    where e.score is not null
    and nvl(e.grade, 'none') <> case
      when e.score >= 90 then 'A' when e.score >= 80 then 'B'
      when e.score >= 70 then 'C' when e.score >= 60 then 'D' else 'F' end;
    show_result('G1', v_mismatch = 0, v_updated || ' rows updated; grade mismatches now: ' || v_mismatch);
  exception
    when others then show_result('G1', false, sqlerrm);
  end;

  -- G2: a messy student is stored clean
  begin
    insert into students (student_id, first_name, last_name, email, date_of_birth, enrollment_date, gpa)
    values (v_new_student, '  jane ', ' DOE', 'Jane.Doe@Email.com', date '2000-01-01', trunc(sysdate), 0);
    select first_name, last_name, email, status into v_first, v_last, v_email, v_status
    from students where student_id = v_new_student;
    show_result('G2', v_first = 'Jane' and v_last = 'Doe' and v_email = 'jane.doe@email.com' and v_status = 'Active',
                v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
  exception
    when others then show_result('G2', false, sqlerrm);
  end;

  -- G3: invalid e-mail
  begin
    insert into students (student_id, first_name, last_name, email, date_of_birth, enrollment_date, gpa)
    values (v_new_student + 1, 'Jane', 'Doe', 'jane.doe-at-email', date '2000-01-01', trunc(sysdate), 0);
    show_result('G3', false, 'no error was raised');
  exception
    when others then show_result('G3', sqlcode = trg_support_pkg.c_err_invalid_student, sqlerrm);
  end;

  -- G4: invalid status
  begin
    update students set status = 'Expelled' where student_id = 1001;
    show_result('G4', false, 'no error was raised');
  exception
    when others then show_result('G4', sqlcode = trg_support_pkg.c_err_invalid_student, sqlerrm);
  end;

  -- G5: enrollment without date or status (the id is kept for G12)
  begin
    insert into enrollments (enrollment_id, student_id, course_id)
    values (enrollment_seq.nextval, 1010, 103)
    returning enrollment_id into v_g5;
    select enrollment_date, status into v_date, v_status from enrollments where enrollment_id = v_g5;
    show_result('G5', trunc(v_date) = trunc(sysdate) and v_status = 'Active',
                'enrollment ' || v_g5 || ' with date ' || to_char(v_date, 'YYYY-MM-DD') || ' and status ' || v_status);
  exception
    when others then show_result('G5', false, sqlerrm);
  end;

  -- G6: 500-level course with a low GPA
  begin
    insert into enrollments (enrollment_id, student_id, course_id)
    values (enrollment_seq.nextval, 1016, 110);
    show_result('G6', false, 'no error was raised');
  exception
    when others then show_result('G6', sqlcode = trg_support_pkg.c_err_gpa_too_low, sqlerrm);
  end;

  -- G7: suspending a student drops his or her Active enrollments (cascade)
  begin
    update students set status = 'Suspended' where student_id = 1049;
    select count(*) into v_count from enrollments where student_id = 1049 and status = 'Dropped';
    show_result('G7', v_count > 0, v_count || ' enrollment(s) of student 1049 are now Dropped');
  exception
    when others then show_result('G7', false, sqlerrm);
  end;

  -- G8: the suspended student cannot enroll
  begin
    insert into enrollments (enrollment_id, student_id, course_id)
    values (enrollment_seq.nextval, 1049, 105);
    show_result('G8', false, 'no error was raised');
  exception
    when others then show_result('G8', sqlcode = trg_support_pkg.c_err_student_not_active, sqlerrm);
  end;

  -- G9: lowering the capacity of course 115 to 3 is allowed
  begin
    update courses set max_students = 3 where course_id = 115;
    show_result('G9', true, 'allowed');
  exception
    when others then show_result('G9', false, sqlerrm);
  end;

  -- G10: the course is full, the insert is undone
  begin
    insert into enrollments (enrollment_id, student_id, course_id)
    values (enrollment_seq.nextval, 1020, 115);
    show_result('G10', false, 'no error was raised');
  exception
    when others then
      -- keep the error code and text first, because the select below is another statement
      v_code := sqlcode;
      v_msg  := sqlerrm;
      select count(*) into v_count from enrollments where student_id = 1020 and course_id = 115;
      show_result('G10', v_code = trg_support_pkg.c_err_course_full and v_count = 0,
                  v_msg || ' | rows left by the failed insert: ' || v_count);
  end;

  -- G11: capacity lower than the Active enrollments
  begin
    update courses set max_students = 2 where course_id = 115;
    show_result('G11', false, 'no error was raised');
  exception
    when others then show_result('G11', sqlcode = trg_support_pkg.c_err_capacity_too_low, sqlerrm);
  end;

  -- G12: the score is rounded and the grade derived
  begin
    update enrollments set score = 87.3 where enrollment_id = v_g5;
    select score, grade into v_score, v_grade from enrollments where enrollment_id = v_g5;
    show_result('G12', v_score = 87.5 and v_grade = 'B', 'stored ' || v_score || ' and grade ' || v_grade);
  exception
    when others then show_result('G12', false, sqlerrm);
  end;

  -- G13: invalid score
  begin
    update enrollments set score = 105 where enrollment_id = 5;
    show_result('G13', false, 'no error was raised');
  exception
    when others then show_result('G13', sqlcode = trg_support_pkg.c_err_invalid_score, sqlerrm);
  end;

  -- G14: the grade cannot be changed on its own
  begin
    update enrollments set grade = 'A' where enrollment_id = 5;
    show_result('G14', false, 'no error was raised');
  exception
    when others then show_result('G14', sqlcode = trg_support_pkg.c_err_grade_change, sqlerrm);
  end;

  -- G15: a course with enrollments cannot be deleted
  begin
    delete from courses where course_id = 101;
    show_result('G15', false, 'no error was raised');
  exception
    when others then show_result('G15', sqlcode = trg_support_pkg.c_err_course_in_use, sqlerrm);
  end;

  -- G16: maintenance mode on, delete, maintenance mode off
  begin
    trg_support_pkg.set_maintenance_mode(true);
    begin
      delete from enrollments where enrollment_id = 75;
      show_result('G16', false, 'no error was raised');
    exception
      when others then show_result('G16', sqlcode = trg_support_pkg.c_err_maintenance_mode, sqlerrm);
    end;
    trg_support_pkg.set_maintenance_mode(false);
  end;

  -- G17: audit rows by action for this run, then the audit report
  select count(case when action = 'I' then 1 end),
         count(case when action = 'U' then 1 end),
         count(case when action = 'D' then 1 end)
  into v_i, v_u, v_d
  from enrollment_audit
  where changed_at >= v_start;
  dbms_output.put_line('G17: audit rows for this run: I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
  report_pkg.audit_report(v_start);

  -- G18: ROLLBACK, then check that everything is back
  rollback;
  select count(*) into v_count from enrollments;
  select count(*) into v_mismatch from students;
  select max_students into v_updated from courses where course_id = 115;
  select count(*) into v_i from enrollment_audit where changed_at >= v_start;
  dbms_output.put_line('After ROLLBACK: ' || v_count || ' enrollments, ' || v_mismatch || ' students, course 115 has ' ||
                       v_updated || ' seats, ' || v_i || ' audit rows from this run');
  show_result('G18', v_count = v_enr_before and v_mismatch = v_stu_before
                     and v_updated = v_max115_before and v_i = 0,
              'same counts as before the test');
end;
/
-- Every test sits in its own inner block. A test that expects an error compares sqlcode with the matching constant from trg_support_pkg and prints PASS, anything else prints FAIL with sqlerrm. The ids that change (the new student, the enrollment from G5) are found with SQL and kept in variables. Maintenance mode is switched off right after G16 so it can never stay on.
