-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 4: report_pkg (reports and tuition)
-- Student: Nyange Arnold | ID: 23094
-- File   : 05_report_pkg.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 100

column full_name format a25
column tuition format 999999999

-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition and academic reports (R3, R6, R10)
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace package report_pkg is

   -- -------------------------------------------
   -- PURPOSE : tuition amount for a number of credits (R10)
   -- PARAMS  : p_credits IN NUMBER
   -- RULES   : R10, uses reg_constants_pkg.c_tuition_per_credit
   -- -------------------------------------------
   function tuition_for_credits(p_credits in number) return number;

   -- -------------------------------------------
   -- PURPOSE : tuition for one student based on active enrollments
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : R10, calls tuition_for_credits
   -- -------------------------------------------
   function tuition_for_student(p_student_id in number) return number;

   -- -------------------------------------------
   -- PURPOSE : print one student's transcript
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : R6/R10, uses reg_util_pkg for formatting
   -- -------------------------------------------
   procedure student_transcript(p_student_id in number);

   -- -------------------------------------------
   -- PURPOSE : print a per-course report for a department
   -- PARAMS  : p_department IN VARCHAR2 DEFAULT NULL
   -- RULES   : R3, R6, uses reg_util_pkg.letter_grade and seats_left
   -- -------------------------------------------
   procedure course_report(p_department in varchar2 default null);
end report_pkg;
/

-- ===========================================
-- PACKAGE BODY: report_pkg
-- ===========================================
create or replace package body report_pkg is

   -- -------------------------------------------
   -- PURPOSE : tuition amount for a number of credits (R10)
   -- PARAMS  : p_credits IN NUMBER
   -- RULES   : R10
   -- -------------------------------------------
   function tuition_for_credits(p_credits in number) return number is
   begin
      return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
   end tuition_for_credits;

   -- -------------------------------------------
   -- PURPOSE : tuition for one student based on active enrollments
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : R10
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
   -- RULES   : R6, R10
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
   -- RULES   : R3, R6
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
end report_pkg;
/

-- Proof: tuition_for_student compared with the Phase 0 baseline.
prompt ===== PHASE 4: TUITION FOR STUDENTS 1001-1010 =====
select s.student_id,
       s.first_name || ' ' || s.last_name as full_name,
       report_pkg.tuition_for_student(s.student_id) as tuition,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) as tuition_text
from students s
where s.student_id between 1001 and 1010
order by s.student_id;
