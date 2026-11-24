-- Run after 04_registrar_pkg.sql
set serveroutput on size unlimited

-- ===========================================
-- PACKAGE : report_pkg (specification)
-- Purpose : tuition and reports for the Finance Office and the Registrar
-- Public : tuition_for_credits, tuition_for_student, student_transcript, course_report
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package report_pkg is
  function tuition_for_credits (p_credits in number) return number;
  function tuition_for_student (p_student_id in number) return number;
  procedure student_transcript (p_student_id in number);
  procedure course_report (p_department in varchar2 default null);
end report_pkg;
/

-- ===========================================
-- PACKAGE BODY : report_pkg
-- Purpose : implementation; the two functions do not change data so they can be used in SELECT statements
-- Rules : R6, R10
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package body report_pkg is

  -- tuition_for_credits: credits * tuition rate (R10). Params: p_credits IN.
  function tuition_for_credits (p_credits in number) return number is
  begin
    return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  end tuition_for_credits;

  -- tuition_for_student: credits of the student's Active enrollments, priced with tuition_for_credits (R10).
  -- Params: p_student_id IN.
  function tuition_for_student (p_student_id in number) return number is
    v_credits number;
  begin
    select nvl(sum(c.credits), 0) into v_credits
    from enrollments e
    join courses c on c.course_id = e.course_id
    where e.student_id = p_student_id
    and e.status = reg_constants_pkg.c_enrollment_active;

    return tuition_for_credits(v_credits);
  end tuition_for_student;

  -- student_transcript: one line per course, then GPA, total credits and tuition. Params: p_student_id IN.
  procedure student_transcript (p_student_id in number) is
    v_gpa     students.gpa%type;
    v_credits number := 0;
  begin
    select gpa into v_gpa from students where student_id = p_student_id;

    dbms_output.put_line('===== Transcript: ' || reg_util_pkg.student_name(p_student_id) ||
                         ' (' || p_student_id || ') =====');

    -- cursor for loop over the student's enrollments
    for r in (select c.course_code, c.course_name, c.credits, e.score, e.status
              from enrollments e
              join courses c on c.course_id = e.course_id
              where e.student_id = p_student_id
              order by c.course_code) loop
      dbms_output.put_line(r.course_code || ' | ' || r.course_name || ' | ' || r.credits || ' credits | ' ||
                           case when r.score is null then 'Not graded' else to_char(r.score) end || ' | ' ||
                           nvl(reg_util_pkg.letter_grade(r.score), '-'));
      -- only Active enrollments count towards the credits, like in the tuition
      if r.status = reg_constants_pkg.c_enrollment_active then
        v_credits := v_credits + r.credits;
      end if;
    end loop;

    dbms_output.put_line('GPA: ' || nvl(to_char(v_gpa, 'FM0.00'), 'none'));
    dbms_output.put_line('Total credits: ' || v_credits);
    dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  exception
    when no_data_found then
      dbms_output.put_line('Unknown student ' || p_student_id);
  end student_transcript;

  -- course_report: per course seats left, graded count, average and grade distribution, then a total line.
  -- Params: p_department IN (NULL = all departments).
  procedure course_report (p_department in varchar2) is
    -- explicit outer cursor over the courses of the department (or all)
    cursor c_course is
      select course_id, course_code, course_name, instructor
      from courses
      where p_department is null or department = p_department
      order by course_code;
    r_course c_course%rowtype;

    -- inner cursor with a parameter over one course's enrollments
    cursor c_enr (p_course_id courses.course_id%type) is
      select score from enrollments where course_id = p_course_id;

    v_graded       number;
    v_sum          number;
    v_a number; v_b number; v_c number; v_d number; v_f number;
    v_courses      number := 0;
    v_tot_graded   number := 0;
    v_tot_sum      number := 0;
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
          -- grade distribution: the letter comes from reg_util_pkg.letter_grade
          case reg_util_pkg.letter_grade(rec.score)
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
                           ' | Seats left: ' || reg_util_pkg.seats_left(r_course.course_id));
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
  end course_report;

end report_pkg;
/

-- ===========================================
-- TASK 4.1 TEST: tuition_for_student in a SELECT for students 1001 to 1010
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select s.student_id,
reg_util_pkg.student_name(s.student_id) as full_name,
report_pkg.tuition_for_student(s.student_id) as tuition_rwf
from students s
where s.student_id between 1001 and 1010
order by s.student_id;
-- Compare this column with tuition_rwf in the tuition baseline of 01_setup_and_baseline.sql; the values have to be identical.

-- ===========================================
-- TASK 4.2 TEST: student_transcript
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
begin
  report_pkg.student_transcript(1001);
end;
/

-- ===========================================
-- TASK 4.3 TEST: course_report (Computer Science, then all departments)
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
begin
  report_pkg.course_report('Computer Science');
  report_pkg.course_report;
end;
/
-- The Computer Science grade counts must agree with the grade distribution query in 01_setup_and_baseline.sql.
