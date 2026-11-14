-- =========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : log table, sequence and SQL baseline snapshot
-- Rules   : R8
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

begin
  execute immediate 'drop table registrar_log cascade constraints';
exception when others then null;
end;
/

begin
  execute immediate 'drop sequence registrar_log_seq';
exception when others then null;
end;
/

create table registrar_log (
    log_id      number primary key,
    action      varchar2(30) not null,
    student_id  number,
    course_id   number,
    details     varchar2(400),
    logged_by   varchar2(30) default user,
    logged_at   date default sysdate,
    constraint chk_registrar_log_action check (action in ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
);

create sequence registrar_log_seq start with 1 increment by 1;

select c.course_code,
       c.course_name,
       c.max_students,
       count(e.enrollment_id) as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(count(e.enrollment_id) / c.max_students * 100, 1) as fill_rate_pct
from courses c
left join enrollments e on e.course_id = c.course_id and e.status = 'Active'
group by c.course_id, c.course_code, c.course_name, c.max_students
order by fill_rate_pct desc;

select s.student_id,
       s.gpa as stored_gpa,
       round(least(avg(e.score) / 25, 4), 2) as r7_gpa
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by s.student_id, s.gpa
having abs(s.gpa - round(least(avg(e.score) / 25, 4), 2)) > 0.5;

select s.student_id,
       s.first_name,
       s.last_name,
       (select count(*) from enrollments e where e.student_id = s.student_id and e.score is null) as ungraded_courses
from students s
where exists (
    select 1 from enrollments e where e.student_id = s.student_id and e.score is null
);


-- =========================================
-- SCRIPT  : 02_functions.sql
-- Purpose : five read-only helper functions
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_letter_grade (p_score in number) return varchar2 is
begin
  return case
    when p_score is null then null
    when p_score >= 90 then 'A'
    when p_score >= 80 then 'B'
    when p_score >= 70 then 'C'
    when p_score >= 60 then 'D'
    else 'F'
  end;
end fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, 'Unknown student' if ID does not exist
-- Rules   : none
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_student_name (p_student_id in students.student_id%type) return varchar2 is
  v_name varchar2(100);
begin
  select first_name || ' ' || last_name into v_name
  from students
  where student_id = p_student_id;

  return v_name;
exception
  when no_data_found then
    return 'Unknown student';
end fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students - Active enrollments), NULL if course missing
-- Rules   : R3
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%type) return number is
  v_max  courses.max_students%type;
  v_used number;
begin
  begin
    select max_students into v_max
    from courses
    where course_id = p_course_id;
  exception
    when no_data_found then
      return null;
  end;

  select count(*) into v_used
  from enrollments
  where course_id = p_course_id and status = 'Active';

  return v_max - v_used;
end fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of the student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals), NULL if nothing is graded
-- Rules   : R7
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_student_average (p_student_id in students.student_id%type) return number is
  v_avg number;
begin
  select round(avg(score), 2) into v_avg
  from enrollments
  where student_id = p_student_id and score is not null;

  return v_avg;
end fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks enrollment rules in a fixed order
-- Params  : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK' or the first failed rule
-- Rules   : R1, R2, R3, R4
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_can_enroll (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type
) return varchar2 is
  v_status students.status%type;
  v_gpa    students.gpa%type;
  v_code   courses.course_code%type;
  v_count  number;
begin
  begin
    select status, gpa into v_status, v_gpa
    from students
    where student_id = p_student_id;
  exception
    when no_data_found then
      return 'STUDENT NOT FOUND';
  end;

  if v_status <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;

  begin
    select course_code into v_code
    from courses
    where course_id = p_course_id;
  exception
    when no_data_found then
      return 'COURSE NOT FOUND';
  end;

  select count(*) into v_count
  from enrollments
  where student_id = p_student_id and course_id = p_course_id;

  if v_count > 0 then
    return 'ALREADY ENROLLED';
  end if;

  if fn_seats_left(p_course_id) <= 0 then
    return 'COURSE FULL';
  end if;

  if substr(regexp_substr(v_code, '[0-9]+'), 1, 1) = '5' and v_gpa < 3.0 then
    return 'GPA TOO LOW';
  end if;

  return 'OK';
end fn_can_enroll;
/


