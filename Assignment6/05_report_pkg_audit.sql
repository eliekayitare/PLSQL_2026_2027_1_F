-- =====================================================
-- assignment 6: guarding the registrar data
-- phase 4: audit report package
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================

set serveroutput on;
set linesize 200;

-- package specification
create or replace package report_pkg as
function tuition_for_student(p_student_id in number) return number;
function tuition_for_credits(p_credits in number) return number;
procedure student_transcript(p_student_id in number);
procedure course_report(p_department in varchar2 default null);
procedure audit_report(p_since in timestamp default trunc(systimestamp));
end report_pkg;
/
-- package body
create or replace package body report_pkg as

-- function: tuition_for_credits
-- purpose: calculate tuition based on credits
function tuition_for_credits(p_credits in number) return number is
begin
return p_credits * reg_constants_pkg.c_tuition_rate;
end tuition_for_credits;

-- function: tuition_for_student
-- purpose: calculate tuition for active enrollments
function tuition_for_student(p_student_id in number) return number is
v_credits number;
begin
select nvl(sum(c.credits), 0) 
into v_credits 
from enrollments e 
join courses c 
on e.course_id = c.course_id 
where e.student_id = p_student_id and e.status = reg_constants_pkg.c_enrollment_active;
return tuition_for_credits(v_credits);
end tuition_for_student;

-- procedure: student_transcript
-- purpose: display student academic transcript
procedure student_transcript(p_student_id in number) is
v_gpa number;
v_total_credits number := 0;
cursor c_transcript is 
select c.course_code, c.course_name, c.credits, e.score, e.grade 
from enrollments e 
join courses c 
on e.course_id = c.course_id 
where e.student_id = p_student_id 
order by c.course_code;

begin
select gpa into v_gpa 
from students 
where student_id = p_student_id;
dbms_output.put_line('===== STUDENT TRANSCRIPT =====');
dbms_output.put_line('Student: ' || reg_util_pkg.student_name(p_student_id));
dbms_output.put_line('Student ID: ' || p_student_id);
dbms_output.put_line('------------------------------');
for rec in c_transcript loop
dbms_output.put_line(rec.course_code || ' | ' || rec.course_name || ' | Credits: ' || rec.credits || ' | Score: ' || nvl(to_char(rec.score), 'Not graded') || ' | Grade: ' || nvl(rec.grade, '-'));
v_total_credits := v_total_credits + rec.credits;
end loop;
dbms_output.put_line('------------------------------');
dbms_output.put_line('GPA: ' || v_gpa);
dbms_output.put_line('Total credits: ' || v_total_credits);
dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));

exception
when no_data_found then
dbms_output.put_line('STUDENT NOT FOUND');
end student_transcript;

-- procedure: course_report
-- purpose: display course statistics and grades
procedure course_report(p_department in varchar2) is
cursor c_courses is select course_id, course_code, course_name, department, max_students from courses where p_department is null or upper(department) = upper(p_department) order by course_code;
cursor c_enrollments(p_course_id number) is select score from enrollments where course_id = p_course_id;
v_course c_courses%rowtype;
v_a number;
v_b number;
v_c number;
v_d number;
v_f number;
v_ungraded number;
v_graded number;
v_total_score number;
v_enrollments number;
v_total_courses number := 0;
v_total_enrollments number := 0;
begin
dbms_output.put_line('===== COURSE REPORT =====');
dbms_output.put_line('Department: ' || nvl(p_department, 'All departments'));

