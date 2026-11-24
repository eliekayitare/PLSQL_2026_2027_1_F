
set serveroutput on size unlimited
set linesize 200
set pagesize 100

variable b_enr number
variable b_log number
begin
  select count(*) into :b_enr from enrollments;
  select count(*) into :b_log from registrar_log;
  dbms_output.put_line('before: enrollments = ' || :b_enr || ', registrar_log = ' || :b_log);
end;
/

update students set status = 'Suspended' where student_id = 1049;
update courses  set max_students = 3    where course_id  = 115;

declare
  v_msg        varchar2(400);
  v_enr        number;
  v_old_gpa    number;
  v_new_gpa    number;
  v_before     number;
  v_after      number;

  procedure show(p_id in varchar2, p_expected in varchar2, p_actual in varchar2) is
  begin
    dbms_output.put_line(rpad(p_id, 5) || rpad('expected: ' || p_expected, 48)
                         || rpad('actual: ' || p_actual, 60)
                         || case when instr(lower(p_actual), lower(p_expected)) > 0
                                 then 'pass' else 'fail' end);
  end show;
begin
  registrar_pkg.enroll_student(1010, 103, v_msg);
  show('p1', 'Enrolled', v_msg);

  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  show('p2', 'Rejected: ALREADY ENROLLED', v_msg);

  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  show('p3', 'Rejected: GPA TOO LOW', v_msg);

  registrar_pkg.enroll_student(1049, 104, v_msg);
  show('p4', 'Rejected: STUDENT NOT ACTIVE', v_msg);

  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  show('p5', 'Rejected: COURSE FULL', v_msg);

  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  show('p6', 'Rejected: COURSE NOT FOUND', v_msg);

  show('p7', '14 and 14',
       reg_util_pkg.seats_left(103) || ' and ' || reg_util_pkg.seats_left('CS202'));

  select enrollment_id into v_enr
  from   enrollments
  where  student_id = 1010 and course_id = 103;

  registrar_pkg.record_score(v_enr, 87.3, v_msg);
  show('p8', 'Score saved: 87.5 (B)', v_msg);

  select score into v_before from enrollments where enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  select score into v_after from enrollments where enrollment_id = 5;
  show('p9', 'Rejected', v_msg);
  show('p9', 'unchanged: yes',
       'unchanged: ' || case when nvl(v_before, -1) = nvl(v_after, -1) then 'yes' else 'no' end);

  registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  show('p10', '2.80 -> 3.05',
       to_char(v_old_gpa, 'fm0.00') || ' -> ' || to_char(v_new_gpa, 'fm0.00'));

  show('p11', 'RWF 2,100,000 and RWF 1,500,000',
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) || ' and '
       || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  dbms_output.put_line('p12  expected: enrolled 1, rejected 5, scores saved 1, '
                       || 'scores rejected 1, gpa updates 1');
  registrar_pkg.print_session_summary;
end;
/

prompt ===== p14: call registrar_pkg.can_enroll(1010, 103) from outside the package =====
begin
  execute immediate
    'begin dbms_output.put_line(registrar_pkg.can_enroll(1010, 103)); end;';
  dbms_output.put_line('p14  fail | the call worked, can_enroll is public');
exception
  when others then
    dbms_output.put_line('p14  pass | the call was refused:');
    dbms_output.put_line(sqlerrm);
end;
/


rollback;

select 'enrollments' as item, :b_enr as rows_before, count(*) as rows_after,
       case when count(*) = :b_enr then 'pass' else 'fail' end as result
from   enrollments
union all
select 'registrar_log', :b_log, count(*),
       case when count(*) = :b_log then 'pass' else 'fail' end
from   registrar_log;

select student_id, status from students where student_id = 1049;
select course_id, max_students from courses where course_id = 115;

exec registrar_pkg.print_session_summary

exec registrar_pkg.reset_session
exec registrar_pkg.print_session_summary