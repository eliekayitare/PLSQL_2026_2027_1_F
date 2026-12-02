-- =====================================================================
-- assignment 5 - registrar module 2.0
-- script  : 05_report_pkg.sql                    (phase 4)
-- =====================================================================

-- ===========================================
-- package : report_pkg
-- purpose : tuition (r10), student transcript and course report
-- public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace package report_pkg is

function  tuition_for_credits (p_credits    in number) return number;

function  tuition_for_student (p_student_id in number) return number;

procedure student_transcript  (p_student_id in number);

procedure course_report       (p_department in varchar2 default null);

end report_pkg;
/

create or replace package body report_pkg is

-- -------------------------------------------
-- tuition_for_credits : credits * rate (r10)
-- -------------------------------------------
function tuition_for_credits (p_credits in number) return number is
begin
return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
end tuition_for_credits;

-- -------------------------------------------
-- tuition_for_student : credits of active enrollments -> tuition (r10)
-- -------------------------------------------
function tuition_for_student (p_student_id in number) return number is
v_credits number;
begin
select nvl(sum(c.credits), 0)
into v_credits
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = p_student_id
and e.status     = reg_constants_pkg.c_status_active;

return tuition_for_credits(v_credits);
end tuition_for_student;

-- -------------------------------------------
-- student_transcript : one line per course, then gpa, credits, tuition
-- uses a cursor for loop
-- -------------------------------------------
procedure student_transcript (p_student_id in number) is
v_gpa     students.gpa%type;
v_credits number := 0;
v_found   boolean := false;
begin
begin
select gpa into v_gpa from students where student_id = p_student_id;
exception
when no_data_found then
dbms_output.put_line('Student ' || p_student_id || ' not found.');
return;
end;

dbms_output.put_line('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
|| ' (' || p_student_id || ')');
dbms_output.put_line(rpad('Code', 8) || rpad('Course', 35) || rpad('Cr', 4)
|| rpad('Score', 12) || 'Grade');
dbms_output.put_line(rpad('-', 65, '-'));

for r in (select c.course_code, c.course_name, c.credits,
e.score, e.status
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = p_student_id
order by c.course_code)
loop
v_found := true;
dbms_output.put_line(rpad(r.course_code, 8)
|| rpad(substr(r.course_name, 1, 34), 35)
|| rpad(to_char(r.credits), 4)
|| rpad(nvl(to_char(r.score), 'Not graded'), 12)
|| nvl(reg_util_pkg.letter_grade(r.score), '-'));
if r.status = reg_constants_pkg.c_status_active then
v_credits := v_credits + nvl(r.credits, 0);
end if;
end loop;

if not v_found then
dbms_output.put_line('(no enrollments)');
end if;

dbms_output.put_line(rpad('-', 65, '-'));
dbms_output.put_line('GPA           : ' || nvl(to_char(v_gpa, 'FM0.00'), 'n/a'));
dbms_output.put_line('Total credits : ' || v_credits || ' (Active enrollments)');
dbms_output.put_line('Tuition       : '
|| reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
end student_transcript;

-- -------------------------------------------
-- course_report : explicit outer cursor (open/fetch/close) over courses,
--                 inner parameterised cursor over each course's enrollments
-- -------------------------------------------
procedure course_report (p_department in varchar2 default null) is

cursor c_courses is
select course_id, course_code, course_name, department
from courses
where p_department is null
or upper(department) = upper(trim(p_department))
order by department, course_code;

cursor c_enr (p_course_id courses.course_id%type) is
select score
from enrollments
where course_id = p_course_id;

r_course   c_courses%rowtype;
v_a        pls_integer;
v_b        pls_integer;
v_c        pls_integer;
v_d        pls_integer;
v_f        pls_integer;
v_ungraded pls_integer;
v_sum      number;
v_courses  pls_integer := 0;
v_tot_enr  pls_integer := 0;
v_tot_grd  pls_integer := 0;
begin
dbms_output.put_line('COURSE REPORT - ' || nvl(p_department, 'All departments'));
dbms_output.put_line(rpad('=', 70, '='));

open c_courses;
loop
fetch c_courses into r_course;
exit when c_courses%notfound;

v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
v_ungraded := 0; v_sum := 0;

for r_enr in c_enr(r_course.course_id) loop
case reg_util_pkg.letter_grade(r_enr.score)
when reg_constants_pkg.c_grade_a then v_a := v_a + 1;
when reg_constants_pkg.c_grade_b then v_b := v_b + 1;
when reg_constants_pkg.c_grade_c then v_c := v_c + 1;
when reg_constants_pkg.c_grade_d then v_d := v_d + 1;
when reg_constants_pkg.c_grade_f then v_f := v_f + 1;
else v_ungraded := v_ungraded + 1;      -- null score
end case;
v_sum := v_sum + nvl(r_enr.score, 0);
end loop;

dbms_output.put_line(r_course.course_code || ' - ' || r_course.course_name
|| ' [' || r_course.department || ']');
dbms_output.put_line('   Seats left : ' || reg_util_pkg.seats_left(r_course.course_id)
|| ' | Graded: ' || (v_a + v_b + v_c + v_d + v_f)
|| ' | Ungraded: ' || v_ungraded
|| ' | Avg score: '
|| case when (v_a + v_b + v_c + v_d + v_f) > 0
then to_char(round(v_sum / (v_a + v_b + v_c + v_d + v_f), 2))
else 'n/a' end);
dbms_output.put_line('   A=' || v_a || ' B=' || v_b || ' C=' || v_c
|| ' D=' || v_d || ' F=' || v_f);

v_courses := v_courses + 1;
v_tot_enr := v_tot_enr + v_a + v_b + v_c + v_d + v_f + v_ungraded;
v_tot_grd := v_tot_grd + v_a + v_b + v_c + v_d + v_f;
end loop;
close c_courses;

dbms_output.put_line(rpad('=', 70, '='));
dbms_output.put_line('TOTAL ' || nvl(p_department, 'all departments') || ': '
|| v_courses || ' courses, ' || v_tot_enr
|| ' enrollments, ' || v_tot_grd || ' graded');
exception
when others then
if c_courses%isopen then
close c_courses;
end if;
raise;
end course_report;

end report_pkg;
/

-- ---------------------------------------------------------------------
-- tests
-- ---------------------------------------------------------------------
set serveroutput on

-- tuition from the package (compare with the phase 0 tuition baseline)
select s.student_id,
reg_util_pkg.student_name(s.student_id)                     as full_name,
report_pkg.tuition_for_student(s.student_id)                as tuition,
reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) as tuition_text
from students s
where s.student_id between 1001 and 1010
order by s.student_id;

begin
report_pkg.student_transcript(1001);
dbms_output.put_line('');
report_pkg.course_report('Computer Science');   -- must match phase 0 grade distribution
end;
/