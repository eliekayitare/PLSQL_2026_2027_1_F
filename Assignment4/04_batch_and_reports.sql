-- ===========================================================
-- Assignment 4: AUCA Registrar Module
-- Phase 3: Batch GPA update and course report
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- No procedure here commits or rolls back (rule R9), the caller decides
-- ===========================================================
set serveroutput on

-- ===========================================================
-- PROCEDURE 3.1: pr_recalculate_all_gpas
-- ===========================================================
-- cursor for loop over the Active students
-- only students with at least p_min_graded graded courses are recalculated
create or replace procedure pr_recalculate_all_gpas (
  p_min_graded in number default 1,
  p_changed    out number,
  p_unchanged  out number
) is
  v_old number;
  v_new number;
begin
  p_changed := 0;
  p_unchanged := 0;

  for r in (select s.student_id,
                   (select count(*)
                    from enrollments e
                    where e.student_id = s.student_id
                    and e.score is not null) as graded_count
            from students s
            where s.status = 'Active'
            order by s.student_id)
  loop
    if r.graded_count >= p_min_graded then
      pr_recalculate_gpa(r.student_id, v_old, v_new);

      if v_new <> v_old then
        p_changed := p_changed + 1;
      else
        p_unchanged := p_unchanged + 1;
      end if;
    end if;
  end loop;
end pr_recalculate_all_gpas;
/

-- call 1: default value of p_min_graded (1)
-- the rollback at the end puts the data back as it was
declare
  v_changed   number;
  v_unchanged number;
begin
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  dbms_output.put_line('Default (min graded = 1) -> changed: ' || v_changed || ', unchanged: ' || v_unchanged);
end;
/

select action, count(*) as log_rows
from registrar_log
group by action;

rollback;

-- call 2: named notation, only students with at least 3 graded courses
declare
  v_changed   number;
  v_unchanged number;
begin
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  dbms_output.put_line('Named (min graded = 3) -> changed: ' || v_changed || ', unchanged: ' || v_unchanged);
end;
/

select action, count(*) as log_rows
from registrar_log
group by action;

rollback;

-- ===========================================================
-- PROCEDURE 3.2: pr_course_report
-- ===========================================================
-- outer explicit cursor (open, fetch, close) over the courses
-- inner cursor with a parameter (p_course_id) over the enrollments of one course
-- a null department means all departments
create or replace procedure pr_course_report (p_department in varchar2 default null) is
  cursor c_courses is
    select course_id, course_code, course_name, instructor
    from courses
    where p_department is null
       or department = p_department
    order by course_code;

  cursor c_enr (p_course_id number) is
    select score
    from enrollments
    where course_id = p_course_id;

  v_course     c_courses%rowtype;
  v_graded     number;
  v_sum        number;
  v_a          number;
  v_b          number;
  v_c          number;
  v_d          number;
  v_f          number;
  v_avg_text   varchar2(10);
  v_courses    number := 0;
  v_tot_graded number := 0;
  v_tot_sum    number := 0;
begin
  dbms_output.put_line('===== Course report: ' || nvl(p_department, 'All departments') || ' =====');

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

    -- the case adds 1 to the counter of the letter that matches the score
    for e in c_enr(v_course.course_id) loop
      if e.score is not null then
        v_graded := v_graded + 1;
        v_sum := v_sum + e.score;
      end if;
      v_a := v_a + case when fn_letter_grade(e.score) = 'A' then 1 else 0 end;
      v_b := v_b + case when fn_letter_grade(e.score) = 'B' then 1 else 0 end;
      v_c := v_c + case when fn_letter_grade(e.score) = 'C' then 1 else 0 end;
      v_d := v_d + case when fn_letter_grade(e.score) = 'D' then 1 else 0 end;
      v_f := v_f + case when fn_letter_grade(e.score) = 'F' then 1 else 0 end;
    end loop;

    if v_graded > 0 then
      v_avg_text := to_char(round(v_sum / v_graded, 2));
    else
      v_avg_text := 'none';
    end if;

    dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
    dbms_output.put_line('  Instructor: ' || v_course.instructor
                         || ' | Seats left: ' || fn_seats_left(v_course.course_id)
                         || ' | Graded: ' || v_graded
                         || ' | Average: ' || v_avg_text);
    dbms_output.put_line('  Grades -> A: ' || v_a || '  B: ' || v_b || '  C: ' || v_c
                         || '  D: ' || v_d || '  F: ' || v_f);

    v_courses := v_courses + 1;
    v_tot_graded := v_tot_graded + v_graded;
    v_tot_sum := v_tot_sum + v_sum;
  end loop;
  close c_courses;

  if v_tot_graded > 0 then
    v_avg_text := to_char(round(v_tot_sum / v_tot_graded, 2));
  else
    v_avg_text := 'none';
  end if;

  dbms_output.put_line('TOTAL ' || nvl(p_department, 'All departments') || ': ' || v_courses
                       || ' courses, ' || v_tot_graded || ' graded scores, average ' || v_avg_text);
end pr_course_report;
/

-- call 1: positional notation
begin
  pr_course_report('Computer Science');
end;
/

-- call 2: named notation
begin
  pr_course_report(p_department => 'English');
end;
/

-- call 3: no argument, all departments
begin
  pr_course_report;
end;
/