open c_courses;
loop
fetch c_courses into v_course;
exit when c_courses%notfound;
v_a := 0;
v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;
v_ungraded := 0;
v_graded := 0;
v_total_score := 0;
v_enrollments := 0;
for rec in c_enrollments(v_course.course_id) loop
v_enrollments := v_enrollments + 1;
if rec.score is null then
v_ungraded := v_ungraded + 1;
else
v_graded := v_graded + 1;
v_total_score := v_total_score + rec.score;
case reg_util_pkg.letter_grade(rec.score)
when 'A' then v_a := v_a + 1;
when 'B' then v_b := v_b + 1;
when 'C' then v_c := v_c + 1;
when 'D' then v_d := v_d + 1;
when 'F' then v_f := v_f + 1;
end case;
end if;
end loop;
dbms_output.put_line('------------------------------');
dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
dbms_output.put_line('Capacity: ' || v_course.max_students);
dbms_output.put_line('Enrollments: ' || v_enrollments);
dbms_output.put_line('Seats left: ' || reg_util_pkg.seats_left(v_course.course_id));
dbms_output.put_line('Graded students: ' || v_graded);
if v_graded > 0 then
dbms_output.put_line('Average score: ' || round(v_total_score / v_graded, 2));
else
dbms_output.put_line('Average score: Not graded');
end if;
dbms_output.put_line('Grade distribution:');
dbms_output.put_line('A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f || ' Ungraded=' || v_ungraded);
v_total_courses := v_total_courses + 1;
v_total_enrollments := v_total_enrollments + v_enrollments;
end loop;
close c_courses;
dbms_output.put_line('==============================');
dbms_output.put_line('Total courses: ' || v_total_courses);
dbms_output.put_line('Total enrollments: ' || v_total_enrollments);
end course_report;

-- =====================================================
-- procedure: audit_report
-- purpose: display enrollment audit history and action totals
-- parameter: p_since is the starting timestamp
-- rule: r7
-- =====================================================

procedure audit_report(p_since in timestamp default trunc(systimestamp)) is
cursor c_enrollments is select distinct enrollment_id from enrollment_audit where changed_at >= p_since order by enrollment_id;
cursor c_history(p_enrollment_id number) is select a.action, a.old_status, a.new_status, a.old_score, a.new_score, a.old_grade, a.new_grade, a.changed_by, a.changed_at, s.first_name || ' ' || s.last_name as student_name, c.course_code from enrollment_audit a left join students s on a.student_id = s.student_id left join courses c on a.course_id = c.course_id where a.enrollment_id = p_enrollment_id and a.changed_at >= p_since order by a.changed_at, a.audit_id;
v_enrollment c_enrollments%rowtype;
v_insert number := 0;
v_update number := 0;
v_delete number := 0;
begin
dbms_output.put_line('===== ENROLLMENT AUDIT REPORT =====');
dbms_output.put_line('Since: ' || to_char(p_since, 'YYYY-MM-DD HH24:MI:SS'));
open c_enrollments;
loop
fetch c_enrollments into v_enrollment;
exit when c_enrollments%notfound;
dbms_output.put_line('------------------------------');
dbms_output.put_line('Enrollment ID: ' || v_enrollment.enrollment_id);
for rec in c_history(v_enrollment.enrollment_id) loop
dbms_output.put_line('Student: ' || nvl(rec.student_name, 'Unknown'));
dbms_output.put_line('Course: ' || nvl(rec.course_code, 'Unknown'));
dbms_output.put_line('Action: ' || rec.action);
dbms_output.put_line('Status: ' || nvl(rec.old_status, '-') || ' -> ' || nvl(rec.new_status, '-'));
dbms_output.put_line('Score: ' || nvl(to_char(rec.old_score), '-') || ' -> ' || nvl(to_char(rec.new_score), '-'));
dbms_output.put_line('Grade: ' || nvl(rec.old_grade, '-') || ' -> ' || nvl(rec.new_grade, '-'));
dbms_output.put_line('Changed by: ' || rec.changed_by);
dbms_output.put_line('Changed at: ' || to_char(rec.changed_at, 'YYYY-MM-DD HH24:MI:SS'));
v_insert := v_insert + case when rec.action = 'I' then 1 else 0 end;
v_update := v_update + case when rec.action = 'U' then 1 else 0 end;
v_delete := v_delete + case when rec.action = 'D' then 1 else 0 end;
end loop;
end loop;
close c_enrollments;
dbms_output.put_line('==============================');
dbms_output.put_line('Total inserts: ' || v_insert);
dbms_output.put_line('Total updates: ' || v_update);
dbms_output.put_line('Total deletes: ' || v_delete);
dbms_output.put_line('Total audit records: ' || (v_insert + v_update + v_delete));
end audit_report;
end report_pkg;
/
-- verifying package compilation
select object_name, object_type, status 
from user_objects 
where object_name = 'REPORT_PKG' 
order by object_type;
-- verify all five public routines
select procedure_name 
from user_procedures 
where object_name = 'REPORT_PKG' and procedure_name is not null order by procedure_name;
-- test audit report
begin
report_pkg.audit_report;
end;
/