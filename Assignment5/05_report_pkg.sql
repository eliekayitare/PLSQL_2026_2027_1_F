-- ==========================================
-- package:report_pkg
-- purpose:tuition functions (rule r10), a transcript of one student and a
--           report of the courses with seats left and grade distribution
-- Name:Musabwa Kagisha Jemuel
-- Author:20251SEN172
-- ==========================================
create or replace package report_pkg as

  function tuition_for_credits(p_credits in number) return number;

  function tuition_for_student(p_student_id in number) return number;

  procedure student_transcript(p_student_id in number);

  procedure course_report(p_department in varchar2 default null);

end report_pkg;
/
show errors package report_pkg

create or replace package body report_pkg as

  -- ------------------------------------------------------------
  -- function:active_credits (private)
  -- purpose:adds the credits of the active enrollments of a student
  -- rules:r10
  -- ------------------------------------------------------------
  function active_credits(p_student_id in number) return number is
    v_credits number;
  begin
    select nvl(sum(c.credits), 0)
    into   v_credits
    from   enrollments e
           join courses c on c.course_id = e.course_id
    where  e.student_id = p_student_id
    and    e.status     = reg_constants_pkg.c_enroll_active;
    return v_credits;
  end active_credits;

  -- ------------------------------------------------------------
  -- function:tuition_for_credits
  -- purpose:tuition for a number of credits
  -- rules:r10
  -- ------------------------------------------------------------
  function tuition_for_credits(p_credits in number) return number is
  begin
    return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  end tuition_for_credits;

  -- ------------------------------------------------------------
  -- function:tuition_for_student
  -- purpose:tuition of the active enrollments of one student
  -- rules:r10
  -- ------------------------------------------------------------
  function tuition_for_student(p_student_id in number) return number is
  begin
    return tuition_for_credits(active_credits(p_student_id));
  end tuition_for_student;

  -- ------------------------------------------------------------
  -- procedure: student_transcript
  -- purpose  : prints one line per course (code, name, credits, score or
  --            'Not graded', grade), then the gpa, total credits and tuition
  -- rules:r6,r10
  -- ------------------------------------------------------------
  procedure student_transcript(p_student_id in number) is
    v_gpa students.gpa%type;
  begin
    begin
      select gpa into v_gpa from students where student_id = p_student_id;
    exception
      when no_data_found then
        dbms_output.put_line('transcript: ' || reg_util_pkg.student_name(p_student_id));
        return;
    end;

    dbms_output.put_line('transcript of ' || reg_util_pkg.student_name(p_student_id)
                         || ' (id ' || p_student_id || ')');
    dbms_output.put_line(rpad('code', 10) || rpad('course', 32) || rpad('credits', 9)
                         || rpad('score', 12) || 'grade');

    for r in (select c.course_code, c.course_name, c.credits, e.score
              from   enrollments e
                     join courses c on c.course_id = e.course_id
              where  e.student_id = p_student_id
              order  by c.course_code)
    loop
      dbms_output.put_line(rpad(r.course_code, 10)
                           || rpad(substr(r.course_name, 1, 30), 32)
                           || rpad(r.credits, 9)
                           || rpad(nvl(to_char(r.score, 'fm990.0'), 'Not graded'), 12)
                           || nvl(reg_util_pkg.letter_grade(r.score), '-'));
    end loop;

    dbms_output.put_line('gpa           : ' || nvl(to_char(v_gpa, 'fm0.00'), 'n/a'));
    dbms_output.put_line('total credits : ' || active_credits(p_student_id));
    dbms_output.put_line('tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  end student_transcript;

  -- ------------------------------------------------------------
  -- procedure:course_report
  -- purpose:prints, for each course, the seats left and how many a, b, c,
  --            d and f scores and ungraded enrollments it has
  -- params:p_department (in, default null) - null means all departments
  -- rules:r3,r6
  -- ------------------------------------------------------------
  procedure course_report(p_department in varchar2 default null) is
    cursor c_courses(p_dept in varchar2) is
      select course_id, course_code, course_name, max_students
      from   courses
      where  p_dept is null or upper(department) = upper(p_dept)
      order  by course_code;

    cursor c_enrol(p_course_id in number) is
      select score
      from   enrollments
      where  course_id = p_course_id;

    v_course   c_courses%rowtype;
    v_a        pls_integer;
    v_b        pls_integer;
    v_c        pls_integer;
    v_d        pls_integer;
    v_f        pls_integer;
    v_ungraded pls_integer;
    v_printed  pls_integer := 0;
  begin
    open c_courses(p_department);
    loop
      fetch c_courses into v_course;
      exit when c_courses%notfound;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

      for r in c_enrol(v_course.course_id) loop
        case reg_util_pkg.letter_grade(r.score)
          when 'A' then v_a := v_a + 1;
          when 'B' then v_b := v_b + 1;
          when 'C' then v_c := v_c + 1;
          when 'D' then v_d := v_d + 1;
          when 'F' then v_f := v_f + 1;
          else v_ungraded := v_ungraded + 1;
        end case;
      end loop;

      dbms_output.put_line(rpad(v_course.course_code, 9)
                           || rpad(substr(v_course.course_name, 1, 28), 30)
                           || 'seats left: '
                           || rpad(nvl(to_char(reg_util_pkg.seats_left(v_course.course_id)), 'n/a'), 5)
                           || 'a:' || v_a || ' b:' || v_b || ' c:' || v_c
                           || ' d:' || v_d || ' f:' || v_f || ' ungraded:' || v_ungraded);
      v_printed := v_printed + 1;
    end loop;
    close c_courses;

    if v_printed = 0 then
      dbms_output.put_line('no courses found');
    end if;
  end course_report;

end report_pkg;
/
show errors package body report_pkg

-- 4.1 proof: the tuition from the package is compared with the same value
select s.student_id,
       report_pkg.tuition_for_student(s.student_id)                    as tuition_pkg,
       nvl((select sum(c.credits) * 150000
            from   enrollments e join courses c on c.course_id = e.course_id
            where  e.student_id = s.student_id and e.status = 'Active'), 0) as tuition_baseline,
       case when report_pkg.tuition_for_student(s.student_id)
                 = nvl((select sum(c.credits) * 150000
                        from   enrollments e join courses c on c.course_id = e.course_id
                        where  e.student_id = s.student_id and e.status = 'Active'), 0)
            then 'match' else 'different' end                          as result
from   students s
where  s.student_id between 1001 and 1010
order  by s.student_id;

-- 4.2 transcripts of two students (one line per course, then gpa, credits, tuition)
set serveroutput on size unlimited
exec report_pkg.student_transcript(1001)
exec report_pkg.student_transcript(1010)

-- 4.3 course report of all departments; the cs lines must agree with the

exec report_pkg.course_report

