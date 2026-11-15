

-- ===========================================
-- procedure: pr_recalculate_all_gpas
-- purpose : recalculates gpas of all active students who have
--           at least p_min_graded graded courses
-- params  : p_min_graded in  number default 1
--           p_changed    out number
--           p_unchanged  out number
-- rules   : r7, r8, r9 (via pr_recalculate_gpa)
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace procedure pr_recalculate_all_gpas (
  p_min_graded in  number default 1,
  p_changed    out number,
  p_unchanged  out number
) is
  v_old students.gpa%type;
  v_new students.gpa%type;
begin
  p_changed   := 0;
  p_unchanged := 0;

  for r in (select s.student_id,
                   (select count(*) from enrollments e
                    where  e.student_id = s.student_id
                    and    e.score is not null) as graded
            from   students s
            where  s.status = 'Active') loop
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
-- procedure: pr_course_report
-- purpose : prints statistics per course and a department total
-- params  : p_department in varchar2 default null (null = all departments)
-- rules   : r6 (via fn_letter_grade), uses fn_seats_left
-- author  : Laure Inema | id: 28954
-- ===========================================
create or replace procedure pr_course_report (
  p_department in varchar2 default null
) is
  cursor c_courses is
    select course_id, course_code, course_name, instructor
    from   courses
    where  p_department is null or department = p_department
    order  by course_code;

  cursor c_enr (p_course_id courses.course_id%type) is
    select score from enrollments where course_id = p_course_id;

  v_course  c_courses%rowtype;
  v_graded  number;
  v_sum     number;
  v_a number; v_b number; v_c number; v_d number; v_f number;
  t_courses number := 0;
  t_graded  number := 0;
  t_sum     number := 0;
  t_a number := 0; t_b number := 0; t_c number := 0; t_d number := 0; t_f number := 0;
begin
  dbms_output.put_line('=== course report: ' || nvl(p_department, 'all departments') || ' ===');

  open c_courses;
  loop
    fetch c_courses into v_course;
    exit when c_courses%notfound;

    v_graded := 0; v_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    for e in c_enr(v_course.course_id) loop
      if e.score is not null then
        v_graded := v_graded + 1;
        v_sum    := v_sum + e.score;
        case fn_letter_grade(e.score)
          when 'A' then v_a := v_a + 1;
          when 'B' then v_b := v_b + 1;
          when 'C' then v_c := v_c + 1;
          when 'D' then v_d := v_d + 1;
          else v_f := v_f + 1;
        end case;
      end if;
    end loop;

    dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name ||
      ' | instructor: ' || nvl(v_course.instructor, 'n/a') ||
      ' | seats left: ' || fn_seats_left(v_course.course_id) ||
      ' | graded: ' || v_graded ||
      ' | avg: ' || case when v_graded > 0
                         then to_char(round(v_sum / v_graded, 2)) else 'n/a' end ||
      ' | a=' || v_a || ' b=' || v_b || ' c=' || v_c || ' d=' || v_d || ' f=' || v_f);

    t_courses := t_courses + 1;
    t_graded  := t_graded + v_graded;
    t_sum     := t_sum + v_sum;
    t_a := t_a + v_a; t_b := t_b + v_b; t_c := t_c + v_c;
    t_d := t_d + v_d; t_f := t_f + v_f;
  end loop;
  close c_courses;

  dbms_output.put_line('total ' || nvl(p_department, 'all') || ': ' || t_courses ||
    ' courses | graded: ' || t_graded ||
    ' | avg: ' || case when t_graded > 0
                       then to_char(round(t_sum / t_graded, 2)) else 'n/a' end ||
    ' | a=' || t_a || ' b=' || t_b || ' c=' || t_c || ' d=' || t_d || ' f=' || t_f);
end pr_course_report;
/

-- test 3.1: rollback between the calls so both start from the same data
declare
  v_ch number;
  v_un number;
begin
  pr_recalculate_all_gpas(p_changed => v_ch, p_unchanged => v_un);
  dbms_output.put_line('default call : changed=' || v_ch || ' unchanged=' || v_un);
  rollback;

  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_ch, p_unchanged => v_un);
  dbms_output.put_line('named (3)    : changed=' || v_ch || ' unchanged=' || v_un);
  rollback;
end;
/

-- test 3.2: positional, named and no argument
begin
  pr_course_report('Computer Science');
end;
/

begin
  pr_course_report(p_department => 'English');
end;
/

begin
  pr_course_report;
end;
/