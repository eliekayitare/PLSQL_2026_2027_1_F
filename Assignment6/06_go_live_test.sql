-- go-live test of the triggers (phase 5.1).
-- every test uses plain sql (insert, update, delete), not the registrar_pkg
-- procedures, to prove that the rules hold even when someone bypasses the
-- module. all tests run in one transaction, report_pkg.audit_report is called
-- before the end, then a rollback undoes everything and sql proves that the
-- data is back to its original state (g18).

set serveroutput on size unlimited
set linesize 200
set pagesize 100

-- before the transaction: remember the state that g18 must find again
variable b_enr number
variable b_stu number
variable b_max115 number
variable b_aud number
variable b_audmax number
begin
  select count(*)                      into :b_enr    from enrollments;
  select count(*)                      into :b_stu    from students;
  select max_students                  into :b_max115 from courses where course_id = 115;
  select count(*)                      into :b_aud    from enrollment_audit;
  select nvl(max(audit_id), 0)         into :b_audmax from enrollment_audit;
  dbms_output.put_line('before: enrollments = ' || :b_enr || ', students = ' || :b_stu
                       || ', course 115 max_students = ' || :b_max115
                       || ', audit rows = ' || :b_aud);
end;
/

declare
  v_start      timestamp := systimestamp;
  v_rows       pls_integer;
  v_expected   pls_integer;
  v_count      pls_integer;
  v_new_stu    number;
  v_new_enr    number;
  v_g5_enr     number;
  v_scored     number;
  v_last_enr   number;
  v_before     pls_integer;
  v_after      pls_integer;
  v_first      students.first_name%type;
  v_last       students.last_name%type;
  v_email      students.email%type;
  v_status     students.status%type;
  v_date       enrollments.enrollment_date%type;
  v_score      enrollments.score%type;
  v_grade      enrollments.grade%type;
  v_ins        pls_integer;
  v_upd        pls_integer;
  v_del        pls_integer;

  -- result: prints one result line for a test
  procedure result(p_id in varchar2, p_ok in boolean, p_text in varchar2) is
  begin
    dbms_output.put_line(rpad(p_id, 5) || case when p_ok then 'PASS' else 'FAIL' end
                         || ' | ' || p_text);
  end result;

  -- expect_error: used in the when others handler of a test that must fail
  -- with a given error code; prints pass or fail with sqlerrm
  procedure expect_error(p_id in varchar2, p_code in pls_integer,
                         p_sqlcode in number, p_sqlerrm in varchar2) is
  begin
    if p_sqlcode = p_code then
      result(p_id, true, 'sqlcode ' || p_sqlcode || ' | ' || p_sqlerrm);
    else
      result(p_id, false, p_sqlerrm);
    end if;
  end expect_error;
