/* NAME: SEZERANO PACIFIC
   ID: 29732
   PL/SQL ASSIGMENT 4
   */
   -- PHASE 3: batch_and_reports
   
   set serveroutput on;
   set verify off;
    -- procedure to calculate gpa for multiple students outomatically
 --pr_recalculate_all_gpas

create or replace procedure pr_recalculate_all_gpas (p_min_graded in number default 1, p_changed out number, p_unchanged out number) is
 v_old_gpa number;
 v_new_gpa number;
 v_graded_count number;
 
 begin 
 p_changed := 0;
 p_unchanged := 0;
 
 for student in (select student_id from students where status ='Active') loop
 -- count the student
 select count(*) into v_graded_count from enrollments where student_id = student.student_id and score is not null;
 if v_graded_count >= p_min_graded then 
 pr_recalculate_gpa (student.student_id, v_old_gpa, v_new_gpa);
 
 if nvl(v_old_gpa, 0) <> nvl (v_new_gpa, 0) then 
 p_changed := p_changed + 1;
 else 
 p_unchanged := p_unchanged + 1;
 end if;
 end if;
 end loop;
 end;
 /
 
 -- test
 declare
 v_change number;
 v_unchange number;
 
 begin 
 pr_recalculate_all_gpas (p_changed => v_change, p_unchanged => v_unchange);
 dbms_output.put_line ('student changed: '||v_change);
dbms_output.put_line ('student unchanged: '||v_unchange);
end;
/

-- procedure to dislay a report for courses, including enrollment numbers, available seat, average score and grade distribution.
-- pr_course_report

create or replace procedure pr_courses_report(p_department in varchar2 default null) is
-- explicit cursor for courses

cursor c_courses is 
select course_id, course_code, course_name, instructor, department, max_students from courses
where p_department is null or upper(department) = upper(p_department) order by course_code;

-- variable for course information

v_course_id courses.course_id%type;
v_course_code courses.course_code%type;
v_course_name courses.course_name%type;
v_instructor courses.instructor%type;
v_department_name courses.department%type;
v_max_student courses.max_students%type;

-- parameterized cursor for enrollment

cursor c_enrollment (p_id number) is
select score, grade from enrollments where course_id = p_id and status = 'Active';

v_graded_count number;
v_average number;
v_grade_a number;
v_grade_b number;
v_grade_c number;
v_grade_d number;
v_grade_f number;
v_seats number;

begin 
open c_courses;

loop fetch c_courses into v_course_id, v_course_code, v_course_name, v_instructor, v_department_name, v_max_student;
exit when c_courses%notfound;

v_graded_count:=0;
v_grade_a := 0;
v_grade_b:= 0;        
v_grade_c:= 0;
v_grade_d:= 0;
v_grade_f:= 0;
-- read enrollments for this course
 for e in c_enrollment (v_course_id) loop
 if e.score is not null then 
 v_graded_count := v_graded_count+1;
 v_average := v_average + e.score;
 
 case  e.grade
 when 'A' then v_grade_a := v_grade_a +1;
 when 'B' then v_grade_b:= v_grade_b + 1;
 when 'C' then v_grade_c := v_grade_c +1;
 when 'D' then v_grade_d := v_grade_d +1;
 when 'F' then v_grade_f := v_grade_f +1;
 
 end case;
 end if;
 end loop;
 if v_graded_count > 0 then
 v_average := round (v_average / v_graded_count, 2);
 
 else 
 v_average := null;
 end if;
 v_seats := fn_seats_left (v_course_id);
 dbms_output.put_line ('-------------------------');
 dbms_output.put_line ('courses: '|| v_course_code || '  ' || v_course_name);
 dbms_output.put_line ('instructor:  '|| v_instructor);
 dbms_output.put_line ('department:  '|| v_department_name);
 dbms_output.put_line ('maxmum student:  '|| v_max_student);
 dbms_output.put_line ('seats left:  '|| v_seats);
 dbms_output.put_line ('graded student:  '|| v_graded_count);
 dbms_output.put_line ('average score:  '|| nvl(to_char(v_average),'n/a'));
 dbms_output.put_line ('A: ' ||v_grade_a || 'B: ' ||v_grade_b ||'C: ' ||v_grade_c ||'D: '||v_grade_d ||'F: '||v_grade_f);
 
 end loop;
 close c_courses;
 end;
 /
 
 --test 


begin
pr_courses_report('Computer Science');
end;
/