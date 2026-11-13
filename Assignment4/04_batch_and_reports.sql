-- Phase 3:Batch and Reports
-- Name: Carmel Niyokwizigirwa | ID: 29559
-- ------------------------------------------------
set serveroutput on;
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates GPAs of all Active students with enough graded courses
-- Params : p_min_graded in number default 1 .
-- p_changed out number (GPAs that changed)
-- p_unchanged  out number (GPAs that stayed the same)
-- Rules : R7, R8, R9 (via pr_recalculate_gpa)
-- Author : Carmel Niyokwizigirwa | ID:29559
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas(p_min_graded in number default 1,
p_changed out number,p_unchanged out number)is
  v_graded number;
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
begin
  p_changed:= 0;
  p_unchanged:= 0;
  for r in (select student_id from students where status = 'Active') loop
    select COUNT(score) into v_graded from enrollments where student_id = r.student_id;
    if v_graded >= p_min_graded then
      pr_recalculate_gpa(r.student_id, v_old, v_new);
      if NVL(v_old, -1) <> NVL(v_new, -1) then
        p_changed:= p_changed + 1;
      else
        p_unchanged:= p_unchanged + 1;
      end if;
    end if;
  end loop;
end;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints per-course statistics and a department total
-- Params : p_department IN VARCHAR2 DEFAULT NULL (NULL = all departments)
-- Rules : R3 (fn_seats_left), R6 (fn_letter_grade)
-- Author : Carmel Niyokwizigirwa | ID:29559
-- ===========================================
create or replace procedure pr_course_report(p_department in varchar2 default null) is
 cursor c_courses is
 select course_id,course_code,course_name,instructor,department
  from courses where p_department is null or department = p_department
  order by department, course_code;
  cursor c_enrollments (p_course_id courses.course_id%type) is
  select score,grade from enrollments where course_id = p_course_id;
v_course c_courses%rowtype;
    v_seats_remaining number;
    v_graded_count number;
    v_sum_score number(10, 2);
    v_avg_score number(5, 2);
    v_cnt_a number;
    v_cnt_b number;
    v_cnt_c number;
    v_cnt_d number;
    v_cnt_f number;
    v_dept_courses number:= 0;
    v_dept_graded number:= 0;
    v_dept_sum number(10,2):= 0;
    v_dept_a number:= 0;
    v_dept_b number:= 0;
    v_dept_c number:= 0;
    v_dept_d number:= 0;
    v_dept_f number:= 0;
begin
  dbms_output.put_line('-----------------------------------------------------------------------------');
  dbms_output.put_line('COURSES REPORT: ' || nvl(p_department, 'ALL DEPARTMENTS'));
  dbms_output.put_line('-----------------------------------------------------------------------------');
  open c_courses;
  loop
  fetch c_courses into v_course;
  exit when c_courses%notfound;
  v_dept_courses := v_dept_courses + 1;
  v_graded_count:= 0;
  v_sum_score := 0;
  v_cnt_a:= 0;
  v_cnt_b:= 0;
  v_cnt_c:= 0;
  v_cnt_d:= 0;
  v_cnt_f:= 0;
  v_seats_remaining:= fn_seats_left(v_course.course_id);
  for r_enr in c_enrollments(v_course.course_id) loop
  if r_enr.score is not null then
  v_graded_count:= v_graded_count + 1;
  v_sum_score:= v_sum_score + r_enr.score;
   case nvl(r_enr.grade, fn_letter_grade(r_enr.score))
    when 'A' then v_cnt_a:= v_cnt_a + 1;
    when 'B' then v_cnt_b:= v_cnt_b + 1;
    when 'C' then v_cnt_c:= v_cnt_c + 1;
    when 'D' then v_cnt_d:= v_cnt_d + 1;
    when 'F' then v_cnt_f:= v_cnt_f + 1;
    else null;
    end case;
   end if;
   end loop;
   if v_graded_count > 0 then
   v_avg_score:= round(v_sum_score / v_graded_count, 2);
  else
  v_avg_score:= null;
  end if;
  v_dept_graded:= v_dept_graded + v_graded_count;
  v_dept_sum:= v_dept_sum + v_sum_score;
 v_dept_a:= v_dept_a + v_cnt_a;
  v_dept_b:= v_dept_b + v_cnt_b;
  v_dept_c:= v_dept_c + v_cnt_c;
  v_dept_d:= v_dept_d + v_cnt_d;
  v_dept_f:= v_dept_f + v_cnt_f;
 dbms_output.put_line(rpad(v_course.course_code, 9) || ' | '||rpad(substr(v_course.course_name, 1, 24), 24) || ' | ' ||
  rpad(substr(v_course.instructor, 1, 14), 14) || ' | ' ||'Seats Left: ' || lpad(to_char(v_seats_remaining), 2) || ' | ' ||
'Graded: ' || lpad(to_char(v_graded_count), 2) || ' | ' ||'Avg: ' || lpad(nvl(to_char(v_avg_score, 'FM990.00'), 'N/A'), 6) || ' | ' ||
'Grades: ' || v_cnt_a || 'A ' || v_cnt_b || 'B ' || v_cnt_c || 'C ' || v_cnt_d || 'D ' || v_cnt_f || 'F');
  end loop;
  close c_courses;
  dbms_output.put_line('----------------------------------------------------');
  if v_dept_courses > 0 then
  dbms_output.put_line(
 'TOTAL: ' || v_dept_courses || ' Courses | Graded Enrollments: ' || v_dept_graded || ' | Overall Avg: ' || 
  case
  when v_dept_graded > 0 then to_char(round(v_dept_sum / v_dept_graded, 2), 'FM990.00')
  else 'N/A'end ||' | Distribution: ' || v_dept_a || 'A ' || v_dept_b || 'B ' || v_dept_c || 'C ' || v_dept_d || 'D ' || v_dept_f || 'F');
    else
    dbms_output.put_line('No courses found.');
    end if;
    dbms_output.put_line('-------------------------------------------------------' || chr(10));
exception
    when others then
    if c_courses%isopen then
    close c_courses;
    end if;
    raise;
end pr_course_report;
/

-- Tasting example:for all departments:
-- Name: Carmel Niyokwizigirwa | ID: 29559
-- ==========================================
-- Task 3.1: pr_recalculate_all_gpas 
set serveroutput on;
declare
  v_changed number;
  v_unchanged number;
begin
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);  -- default p_min_graded
  dbms_output.put_line('Default: changed=' || v_changed || ' unchanged=' || v_unchanged);
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  dbms_output.put_line('Named (3): changed=' || v_changed || ' unchanged=' || v_unchanged);
  rollback;
end;
/

-- Task 3.2: pr_course_report
-- Name: Carmel Niyokwizigirwa | ID: 29559
-- ==========================================
set serveroutput on;
begin
  pr_course_report('Computer Science');          
  pr_course_report(p_department => 'English');   
  pr_course_report;
  rollback;                              
end;
/

