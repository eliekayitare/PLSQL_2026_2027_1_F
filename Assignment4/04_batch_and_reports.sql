-- =====================================================================
-- ASSIGNMENT 4 - REGISTRAR MODULE
-- Phase 3: Batch Processing and Reports with Cursors
-- Student: Nyange Arnold | ID: 23094
-- File   : 04_batch_and_reports.sql
-- =====================================================================

set serveroutput on
set define off

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student with at least
--           p_min_graded graded courses and counts changed vs unchanged
-- Params  : p_min_graded IN NUMBER DEFAULT 1 (minimum graded courses)
--           p_changed    OUT NUMBER (students whose GPA changed)
--           p_unchanged  OUT NUMBER (students whose GPA stayed the same)
-- Returns : none
-- Rules   : R7, R8
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_recalculate_all_gpas (
   p_min_graded in number default 1,
   p_changed    out number,
   p_unchanged  out number)
is
   v_graded number;
   v_old    number;
   v_new    number;
begin
   p_changed   := 0;
   p_unchanged := 0;

   for rec in (select student_id
                 from students
                where status = 'Active') loop
      select count(*)
        into v_graded
        from enrollments
       where student_id = rec.student_id
         and score is not null;

      if v_graded >= p_min_graded then
         pr_recalculate_gpa(rec.student_id, v_old, v_new);

         if v_new <> v_old then
            p_changed := p_changed + 1;
         else
            p_unchanged := p_unchanged + 1;
         end if;
      end if;
   end loop;
end;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a per-course performance report for a department
-- Params  : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Returns : none
-- Rules   : R3 (seats left via fn_seats_left), R6 (grade distribution)
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_course_report (
   p_department in varchar2 default null)
is
   cursor c_courses is
      select course_id, course_code, course_name, instructor
        from courses
       where p_department is null
          or department = p_department
       order by course_code;

   cursor c_enroll (p_course_id courses.course_id%type) is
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
   v_courses    number := 0;
   v_tot_graded number := 0;
   v_tot_sum    number := 0;
begin
   open c_courses;

   loop
      fetch c_courses into v_course;
      exit when c_courses%notfound;

      v_courses := v_courses + 1;
      v_graded  := 0;
      v_sum     := 0;
      v_a := 0;
      v_b := 0;
      v_c := 0;
      v_d := 0;
      v_f := 0;

      for rec in c_enroll(v_course.course_id) loop
         if rec.score is not null then
            v_graded := v_graded + 1;
            v_sum    := v_sum + rec.score;

            case
               when rec.score >= 90 then v_a := v_a + 1;
               when rec.score >= 80 then v_b := v_b + 1;
               when rec.score >= 70 then v_c := v_c + 1;
               when rec.score >= 60 then v_d := v_d + 1;
               else v_f := v_f + 1;
            end case;
         end if;
      end loop;

      v_tot_graded := v_tot_graded + v_graded;
      v_tot_sum    := v_tot_sum + v_sum;

      if v_graded > 0 then
         v_avg := round(v_sum / v_graded, 2);
      else
         v_avg := null;
      end if;

      dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
      dbms_output.put_line('  Instructor : ' || v_course.instructor);
      dbms_output.put_line('  Seats left : ' || fn_seats_left(v_course.course_id));
      dbms_output.put_line('  Graded     : ' || v_graded || ' | Average: ' || v_avg);
      dbms_output.put_line('  Grades     : A=' || v_a || ' B=' || v_b ||
                           ' C=' || v_c || ' D=' || v_d || ' F=' || v_f);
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
      dbms_output.put_line('  Overall avg : ' || round(v_tot_sum / v_tot_graded, 2));
   else
      dbms_output.put_line('  Overall avg : none');
   end if;

exception
   when others then
      if c_courses%isopen then
         close c_courses;
      end if;
      raise;
end;
/

-- ===========================================
-- TEST 1: pr_course_report with positional, named and no argument
-- (read-only, no data is changed)
-- ===========================================
prompt ===== TEST pr_course_report('Computer Science') - positional =====
begin
   pr_course_report('Computer Science');
end;
/

prompt ===== TEST pr_course_report(p_department => 'English') - named =====
begin
   pr_course_report(p_department => 'English');
end;
/

prompt ===== TEST pr_course_report - no argument (all departments) =====
begin
   pr_course_report;
end;
/

-- ===========================================
-- TEST 2: pr_recalculate_all_gpas - default and named notation
-- (rolled back after each call so the baseline data is unchanged)
-- ===========================================
prompt ===== TEST pr_recalculate_all_gpas - default p_min_graded =====
declare
   v_changed   number;
   v_unchanged number;
begin
   pr_recalculate_all_gpas(p_changed   => v_changed,
                           p_unchanged => v_unchanged);
   dbms_output.put_line('Changed  : ' || v_changed);
   dbms_output.put_line('Unchanged: ' || v_unchanged);
end;
/

rollback;

prompt ===== TEST pr_recalculate_all_gpas - p_min_graded => 3 =====
declare
   v_changed   number;
   v_unchanged number;
begin
   pr_recalculate_all_gpas(p_min_graded => 3,
                           p_changed    => v_changed,
                           p_unchanged  => v_unchanged);
   dbms_output.put_line('Changed  : ' || v_changed);
   dbms_output.put_line('Unchanged: ' || v_unchanged);
end;
/

rollback;
