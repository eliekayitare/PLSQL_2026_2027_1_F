set serveroutput on size unlimited
 
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student with enough graded courses
-- Params : p_min_graded IN NUMBER DEFAULT 1,
--          p_changed OUT NUMBER,
--          p_unchanged OUT NUMBER
-- Rules : R1 (Active students only), R7, R8, R9
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_recalculate_all_gpas (
  p_min_graded in number default 1,
  p_changed    out number,
  p_unchanged  out number
)
is
  v_old students.gpa%type;
  v_new students.gpa%type;
begin
  p_changed := 0;
  p_unchanged := 0;
 
  -- cursor for loop over the Active students, with their number of graded courses worked out in the query
  for r in (select s.student_id,
                   (select count(e.score) from enrollments e
                    where e.student_id = s.student_id) as graded_count
            from students s
            where s.status = 'Active'
            order by s.student_id) loop
    if r.graded_count >= p_min_graded then
      pr_recalculate_gpa(r.student_id, v_old, v_new);
      if v_old is null or v_new <> v_old then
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
-- Purpose : prints a performance report per course and a department total
-- Params : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules : R3 (seats left through fn_seats_left), R6 (grades through fn_letter_grade), R9
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_course_report (p_department in varchar2 default null)
is
  -- outer explicit cursor over the courses of the department (or all of them)
  cursor c_course is
    select course_id, course_code, course_name, instructor
    from courses
    where p_department is null or department = p_department
    order by course_code;
  r_course c_course%rowtype;
 
  -- inner cursor with a parameter over one course's enrollments
  cursor c_enr (p_course_id courses.course_id%type) is
    select score from enrollments where course_id = p_course_id;
 
  v_graded   number;
  v_sum      number;
  v_a number; v_b number; v_c number; v_d number; v_f number;
  v_courses  number := 0;
  v_tot_graded number := 0;
  v_tot_sum  number := 0;
begin
  dbms_output.put_line('===== Course Report: ' || nvl(p_department, 'All departments') || ' =====');
  open c_course;
  loop
    fetch c_course into r_course;
    exit when c_course%notfound;
    v_courses := v_courses + 1;
    v_graded := 0; v_sum := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
 
    for rec in c_enr(r_course.course_id) loop
      if rec.score is not null then
        v_graded := v_graded + 1;
        v_sum := v_sum + rec.score;
        -- grade distribution counted with a case, the letter comes from fn_letter_grade
        case fn_letter_grade(rec.score)
          when 'A' then v_a := v_a + 1;
          when 'B' then v_b := v_b + 1;
          when 'C' then v_c := v_c + 1;
          when 'D' then v_d := v_d + 1;
          else v_f := v_f + 1;
        end case;
      end if;
    end loop;
 
    v_tot_graded := v_tot_graded + v_graded;
    v_tot_sum := v_tot_sum + v_sum;
 
    dbms_output.put_line(r_course.course_code || ' - ' || r_course.course_name);
    dbms_output.put_line('  Instructor: ' || r_course.instructor ||
                         ' | Seats left: ' || fn_seats_left(r_course.course_id));
    dbms_output.put_line('  Graded: ' || v_graded || ' | Average: ' ||
                         case when v_graded = 0 then 'N/A' else to_char(round(v_sum / v_graded, 2)) end);
    dbms_output.put_line('  Grades: A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f);
  end loop;
  close c_course;
 
  dbms_output.put_line('TOTAL ' || nvl(p_department, 'All departments') || ': ' || v_courses ||
                       ' course(s), ' || v_tot_graded || ' graded, average ' ||
                       case when v_tot_graded = 0 then 'N/A' else to_char(round(v_tot_sum / v_tot_graded, 2)) end);
exception
  when others then
    if c_course%isopen then
      close c_course;
    end if;
    raise;
end pr_course_report;
/
 
-- ===========================================
-- TASK 3.1 TEST: calling pr_recalculate_all_gpas twice, then rolling back
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
declare
  v_changed   number;
  v_unchanged number;
begin
  -- default value for p_min_graded, positional notation for the OUT parameters
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  dbms_output.put_line('Default (min 1): changed ' || v_changed || ', unchanged ' || v_unchanged);
 
  -- named notation with p_min_graded => 3
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  dbms_output.put_line('Named (min 3): changed ' || v_changed || ', unchanged ' || v_unchanged);
 
  -- the module never commits (R9), so the caller undoes the test here
  rollback;
  dbms_output.put_line('Changes rolled back');
end;
/
-- The second call finds nothing left to change, because the first one already fixed the GPAs inside this transaction. Compare the first line with the GPA check from 01_setup_and_baseline.sql for the README.
 
-- ===========================================
-- TASK 3.2 TEST: calling pr_course_report three ways
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
begin
  pr_course_report('Computer Science');           -- positional
  pr_course_report(p_department => 'English');    -- named
  pr_course_report;                               -- no argument, all departments
end;
/