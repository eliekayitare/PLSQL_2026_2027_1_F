-- =====================================================================
-- Assignment 4 - Phase 3: Batch processing and reports with cursors
-- Author :isingizwe hugue christopher   ID:28541
-- =====================================================================
set serveroutput on

/* ===============================================
PROCEDURE: pr_recalculate_all_gpas
Purpose: recalculates the GPA of every Active student who has at least
         p_min_graded graded courses, and counts the changes
Params : p_min_graded IN  NUMBER DEFAULT 1
         p_changed    OUT NUMBER   (GPAs that changed)
         p_unchanged  OUT NUMBER   (GPAs that stayed the same)
Rules  : R7, R8 (through pr_recalculate_gpa), R9
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_recalculate_all_gpas (
  p_min_graded in  number default 1,
  p_changed    out number,
  p_unchanged  out number
)
is
  v_old students.gpa%type;
  v_new students.gpa%type;
begin
  p_changed   := 0;
  p_unchanged := 0;

  for r in (select s.student_id,
                   (select count(*)
                    from   enrollments e
                    where  e.student_id = s.student_id
                    and    e.score is not null) as graded
            from   students s
            where  s.status = 'Active'
            order by s.student_id)
  loop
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



/* ===============================================
PROCEDURE: pr_course_report
Purpose: prints, per course of a department, instructor, seats left,
         graded count, average score and A-F distribution, then a total
Params : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
Rules  : R3 (fn_seats_left), R6 (fn_letter_grade), R9
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_course_report (
  p_department in varchar2 default null
)
is
  cursor c_courses is
    select course_id, course_code, course_name, instructor
    from   courses
    where  p_department is null or department = p_department
    order by course_code;

  cursor c_enr (p_course_id courses.course_id%type) is
    select score
    from   enrollments
    where  course_id = p_course_id
    and    status    = 'Active';

  v_course c_courses%rowtype;
  v_letter varchar2(1);

  v_enrolled number;
  v_graded   number;
  v_sum      number;
  v_a number; v_b number; v_c number; v_d number; v_f number;

  t_courses  number := 0;
  t_enrolled number := 0;
  t_graded   number := 0;
  t_sum      number := 0;
  t_a number := 0; t_b number := 0; t_c number := 0; t_d number := 0; t_f number := 0;
begin
  dbms_output.put_line('=== COURSE REPORT: ' || nvl(p_department, 'ALL DEPARTMENTS') || ' ===');

  open c_courses;
  loop
    fetch c_courses into v_course;
    exit when c_courses%notfound;

    v_enrolled := 0; v_graded := 0; v_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    for e in c_enr(v_course.course_id) loop
      v_enrolled := v_enrolled + 1;
      if e.score is not null then
        v_graded := v_graded + 1;
        v_sum    := v_sum + e.score;
        v_letter := fn_letter_grade(e.score);
        case v_letter
          when 'A' then v_a := v_a + 1;
          when 'B' then v_b := v_b + 1;
          when 'C' then v_c := v_c + 1;
          when 'D' then v_d := v_d + 1;
          when 'F' then v_f := v_f + 1;
          else null;
        end case;
      end if;
    end loop;

    dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name
      || ' | Instructor: ' || nvl(v_course.instructor, 'n/a')
      || ' | Seats left: ' || nvl(to_char(fn_seats_left(v_course.course_id)), 'n/a'));
    dbms_output.put_line('    Enrolled: ' || v_enrolled
      || ' | Graded: ' || v_graded
      || ' | Average: ' || case when v_graded > 0
                                then to_char(round(v_sum / v_graded, 2), 'FM990.00')
                                else 'n/a' end
      || ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c
      || ' D:' || v_d || ' F:' || v_f);

    t_courses  := t_courses + 1;
    t_enrolled := t_enrolled + v_enrolled;
    t_graded   := t_graded + v_graded;
    t_sum      := t_sum + v_sum;
    t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
    t_d := t_d + v_d; t_f := t_f + v_f;
  end loop;
  close c_courses;

  dbms_output.put_line('--- TOTAL ' || nvl(p_department, 'ALL DEPARTMENTS') || ': '
    || t_courses || ' courses | Enrolled: ' || t_enrolled
    || ' | Graded: ' || t_graded
    || ' | Average: ' || case when t_graded > 0
                              then to_char(round(t_sum / t_graded, 2), 'FM990.00')
                              else 'n/a' end
    || ' | A:' || t_a || ' B:' || t_b || ' C:' || t_c
    || ' D:' || t_d || ' F:' || t_f);
end pr_course_report;
/

declare
  v_changed   number;
  v_unchanged number;
  v_gpa       students.gpa%type;
begin
  select gpa into v_gpa from students where student_id = 1050;
  dbms_output.put_line('Student 1050 GPA before: ' || v_gpa);

  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  dbms_output.put_line('Default (min 1 graded): changed=' || v_changed
                       || ', unchanged=' || v_unchanged);
  select gpa into v_gpa from students where student_id = 1050;
  dbms_output.put_line('Student 1050 GPA after : ' || v_gpa);
  rollback;

  pr_recalculate_all_gpas(p_min_graded => 3,
                          p_changed    => v_changed,
                          p_unchanged  => v_unchanged);
  dbms_output.put_line('Named (min 3 graded) : changed=' || v_changed
                       || ', unchanged=' || v_unchanged);
  rollback;
end;
/

begin
  pr_course_report('Computer Science');
  dbms_output.put_line(' ');
  pr_course_report(p_department => 'English');
  dbms_output.put_line(' ');
  pr_course_report;
end;
/

select count(*) as log_rows_left from registrar_log;
