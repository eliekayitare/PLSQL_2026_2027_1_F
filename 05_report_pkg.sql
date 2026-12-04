-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition and printed reports
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100
column student_name format a22
column tuition_pkg format 999,999,999
column tuition_baseline format 999,999,999

-- specification: the public list
create or replace package report_pkg is
function tuition_for_student (p_student_id in number) return number;
function tuition_for_credits (p_credits in number) return number;
procedure student_transcript (p_student_id in number);
procedure course_report (p_department in varchar2 default null);
end report_pkg;
/

-- body: the code of the functions and the reports
create or replace package body report_pkg is

-- ===========================================
-- tuition_for_credits
-- Purpose : tuition for a number of credits
-- Parameter: p_credits, the number of credits
-- Rule    : R10, the rate comes from reg_constants_pkg
-- ===========================================
function tuition_for_credits (p_credits in number) return number is
begin
return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
end tuition_for_credits;

-- ===========================================
-- tuition_for_student
-- Purpose : tuition of a student, counted over the Active enrollments
-- Parameter: p_student_id, the student id
-- Rule    : R10, it calls tuition_for_credits
-- ===========================================
function tuition_for_student (p_student_id in number) return number is
v_credits number;
begin
select sum(c.credits)
into v_credits
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = p_student_id
and e.status = reg_constants_pkg.c_enrollment_active;

return tuition_for_credits(v_credits);
end tuition_for_student;

-- ===========================================
-- student_transcript
-- Purpose : prints one line per course of the student, then the gpa,
--           the total credits and the tuition
-- Parameter: p_student_id, the student id
-- ===========================================
procedure student_transcript (p_student_id in number) is
v_gpa students.gpa%type;
v_credits number := 0;
v_score_text varchar2(12);
v_grade varchar2(2);
begin
select gpa
into v_gpa
from students
where student_id = p_student_id;

dbms_output.put_line('===== Transcript: ' || reg_util_pkg.student_name(p_student_id) || ' =====');

for r in (select c.course_code, c.course_name, c.credits, e.score, e.status
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = p_student_id
order by c.course_code)
loop
if r.score is null then
v_score_text := 'Not graded';
v_grade := '-';
else
v_score_text := to_char(r.score);
v_grade := reg_util_pkg.letter_grade(r.score);
end if;

dbms_output.put_line(rpad(r.course_code, 8) || rpad(r.course_name, 32)
|| rpad(r.credits || ' cr', 6) || rpad(v_score_text, 12) || v_grade);

if r.status = reg_constants_pkg.c_enrollment_active then
v_credits := v_credits + r.credits;
end if;
end loop;

dbms_output.put_line('GPA: ' || to_char(v_gpa, 'FM0.00'));
dbms_output.put_line('Total credits: ' || v_credits);
dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
exception
when no_data_found then
dbms_output.put_line('Student ' || p_student_id || ' not found');
end student_transcript;

-- ===========================================
-- course_report
-- Purpose : prints every course of a department (all when null) with its
--           seats left and its grade distribution
-- Parameter: p_department, the department or null
-- ===========================================
procedure course_report (p_department in varchar2 default null) is
cursor c_courses is
select course_id, course_code, course_name, instructor
from courses
where p_department is null
or department = p_department
order by course_code;

cursor c_enr (p_course_id number) is
select score
from enrollments
where course_id = p_course_id;

v_course c_courses%rowtype;
v_graded number;
v_sum number;
v_a number;
v_b number;
v_c number;
v_d number;
v_f number;
v_avg_text varchar2(10);
v_courses number := 0;
v_tot_graded number := 0;
v_tot_sum number := 0;
begin
dbms_output.put_line('===== Course report: ' || nvl(p_department, 'All departments') || ' =====');

open c_courses;
loop
fetch c_courses into v_course;
exit when c_courses%notfound;

v_graded := 0;
v_sum := 0;
v_a := 0;
v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;

for e in c_enr(v_course.course_id) loop
if e.score is not null then
v_graded := v_graded + 1;
v_sum := v_sum + e.score;
end if;
v_a := v_a + case when reg_util_pkg.letter_grade(e.score) = 'A' then 1 else 0 end;
v_b := v_b + case when reg_util_pkg.letter_grade(e.score) = 'B' then 1 else 0 end;
v_c := v_c + case when reg_util_pkg.letter_grade(e.score) = 'C' then 1 else 0 end;
v_d := v_d + case when reg_util_pkg.letter_grade(e.score) = 'D' then 1 else 0 end;
v_f := v_f + case when reg_util_pkg.letter_grade(e.score) = 'F' then 1 else 0 end;
end loop;

if v_graded > 0 then
v_avg_text := to_char(round(v_sum / v_graded, 2));
else
v_avg_text := 'none';
end if;

dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
dbms_output.put_line('  Instructor: ' || v_course.instructor
|| ' | Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
|| ' | Graded: ' || v_graded
|| ' | Average: ' || v_avg_text);
dbms_output.put_line('  Grades -> A: ' || v_a || '  B: ' || v_b || '  C: ' || v_c
|| '  D: ' || v_d || '  F: ' || v_f);

v_courses := v_courses + 1;
v_tot_graded := v_tot_graded + v_graded;
v_tot_sum := v_tot_sum + v_sum;
end loop;
close c_courses;

if v_tot_graded > 0 then
v_avg_text := to_char(round(v_tot_sum / v_tot_graded, 2));
else
v_avg_text := 'none';
end if;

dbms_output.put_line('TOTAL ' || nvl(p_department, 'All departments') || ': ' || v_courses
|| ' courses, ' || v_tot_graded || ' graded scores, average ' || v_avg_text);
end course_report;

end report_pkg;
/

-- ===========================================
-- TEST 4.1: tuition from the package next to the plain sql baseline
-- ===========================================
-- the two columns must be equal on every row and equal to the phase 0 baseline
select s.student_id,
s.first_name || ' ' || s.last_name as student_name,
report_pkg.tuition_for_student(s.student_id) as tuition_pkg,
(select nvl(sum(c.credits), 0) * 150000
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = s.student_id
and e.status = 'Active') as tuition_baseline
from students s
where s.student_id between 1001 and 1010
order by s.student_id;

-- ===========================================
-- TEST 4.2: transcript of student 1001
-- ===========================================
begin
report_pkg.student_transcript(1001);
end;
/

-- ===========================================
-- TEST 4.3: course report for Computer Science
-- ===========================================
-- the grade counts must agree with the phase 0 grade distribution query
begin
report_pkg.course_report('Computer Science');
end;
/