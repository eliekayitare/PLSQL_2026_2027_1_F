-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 4: report_pkg with the enrollment audit report
-- Student: Nyange Arnold | ID: 23094
-- File   : 05_report_pkg_audit.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120

column full_name format a25
column tuition format 999999999

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : A5 tuition/academic reports plus the A6 audit report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace package report_pkg is

   -- -------------------------------------------
   -- PURPOSE : tuition amount for a number of credits (A5 R10)
   -- PARAMS  : p_credits IN NUMBER
   -- RULES   : A5 R10, uses reg_constants_pkg.c_tuition_per_credit
   -- -------------------------------------------
   function tuition_for_credits(p_credits in number) return number;

   -- -------------------------------------------
   -- PURPOSE : tuition for one student based on active enrollments
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : A5 R10, calls tuition_for_credits
   -- -------------------------------------------
   function tuition_for_student(p_student_id in number) return number;

   -- -------------------------------------------
   -- PURPOSE : print one student's transcript
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : A5 R6/R10, uses reg_util_pkg for formatting
   -- -------------------------------------------
   procedure student_transcript(p_student_id in number);

   -- -------------------------------------------
   -- PURPOSE : print a per-course report for a department
   -- PARAMS  : p_department IN VARCHAR2 DEFAULT NULL
   -- RULES   : A5 R3, R6
   -- -------------------------------------------
   procedure course_report(p_department in varchar2 default null);

   -- -------------------------------------------
   -- PURPOSE : print every enrollment change since a timestamp
   -- PARAMS  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
   -- RULES   : A6 R7, read-only, prints I/U/D counts at the end
   -- -------------------------------------------
   procedure audit_report(
      p_since in timestamp default trunc(systimestamp));
end report_pkg;
/

