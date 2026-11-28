-- Run after 04_audit_cascade_triggers.sql
set serveroutput on size unlimited

-- ===========================================
-- PACKAGE : report_pkg (specification) - Assignment 5 version plus audit_report
-- Purpose : tuition and reports, now with the audit report (R7)
-- Public : tuition_for_credits, tuition_for_student, student_transcript, course_report, audit_report
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package report_pkg is
  function tuition_for_credits (p_credits in number) return number;
  function tuition_for_student (p_student_id in number) return number;
  procedure student_transcript (p_student_id in number);
  procedure course_report (p_department in varchar2 default null);
  procedure audit_report (p_since in timestamp default trunc(systimestamp));
end report_pkg;
/

-- ===========================================
-- PACKAGE BODY : report_pkg
-- Purpose : implementation; unchanged from Assignment 5, with the new audit_report added at the end
-- Rules : R6, R10 (Assignment 5), R7 (audit_report)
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

  -- audit_report: prints the audit trail since p_since, one block per enrollment, then the totals of the changes.
  -- Params: p_since IN (default: the start of today). Reads ENROLLMENT_AUDIT only (R7), changes nothing.
  procedure audit_report (p_since in timestamp) is
    -- explicit outer cursor over the distinct enrollments that have audit rows since p_since
    cursor c_enr is
      select a.enrollment_id, max(a.student_id) as student_id, max(a.course_id) as course_id
      from enrollment_audit a
      where a.changed_at >= p_since
      group by a.enrollment_id
      order by a.enrollment_id;
    r_enr c_enr%rowtype;

    -- inner cursor with a parameter over the audit rows of one enrollment, in the order they happened
    cursor c_aud (p_enrollment_id enrollment_audit.enrollment_id%type) is
      select action, old_status, new_status, old_score, new_score, old_grade, new_grade, changed_by, changed_at
      from enrollment_audit
      where enrollment_id = p_enrollment_id and changed_at >= p_since
      order by audit_id;

    v_code courses.course_code%type;
    v_ins  number := 0;
    v_upd  number := 0;
    v_del  number := 0;
  begin
    dbms_output.put_line('===== Audit Report since ' || to_char(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' =====');
    open c_enr;
    loop
      fetch c_enr into r_enr;
      exit when c_enr%notfound;

      begin
        select course_code into v_code from courses where course_id = r_enr.course_id;
      exception
        when no_data_found then
          v_code := '?';
      end;
      dbms_output.put_line('Enrollment ' || r_enr.enrollment_id || ' | ' ||
                           reg_util_pkg.student_name(r_enr.student_id) || ' | ' || v_code);

      for rec in c_aud(r_enr.enrollment_id) loop
        -- count the change types with a case inside the loop
        case rec.action
          when 'I' then v_ins := v_ins + 1;
          when 'U' then v_upd := v_upd + 1;
          when 'D' then v_del := v_del + 1;
          else null;
        end case;

        dbms_output.put_line(rec.action || ' | score ' || nvl(to_char(rec.old_score), 'null') || ' -> ' ||
                             nvl(to_char(rec.new_score), 'null') ||
                             ' | grade ' || nvl(rec.old_grade, 'null') || ' -> ' || nvl(rec.new_grade, 'null') ||
                             ' | status ' || nvl(rec.old_status, 'null') || ' -> ' || nvl(rec.new_status, 'null') ||
                             ' | by ' || rec.changed_by || ' at ' || to_char(rec.changed_at, 'HH24:MI:SS'));
      end loop;
    end loop;
    close c_enr;

    dbms_output.put_line('Inserts: ' || v_ins || ' | Updates: ' || v_upd || ' | Deletes: ' || v_del);
  exception
    when others then
      if c_enr%isopen then
        close c_enr;
      end if;
      raise;
  end audit_report;

end report_pkg;
/

-- ===========================================
-- TASK 4.1 TEST: the old routines still work and audit_report runs
-- Student: Guy Nkubana | ID: 29056
-- ===========================================
select report_pkg.tuition_for_student(1001) as tuition_1001 from dual;

begin
  -- the audit table is empty for now (the Go-Live test fills it), so this prints only the header and the totals
  report_pkg.audit_report;
end;
/
-- audit_report is tested with real changes in 06_go_live_test.sql.
