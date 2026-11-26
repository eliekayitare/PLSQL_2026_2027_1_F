-- ==========================================
-- package : report_pkg
-- Author:Musabwa Kagisha Jemuel | Id:20251SEN172
-- ==========================================
create or replace package report_pkg as

  function tuition_for_credits(p_credits in number) return number;

  function tuition_for_student(p_student_id in number) return number;

  procedure student_transcript(p_student_id in number);

  procedure course_report(p_department in varchar2 default null);

  procedure audit_report(p_since in timestamp default trunc(systimestamp));

end report_pkg;
/
show errors package report_pkg

create or replace package body report_pkg as

  -- -------------------------------------------------------------------
  -- function : active_credits (private)
  -- purpose  : adds the credits of the active enrollments of a student
  -- rules    : r10 
  -- -------------------------------------------------------------------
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

  -- --------------------------------------------------------------------------
  -- procedure:student_transcript
  -- purpose:prints one line per course (code, name, credits, score or
  -- 'not graded', grade), then the gpa, total credits and tuition
  -- rules:r6
  -- ---------------------------------------------------------------------------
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
  -- procedure: course_report
  -- purpose  : prints, for each course, the seats left and how many a, b, c,
  -- d and f scores and ungraded enrollments it has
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

  -- ------------------------------------------------------------
  -- procedure:audit_report
  -- purpose:prints,for every enrollment that has audit rows since a
  -- moment,the student name,the course code and one line per
  -- change,then the number of inserts, updates and deletes
  -- rules:r7
  -- ------------------------------------------------------------
  procedure audit_report(p_since in timestamp default trunc(systimestamp)) is
    cursor c_enrollments is
      select a.enrollment_id,
             max(a.student_id) as student_id,
             max(a.course_id)  as course_id
      from   enrollment_audit a
      where  a.changed_at >= p_since
      group  by a.enrollment_id
      order  by a.enrollment_id;

    cursor c_changes(p_enrollment_id in number) is
      select action, old_score, new_score, old_grade, new_grade,
             changed_by, changed_at
      from   enrollment_audit
      where  enrollment_id = p_enrollment_id
      and    changed_at   >= p_since
      order  by audit_id;

    v_enr     c_enrollments%rowtype;
    v_code    courses.course_code%type;
    v_inserts pls_integer := 0;
    v_updates pls_integer := 0;
    v_deletes pls_integer := 0;
  begin
    open c_enrollments;
    loop
      fetch c_enrollments into v_enr;
      exit when c_enrollments%notfound;

      begin
        select course_code into v_code from courses where course_id = v_enr.course_id;
      exception
        when no_data_found then
          v_code := 'n/a';
      end;

      dbms_output.put_line('Enrollment ' || v_enr.enrollment_id || ' | '
                           || reg_util_pkg.student_name(v_enr.student_id)
                           || ' | ' || v_code);

      for r in c_changes(v_enr.enrollment_id) loop
        dbms_output.put_line('  ' || r.action
                             || ' | score ' || nvl(to_char(r.old_score, 'fm990.0'), 'null')
                             || ' -> ' || nvl(to_char(r.new_score, 'fm990.0'), 'null')
                             || ' | grade ' || nvl(r.old_grade, 'null')
                             || ' -> ' || nvl(r.new_grade, 'null')
                             || ' | by ' || r.changed_by
                             || ' at ' || to_char(r.changed_at, 'hh24:mi:ss'));

        case r.action
          when 'I' then v_inserts := v_inserts + 1;
          when 'U' then v_updates := v_updates + 1;
          when 'D' then v_deletes := v_deletes + 1;
          else null;
        end case;
      end loop;
    end loop;
    close c_enrollments;

    dbms_output.put_line('reported: ' || v_inserts || ' insert(s), '
                         || v_updates || ' update(s), ' || v_deletes || ' delete(s)');
  end audit_report;

end report_pkg;
/
show errors package body report_pkg

select object_name, object_type, status
from   user_objects
where  lower(object_name) = 'report_pkg'
order  by object_type;

set serveroutput on size unlimited
exec report_pkg.audit_report