-- =========================================
-- SCRIPT  : 03_procedures.sql
-- Purpose : core registrar procedures
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes one row to registrar_log
-- Params   : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL
-- Rules    : R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_log_action (
  p_action     in registrar_log.action%type,
  p_student_id in registrar_log.student_id%type,
  p_course_id  in registrar_log.course_id%type default null,
  p_details    in registrar_log.details%type default null
) is
begin
  insert into registrar_log (log_id, action, student_id, course_id, details)
  values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_round_score (p_score in out number) is
begin
  p_score := round(p_score * 2) / 2;
end pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student if fn_can_enroll says OK, otherwise logs rejection
-- Params   : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
-- Rules    : R1-R4, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_enroll_student (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type,
  p_message    out varchar2
) is
  v_result varchar2(50);
  v_code   courses.course_code%type;
begin
  v_result := fn_can_enroll(p_student_id, p_course_id);

  if v_result = 'OK' then
    insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');

    select course_code into v_code from courses where course_id = p_course_id;
    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  else
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  end if;
end pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and saves a score and its grade
-- Params   : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_record_score (
  p_enrollment_id in enrollments.enrollment_id%type,
  p_score         in enrollments.score%type,
  p_message       out varchar2
) is
  v_score   number := p_score;
  v_old     enrollments.score%type;
  v_student enrollments.student_id%type;
  v_course  enrollments.course_id%type;
