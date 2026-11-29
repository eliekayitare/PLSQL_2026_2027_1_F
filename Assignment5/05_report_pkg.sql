-- =====================================================
-- Package : report_pkg
-- Purpose : manage tuition, transcripts and course reports
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Rules   : R3, R6, R9, R10
-- Author  : Muyango Hirwa Herve | ID: 29276
-- Dependencies: reg_constants_pkg, reg_util_pkg
-- =====================================================

create or replace package report_pkg as
function tuition_for_student(p_student_id in number)
return number;
function tuition_for_credits(p_credits in number)
return number;
procedure student_transcript(p_student_id in number);
procedure course_report(p_department in varchar2 default null);
end report_pkg;
/


create or replace package body report_pkg as

-- =====================================================
-- Function: tuition_for_credits
-- Purpose: calculate tuition based on credits
-- Parameters: p_credits in
-- Rule: R10
-- =====================================================

function tuition_for_credits(p_credits in number)
return number
is
begin
return p_credits * reg_constants_pkg.c_tuition_rate;
end tuition_for_credits;


-- =====================================================
-- Function: tuition_for_student
-- Purpose: calculate tuition for active enrollments
-- Parameters: p_student_id in
-- Rule: R10
-- =====================================================

function tuition_for_student(p_student_id in number)
return number
is
v_credits number;
begin

select nvl(sum(c.credits), 0) into v_credits
from enrollments e
join courses c on e.course_id = c.course_id
where e.student_id = p_student_id
and e.status = reg_constants_pkg.c_enrollment_active;

return tuition_for_credits(v_credits);

end tuition_for_student;


-- =====================================================
-- Procedure: student_transcript
-- Purpose: display student academic transcript
-- Parameters: p_student_id in
-- Rules: R6, R9, R10
-- =====================================================

procedure student_transcript(p_student_id in number)
is
v_gpa number;
v_total_credits number := 0;

cursor c_transcript is
select c.course_code, c.course_name, c.credits,
e.score, e.grade
from enrollments e
join courses c on e.course_id = c.course_id
where e.student_id = p_student_id
order by c.course_code;

begin

select gpa into v_gpa from students
where student_id = p_student_id;

dbms_output.put_line('===== STUDENT TRANSCRIPT =====');
dbms_output.put_line('Student: ' ||
reg_util_pkg.student_name(p_student_id));
dbms_output.put_line('Student ID: ' || p_student_id);
dbms_output.put_line('------------------------------');

for rec in c_transcript loop

dbms_output.put_line(
rec.course_code || ' | ' ||
rec.course_name || ' | Credits: ' ||
rec.credits || ' | Score: ' ||
nvl(to_char(rec.score), 'Not graded') ||
' | Grade: ' || nvl(rec.grade, '-'));

v_total_credits := v_total_credits + rec.credits;

end loop;

dbms_output.put_line('------------------------------');
dbms_output.put_line('GPA: ' || v_gpa);
dbms_output.put_line('Total credits: ' || v_total_credits);
dbms_output.put_line('Tuition: ' ||
reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));

exception
when no_data_found then
dbms_output.put_line('STUDENT NOT FOUND');

end student_transcript;


-- =====================================================
-- Procedure: course_report
-- Purpose: display course statistics and grades
-- Parameters: p_department in (optional)
-- Rules: R3, R6, R9
-- =====================================================

procedure course_report(p_department in varchar2)
is

cursor c_courses is
select course_id, course_code, course_name,
department, max_students
from courses
where p_department is null
or upper(department) = upper(p_department)
order by course_code;

cursor c_enrollments(p_course_id number) is
select score from enrollments
where course_id = p_course_id;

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
dbms_output.put_line('Department: ' ||
nvl(p_department, 'All departments'));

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
dbms_output.put_line(v_course.course_code ||
' - ' || v_course.course_name);

dbms_output.put_line('Capacity: ' || v_course.max_students);
dbms_output.put_line('Enrollments: ' || v_enrollments);
dbms_output.put_line('Seats left: ' ||
reg_util_pkg.seats_left(v_course.course_id));

dbms_output.put_line('Graded students: ' || v_graded);

if v_graded > 0 then
dbms_output.put_line('Average score: ' ||
round(v_total_score / v_graded, 2));
else
dbms_output.put_line('Average score: Not graded');
end if;

dbms_output.put_line('Grade distribution:');
dbms_output.put_line(
'A=' || v_a ||
' B=' || v_b ||
' C=' || v_c ||
' D=' || v_d ||
' F=' || v_f ||
' Ungraded=' || v_ungraded);

v_total_courses := v_total_courses + 1;
v_total_enrollments := v_total_enrollments + v_enrollments;

end loop;

close c_courses;

dbms_output.put_line('==============================');
dbms_output.put_line('Total courses: ' || v_total_courses);
dbms_output.put_line('Total enrollments: ' ||
v_total_enrollments);

end course_report;

end report_pkg;
/


-- =====================================================
-- COMPILATION VERIFICATION
-- =====================================================

show errors package report_pkg;
show errors package body report_pkg;

select object_name, object_type, status from user_objects
where object_name = 'REPORT_PKG';


-- =====================================================
-- PHASE 4 TESTS
-- =====================================================

set serveroutput on;

-- Test 1: Tuition for 10 students
select student_id,
reg_util_pkg.student_name(student_id) as student_name,
report_pkg.tuition_for_student(student_id) as tuition,
reg_util_pkg.format_rwf(
report_pkg.tuition_for_student(student_id)) as formatted_tuition
from students
where student_id between 1001 and 1010
order by student_id;

-- Test 2: Tuition for 3 credits
select report_pkg.tuition_for_credits(3) as tuition
from dual;

-- Test 3: Student transcript
begin
report_pkg.student_transcript(1001);
end;
/

-- Test 4: Computer Science report
begin
report_pkg.course_report('Computer Science');
end;
/

-- Test 5: All departments using default parameter
begin
report_pkg.course_report;
end;
/