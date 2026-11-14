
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