-- ===========================================
-- PACKAGE BODY: report_pkg
-- ===========================================
create or replace package body report_pkg is

   -- -------------------------------------------
   -- PURPOSE : tuition amount for a number of credits (A5 R10)
   -- PARAMS  : p_credits IN NUMBER
   -- RULES   : A5 R10
   -- -------------------------------------------
   function tuition_for_credits(p_credits in number) return number is
   begin
      return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
   end tuition_for_credits;

   -- -------------------------------------------
   -- PURPOSE : tuition for one student based on active enrollments
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : A5 R10
   -- -------------------------------------------
   function tuition_for_student(p_student_id in number) return number is
      v_credits number;
   begin
      select nvl(sum(c.credits), 0)
        into v_credits
        from enrollments e
        join courses c on c.course_id = e.course_id
       where e.student_id = p_student_id
         and e.status = reg_constants_pkg.c_status_active;

      return tuition_for_credits(v_credits);
   end tuition_for_student;

   -- -------------------------------------------
   -- PURPOSE : print one student's transcript
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : A5 R6, R10
   -- -------------------------------------------
   procedure student_transcript(p_student_id in number) is
      v_name    varchar2(101);
      v_gpa     students.gpa%type;
      v_credits number := 0;
      v_found   boolean := false;
   begin
      begin
         select first_name || ' ' || last_name, gpa
           into v_name, v_gpa
           from students
          where student_id = p_student_id;
      exception
         when no_data_found then
            dbms_output.put_line('Student not found: ' || p_student_id);
            return;
      end;

      dbms_output.put_line('===== TRANSCRIPT =====');
      dbms_output.put_line('Student : ' || v_name || ' (' || p_student_id || ')');
      dbms_output.put_line('----------------------------------------');

      for rec in (
         select c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.grade
           from enrollments e
           join courses c on c.course_id = e.course_id
          where e.student_id = p_student_id
          order by c.course_code
      ) loop
         v_found := true;
         v_credits := v_credits + nvl(rec.credits, 0);
         dbms_output.put_line(
            rec.course_code || ' - ' || rec.course_name
            || ' | credits: ' || rec.credits
            || ' | score: ' || nvl(to_char(rec.score), 'Not graded')
            || ' | grade: ' || nvl(rec.grade, 'Not graded'));
      end loop;

      if not v_found then
         dbms_output.put_line('No enrollments found.');
      end if;

      dbms_output.put_line('----------------------------------------');
      dbms_output.put_line('GPA           : ' || v_gpa);
      dbms_output.put_line('Total credits : ' || v_credits);
      dbms_output.put_line('Tuition       : '
                           || reg_util_pkg.format_rwf(
                                 tuition_for_credits(v_credits)));
   end student_transcript;

   -- -------------------------------------------
   -- PURPOSE : print a per-course report for a department
   -- PARAMS  : p_department IN VARCHAR2 DEFAULT NULL
   -- RULES   : A5 R3, R6
   -- -------------------------------------------
   procedure course_report(p_department in varchar2 default null) is
      cursor c_courses is
         select course_id, course_code, course_name, instructor
           from courses
          where p_department is null
             or department = p_department
          order by course_code;

      cursor c_enroll(p_course_id courses.course_id%type) is
         select score
           from enrollments
          where course_id = p_course_id;

      v_course     c_courses%rowtype;
      v_graded     number;
      v_sum        number;
      v_avg        number;
      v_a          number;
      v_b          number;
      v_c          number;
      v_d          number;
      v_f          number;
      v_letter     varchar2(2);
      v_courses    number := 0;
      v_tot_graded number := 0;
      v_tot_sum    number := 0;
   begin
      open c_courses;
      loop
         fetch c_courses into v_course;
         exit when c_courses%notfound;

         v_courses := v_courses + 1;
         v_graded := 0; v_sum := 0;
         v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

         for rec in c_enroll(v_course.course_id) loop
            if rec.score is not null then
               v_graded := v_graded + 1;
               v_sum := v_sum + rec.score;
               v_letter := reg_util_pkg.letter_grade(rec.score);
               case v_letter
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
         if v_graded > 0 then
            v_avg := round(v_sum / v_graded, 2);
         else
            v_avg := null;
         end if;

         dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
         dbms_output.put_line('  Instructor : ' || v_course.instructor);
         dbms_output.put_line('  Seats left : '
                              || reg_util_pkg.seats_left(v_course.course_id));
         dbms_output.put_line('  Graded     : ' || v_graded || ' | Average: ' || v_avg);
         dbms_output.put_line('  Grades     : A=' || v_a || ' B=' || v_b
                              || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f);
      end loop;
      close c_courses;

      dbms_output.put_line('----------------------------------------');
      if p_department is null then
         dbms_output.put_line('Department total (all departments)');
      else
         dbms_output.put_line('Department total: ' || p_department);
      end if;
      dbms_output.put_line('  Courses     : ' || v_courses);
      dbms_output.put_line('  Graded rows : ' || v_tot_graded);
      if v_tot_graded > 0 then
         dbms_output.put_line('  Overall avg : '
                              || round(v_tot_sum / v_tot_graded, 2));
      else
         dbms_output.put_line('  Overall avg : none');
      end if;
   exception
      when others then
         if c_courses%isopen then
            close c_courses;
         end if;
         raise;
   end course_report;

   -- -------------------------------------------
   -- PURPOSE : print every enrollment change since a timestamp
   -- PARAMS  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
   -- RULES   : A6 R7
   -- -------------------------------------------
   procedure audit_report(
      p_since in timestamp default trunc(systimestamp)) is

      cursor c_enrollments is
         select distinct a.enrollment_id, a.student_id, a.course_id
           from enrollment_audit a
          where a.changed_at >= p_since
          order by a.enrollment_id;

      cursor c_changes(p_enrollment_id number) is
         select a.action, a.old_status, a.new_status,
                a.old_score, a.new_score, a.old_grade, a.new_grade,
                a.changed_by, a.changed_at
           from enrollment_audit a
          where a.enrollment_id = p_enrollment_id
            and a.changed_at >= p_since
          order by a.changed_at, a.audit_id;

      v_enrollment    c_enrollments%rowtype;
      v_name          varchar2(101);
      v_course_code   courses.course_code%type;
      v_inserts       number := 0;
      v_updates       number := 0;
      v_deletes       number := 0;
      v_enrollments   number := 0;
   begin
      dbms_output.put_line('===== ENROLLMENT AUDIT REPORT SINCE '
                           || to_char(p_since, 'DD-MON-YYYY HH24:MI:SS')
                           || ' =====');

      open c_enrollments;
      loop
         fetch c_enrollments into v_enrollment;
         exit when c_enrollments%notfound;

         v_enrollments := v_enrollments + 1;

         begin
            select s.first_name || ' ' || s.last_name, c.course_code
              into v_name, v_course_code
              from students s
              join courses c on c.course_id = v_enrollment.course_id
             where s.student_id = v_enrollment.student_id;
         exception
            when no_data_found then
               v_name := 'Unknown student';
               v_course_code := 'Unknown course';
         end;

         dbms_output.put_line('Enrollment ' || v_enrollment.enrollment_id
                              || ' | ' || v_name
                              || ' | ' || v_course_code);

         for rec in c_changes(v_enrollment.enrollment_id) loop
            case rec.action
               when 'I' then v_inserts := v_inserts + 1;
               when 'U' then v_updates := v_updates + 1;
               when 'D' then v_deletes := v_deletes + 1;
            end case;

            dbms_output.put_line(
               '  ' || rec.action
               || ' | status: ' || nvl(rec.old_status, '-')
               || ' -> ' || nvl(rec.new_status, '-')
               || ' | score: ' || nvl(to_char(rec.old_score), '-')
               || ' -> ' || nvl(to_char(rec.new_score), '-')
               || ' | grade: ' || nvl(rec.old_grade, '-')
               || ' -> ' || nvl(rec.new_grade, '-')
               || ' | by ' || rec.changed_by
               || ' at ' || to_char(rec.changed_at, 'HH24:MI:SS'));
         end loop;
      end loop;
      close c_enrollments;

      dbms_output.put_line('----------------------------------------');
      dbms_output.put_line('Enrollments with audit rows : ' || v_enrollments);
      dbms_output.put_line('Inserts : ' || v_inserts
                           || ' | Updates : ' || v_updates
                           || ' | Deletes : ' || v_deletes);
      dbms_output.put_line('===== END OF AUDIT REPORT =====');
   exception
      when others then
         if c_enrollments%isopen then
            close c_enrollments;
         end if;
         raise;
   end audit_report;
end report_pkg;
/

prompt ===== PHASE 4: REPORT PACKAGE STATUS =====
select object_name, object_type, status
from user_objects
where object_name = 'REPORT_PKG'
order by object_type;