begin
  begin
    select score, student_id, course_id into v_old, v_student, v_course
    from enrollments
    where enrollment_id = p_enrollment_id;
  exception
    when no_data_found then
      null;
  end;

  if p_score is null or p_score < 0 or p_score > 100 then
    pr_log_action('SCORE_REJECTED', v_student, v_course, 'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
    p_message := 'Rejected: score must be between 0 and 100';
    return;
  end if;

  pr_round_score(v_score);

  update enrollments
  set score = v_score, grade = fn_letter_grade(v_score)
  where enrollment_id = p_enrollment_id;

  if sql%rowcount = 0 then
    pr_log_action('SCORE_REJECTED', null, null, 'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  else
    pr_log_action('SCORE', v_student, v_course, 'Enrollment ' || p_enrollment_id || ': old ' || nvl(to_char(v_old), 'none') || ', new ' || v_score);
    p_message := 'Score saved: ' || v_score || ' (' || fn_letter_grade(v_score) || ')';
  end if;
end pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates one student's gpa from graded scores
-- Params   : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Rules    : R7, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_recalculate_gpa (
  p_student_id in students.student_id%type,
  p_old_gpa    out students.gpa%type,
  p_new_gpa    out students.gpa%type
) is
  v_avg number;
begin
  select gpa into p_old_gpa from students where student_id = p_student_id;
  v_avg := fn_student_average(p_student_id);

  if v_avg is null then
    p_new_gpa := p_old_gpa;
    return;
  end if;

  p_new_gpa := least(round(v_avg / 25, 2), 4);

  if nvl(p_new_gpa, -1) <> nvl(p_old_gpa, -1) then
    update students set gpa = p_new_gpa where student_id = p_student_id;
    pr_log_action('GPA_UPDATE', p_student_id, null, 'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
  end if;
exception
  when no_data_found then
    p_old_gpa := null;
    p_new_gpa := null;
end pr_recalculate_gpa;
/

-- =========================================
-- SCRIPT  : 04_batch_and_reports.sql
-- Purpose : batch gpa recalculation and course report with cursors
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates gpa of all Active students with enough graded courses
-- Params   : p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules    : R7, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_recalculate_all_gpas (
  p_min_graded in number default 1,
  p_changed    out number,
  p_unchanged  out number
) is
  v_old students.gpa%type;
  v_new students.gpa%type;
begin
  p_changed := 0;
  p_unchanged := 0;

  for r in (
    select s.student_id,
           (select count(*) from enrollments e where e.student_id = s.student_id and e.score is not null) as graded
    from students s
    where s.status = 'Active'
  ) loop
    if r.graded >= p_min_graded then
      pr_recalculate_gpa(r.student_id, v_old, v_new);
      if nvl(v_old, -1) <> nvl(v_new, -1) then
        p_changed := p_changed + 1;
      else
        p_unchanged := p_unchanged + 1;
      end if;
    end if;
  end loop;
end pr_recalculate_all_gpas;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints a report per course and a department total
-- Params   : p_department IN VARCHAR2 DEFAULT NULL
-- Rules    : R3, R6
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_course_report (p_department in varchar2 default null) is
  cursor c_courses is
    select c.course_id,
           c.course_code,
           c.course_name,
           'Staff' as instructor
    from courses c
    where p_department is null or c.department = p_department
    order by c.course_code;

  cursor c_enr (p_course_id courses.course_id%type) is
    select score, grade from enrollments where course_id = p_course_id;

  v_course  c_courses%rowtype;
  v_graded  number;
  v_sum     number;
  v_a       number;
  v_b       number;
  v_c       number;
  v_d       number;
  v_f       number;
  t_courses number := 0;
  t_graded  number := 0;
  t_sum     number := 0;
begin
  dbms_output.put_line('COURSE REPORT - ' || nvl(p_department, 'All departments'));

  open c_courses;
  loop
    fetch c_courses into v_course;
    exit when c_courses%notfound;

    v_graded := 0;
    v_sum := 0;
    v_a := 0;
    v_b := 0;
    v_c := 0;
    v_d := 0;
    v_f := 0;

    for e in c_enr(v_course.course_id) loop
      if e.score is not null then
        v_graded := v_graded + 1;
        v_sum := v_sum + e.score;
        case e.grade
          when 'A' then v_a := v_a + 1;
          when 'B' then v_b := v_b + 1;
          when 'C' then v_c := v_c + 1;
          when 'D' then v_d := v_d + 1;
          else v_f := v_f + 1;
        end case;
      end if;
    end loop;

    dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name || ' | Instructor: ' || v_course.instructor || ' | Seats left: ' || fn_seats_left(v_course.course_id));
    dbms_output.put_line('   Graded: ' || v_graded || ' | Average: ' || case when v_graded = 0 then 'n/a' else to_char(round(v_sum / v_graded, 2)) end || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f);

    t_courses := t_courses + 1;
    t_graded := t_graded + v_graded;
    t_sum := t_sum + v_sum;
  end loop;
  close c_courses;

  dbms_output.put_line('TOTAL - courses: ' || t_courses || ' | graded: ' || t_graded || ' | average: ' || case when t_graded = 0 then 'n/a' else to_char(round(t_sum / t_graded, 2)) end);
end pr_course_report;
/

-- =========================================
-- SCRIPT  : 05_registration_day_test.sql
-- Purpose : registration day test, one transaction, ends with rollback
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

set serveroutput on
declare
  v_msg varchar2(200);
  v_enr enrollments.enrollment_id%type;
  v_old students.gpa%type;
  v_new students.gpa%type;
begin
  update students set status = 'Suspended' where student_id = 1049;
  update courses set max_students = 3 where course_id = 115;

  for r in (
    select 1010 as sid, 103 as cid from dual union all
    select 1001, 101 from dual union all
    select 1016, 110 from dual union all
    select 1049, 104 from dual union all
    select 1020, 115 from dual union all
    select 9999, 101 from dual union all
    select 1030, 999 from dual
  ) loop
  
    -- uses pr_enroll_student
    -- calling pr_enroll_student below:
    pr_enroll_student(r.sid, r.cid, v_msg);
    dbms_output.put_line(r.sid || '/' || r.cid || ' -> ' || v_msg);
  end loop;

  select enrollment_id into v_enr
  from enrollments
  where student_id = 1010 and course_id = 103;

  pr_record_score(v_enr, 87.3, v_msg);
  dbms_output.put_line('T8: ' || v_msg);
  pr_record_score(3, 91.2, v_msg);
  dbms_output.put_line('T9: ' || v_msg);
  pr_record_score(5, 105, v_msg);
  dbms_output.put_line('T10: ' || v_msg);
  pr_record_score(9999, 80, v_msg);
  dbms_output.put_line('T11: ' || v_msg);

  pr_recalculate_gpa(1001, v_old, v_new);
  dbms_output.put_line('T12: 1001 ' || v_old || ' -> ' || v_new);
  pr_recalculate_gpa(1010, v_old, v_new);
  dbms_output.put_line('T13: 1010 ' || v_old || ' -> ' || v_new);

  pr_course_report('Computer Science');
end;
/

select action, count(*) as rows_logged
from registrar_log
group by action
order by action;

select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE')
  and (object_name like 'FN\_%' escape '\' or object_name like 'PR\_%' escape '\')
order by object_type, object_name;

rollback;

select count(*) as enrollments_after_rollback from enrollments;
select count(*) as log_rows_after_rollback from registrar_log;