begin
  -- ids found with sql, not typed
  select max(enrollment_id) into v_last_enr from enrollments;

  -- g1: update enrollments set score = score. the score trigger regrades
  -- every graded enrollment, so no grade mismatch can remain.
  begin
    select count(*) into v_expected from enrollments where score is not null;
    update enrollments set score = score where score is not null;
    v_rows := sql%rowcount;

    select count(*)
    into   v_count
    from   enrollments e
    where  e.score is not null
    and    nvl(e.grade, '-') <> case when e.score >= reg_constants_pkg.c_grade_a_min then 'A'
                                     when e.score >= reg_constants_pkg.c_grade_b_min then 'B'
                                     when e.score >= reg_constants_pkg.c_grade_c_min then 'C'
                                     when e.score >= reg_constants_pkg.c_grade_d_min then 'D'
                                     else 'F' end;
    result('g1', v_rows = v_expected and v_count = 0,
           v_rows || ' rows updated, grade mismatches left: ' || v_count);
  exception
    when others then
      result('g1', false, sqlerrm);
  end;

  -- g2: insert a student with untidy values and no status
  begin
    select nvl(max(student_id), 0) + 1 into v_new_stu from students;
    insert into students (student_id, first_name, last_name, email)
    values (v_new_stu, ' jane ', ' DOE', 'Jane.Doe@Email.com');

    select first_name, last_name, email, status
    into   v_first, v_last, v_email, v_status
    from   students
    where  student_id = v_new_stu;
    result('g2', v_first = 'Jane' and v_last = 'Doe'
                 and v_email = 'jane.doe@email.com'
                 and v_status = reg_constants_pkg.c_student_active,
           'stored as ' || v_first || ' / ' || v_last || ' / ' || v_email
           || ' / ' || v_status);
  exception
    when others then
      result('g2', false, sqlerrm);
  end;

  -- g3: an e-mail without '@' is rejected
  begin
    select nvl(max(student_id), 0) + 1 into v_new_stu from students;
    insert into students (student_id, first_name, last_name, email)
    values (v_new_stu, 'John', 'Doe', 'jane.doe-at-email');
    result('g3', false, 'no error was raised');
  exception
    when others then
      expect_error('g3', trg_support_pkg.c_err_invalid_student, sqlcode, sqlerrm);
  end;

  -- g4: an invalid status is rejected
  begin
    update students set status = 'Expelled' where student_id = 1001;
    result('g4', false, 'no error was raised');
  exception
    when others then
      expect_error('g4', trg_support_pkg.c_err_invalid_student, sqlcode, sqlerrm);
  end;

  -- g5: an enrollment without date and status gets today's date and active
  begin
    select nvl(max(enrollment_id), 0) + 1 into v_new_enr from enrollments;
    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr, 1010, 103);
    v_g5_enr := v_new_enr;

    select enrollment_date, status
    into   v_date, v_status
    from   enrollments
    where  enrollment_id = v_g5_enr;
    result('g5', trunc(v_date) = trunc(sysdate)
                 and v_status = reg_constants_pkg.c_enroll_active,
           'inserted with date ' || to_char(v_date, 'yyyy-mm-dd')
           || ' and status ' || v_status);
  exception
    when others then
      result('g5', false, sqlerrm);
  end;

  -- g6: gpa too low for a 500-level course
  begin
    select nvl(max(enrollment_id), 0) + 1 into v_new_enr from enrollments;
    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr, 1016, 110);
    result('g6', false, 'no error was raised');
  exception
    when others then
      expect_error('g6', trg_support_pkg.c_err_gpa_too_low, sqlcode, sqlerrm);
  end;

  -- g7: a student who stops being active: the active enrollments are dropped
  begin
    select count(*) into v_before from enrollments
    where  student_id = 1049 and status = reg_constants_pkg.c_enroll_active;

    update students set status = 'Suspended' where student_id = 1049;

    select count(*) into v_after from enrollments
    where  student_id = 1049 and status = reg_constants_pkg.c_enroll_active;
    select count(*) into v_count from enrollments
    where  student_id = 1049 and status = 'Dropped';

    result('g7', v_before > 0 and v_after = 0 and v_count >= v_before,
           v_before || ' active enrollment(s) before, ' || v_after
           || ' active after, ' || v_count || ' dropped');
  exception
    when others then
      result('g7', false, sqlerrm);
  end;

  -- g8: a student who is not active cannot be enrolled
  begin
    select nvl(max(enrollment_id), 0) + 1 into v_new_enr from enrollments;
    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr, 1049, 105);
    result('g8', false, 'no error was raised');
  exception
    when others then
      expect_error('g8', trg_support_pkg.c_err_student_not_active, sqlcode, sqlerrm);
  end;

  -- g9: the capacity may be set to the number of active enrollments
  begin
    update courses set max_students = 3 where course_id = 115;
    result('g9', sql%rowcount = 1, 'allowed, max_students of course 115 is now 3');
  exception
    when others then
      result('g9', false, sqlerrm);
  end;

  -- g10: a full course: the statement trigger raises the error and the
  -- insert is undone
  begin
    select count(*) into v_before from enrollments
    where  student_id = 1020 and course_id = 115;
    select nvl(max(enrollment_id), 0) + 1 into v_new_enr from enrollments;
    insert into enrollments (enrollment_id, student_id, course_id)
    values (v_new_enr, 1020, 115);
    result('g10', false, 'no error was raised');
  exception
    when others then
      select count(*) into v_after from enrollments
      where  student_id = 1020 and course_id = 115;
      if sqlcode = trg_support_pkg.c_err_course_full and v_after = v_before then
        result('g10', true, 'sqlcode ' || sqlcode || ' | ' || sqlerrm
                            || ' | insert undone');
      else
        result('g10', false, sqlerrm);
      end if;
  end;

  -- g11: a capacity below the active enrollments is rejected
  begin
    update courses set max_students = 2 where course_id = 115;
    result('g11', false, 'no error was raised');
  exception
    when others then
      expect_error('g11', trg_support_pkg.c_err_capacity_too_low, sqlcode, sqlerrm);
  end;

  -- g12: a score is rounded to 0.5 and the grade is derived
  begin
    update enrollments set score = 87.3 where enrollment_id = v_g5_enr;
    select score, grade into v_score, v_grade
    from   enrollments where enrollment_id = v_g5_enr;
    result('g12', v_score = 87.5 and v_grade = 'B',
           'stored as ' || to_char(v_score, 'fm990.0') || ', grade ' || v_grade);
  exception
    when others then
      result('g12', false, sqlerrm);
  end;

  -- an enrollment with a score below the a boundary, found with sql
  select min(enrollment_id)
  into   v_scored
  from   enrollments
  where  score is not null
  and    score < reg_constants_pkg.c_grade_a_min
  and    enrollment_id <> v_g5_enr;

  -- g13: a score above 100 is rejected
  begin
    update enrollments set score = 105 where enrollment_id = v_scored;
    result('g13', false, 'no error was raised');
  exception
    when others then
      expect_error('g13', trg_support_pkg.c_err_invalid_score, sqlcode, sqlerrm);
  end;

  -- g14: a grade cannot be changed on its own
  begin
    update enrollments set grade = 'A' where enrollment_id = v_scored;
    result('g14', false, 'no error was raised');
  exception
    when others then
      expect_error('g14', trg_support_pkg.c_err_grade_change, sqlcode, sqlerrm);
  end;

  -- g15: a course with enrollments cannot be deleted
  begin
    delete from courses
    where  course_id = (select min(course_id) from enrollments);
    result('g15', false, 'no error was raised');
  exception
    when others then
      expect_error('g15', trg_support_pkg.c_err_course_in_use, sqlcode, sqlerrm);
  end;

  -- g16: maintenance mode on, delete an enrollment, maintenance mode off
  begin
    trg_support_pkg.set_maintenance_mode(true);
    begin
      delete from enrollments where enrollment_id = v_last_enr;
      result('g16', false, 'no error was raised');
    exception
      when others then
        expect_error('g16', trg_support_pkg.c_err_maintenance_mode, sqlcode, sqlerrm);
    end;
    trg_support_pkg.set_maintenance_mode(false);
  end;

  -- g17: audit rows of this run, by action. expected: one insert (g5), the
  -- rows of g1 plus the cascade of g7 and the score of g12 as updates, no delete
  begin
    select count(case when action = 'I' then 1 end),
           count(case when action = 'U' then 1 end),
           count(case when action = 'D' then 1 end)
    into   v_ins, v_upd, v_del
    from   enrollment_audit
    where  audit_id > :b_audmax;
    result('g17', v_ins = 1 and v_upd = v_expected + 2 and v_del = 0,
           'I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
  exception
    when others then
      result('g17', false, sqlerrm);
  end;

  -- the audit report of this run (before the rollback)
  report_pkg.audit_report(v_start);
end;
/

-- end of the transaction: undo every change of the test
rollback;

-- g18: proof by sql that the data is back to its original state
select 'enrollments' as item, :b_enr as before_test, count(*) as after_rollback,
       case when count(*) = :b_enr then 'PASS' else 'FAIL' end as result
from   enrollments
union all
select 'students', :b_stu, count(*),
       case when count(*) = :b_stu then 'PASS' else 'FAIL' end
from   students
union all
select 'course 115 max_students', :b_max115, max(max_students),
       case when max(max_students) = :b_max115 then 'PASS' else 'FAIL' end
from   courses
where  course_id = 115
union all
select 'audit rows', :b_aud, count(*),
       case when count(*) = :b_aud then 'PASS' else 'FAIL' end
from   enrollment_audit;

-- the maintenance mode is off again after the test
begin
  dbms_output.put_line('maintenance mode: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);
end;
/
