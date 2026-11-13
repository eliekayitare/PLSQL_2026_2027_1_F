-- =========================================================
-- Procedure: pr_recalculate_all_gpas
-- Purpose: Recalculates GPA for eligible active students.
-- Parameters:
--   p_min_graded IN - Minimum number of graded courses.
--   p_changed OUT - Number of GPAs changed.
--   p_unchanged OUT - Number of GPAs unchanged.
-- Rule: R7, R8.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_recalculate_all_gpas(
p_min_graded in number default 1,
p_changed out number,
p_unchanged out number
)
is
cursor c_students is
select student_id
from students
where status = 'Active';

v_graded_count number;
v_old_gpa number;
v_new_gpa number;
begin
p_changed := 0;
p_unchanged := 0;
for student_rec in c_students loop
select count(*)
into v_graded_count
from enrollments
where student_id = student_rec.student_id and score is not null;
if v_graded_count >= p_min_graded then
pr_recalculate_gpa(student_rec.student_id, v_old_gpa, v_new_gpa);
if nvl(v_old_gpa, -1) <> nvl(v_new_gpa, -1) then p_changed := p_changed + 1;
else
p_unchanged := p_unchanged + 1;
end if;
end if;
end loop;
end pr_recalculate_all_gpas;
/



-- =========================================================
-- Procedure: pr_course_report
-- Purpose: Displays course enrollment and grade reports.
-- Parameters:
--   p_department IN - Department name (optional).
-- Rule: R6, R7.
-- Uses explicit outer cursor and parameterized inner cursor.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_course_report(p_department in varchar2 default null)is
cursor c_courses is
select course_id, course_code, course_name, instructor, department
from courses
where p_department is null
or department = p_department
order by course_code;

cursor c_enrollments(p_course_id number) is
select student_id, score, grade
from enrollments
where course_id = p_course_id;

v_course_id courses.course_id%type;
v_course_code courses.course_code%type;
v_course_name courses.course_name%type;
v_instructor courses.instructor%type;
v_department courses.department%type;

v_student_id enrollments.student_id%type;
v_score enrollments.score%type;
v_grade enrollments.grade%type;

v_seats_left number;
v_graded_count number;
v_total_score number;
v_average_score number;

v_a_count number;
v_b_count number;
v_c_count number;
v_d_count number;
v_f_count number;

v_total_courses number := 0;
v_total_enrollments number := 0;
begin
dbms_output.put_line('======================================');
dbms_output.put_line('          COURSE REPORT');
dbms_output.put_line('======================================');

if p_department is not null then
dbms_output.put_line('Department: ' || p_department);
else
dbms_output.put_line('Department: ALL');
end if;

open c_courses;
loop
fetch c_courses into
v_course_id, v_course_code, v_course_name,
v_instructor, v_department;
exit when c_courses%notfound;

v_total_courses := v_total_courses + 1;
v_seats_left := fn_seats_left(v_course_id);

v_graded_count := 0;
v_total_score := 0;

v_a_count := 0;
v_b_count := 0;
v_c_count := 0;
v_d_count := 0;
v_f_count := 0;
dbms_output.put_line('--------------------------------------');
dbms_output.put_line('Course: ' || v_course_code || ' - ' || v_course_name);
dbms_output.put_line('Instructor: ' || v_instructor);
dbms_output.put_line('Seats Left: ' || v_seats_left);
open c_enrollments(v_course_id);
loop
fetch c_enrollments into v_student_id, v_score, v_grade;
exit when c_enrollments%notfound;
v_total_enrollments := v_total_enrollments + 1;

if v_score is not null then
v_graded_count := v_graded_count + 1;
v_total_score := v_total_score + v_score;
case v_grade
when 'A' then v_a_count := v_a_count + 1;
when 'B' then v_b_count := v_b_count + 1;
when 'C' then v_c_count := v_c_count + 1;
when 'D' then v_d_count := v_d_count + 1;
when 'F' then v_f_count := v_f_count + 1;
else null;
end case;
end if;
end loop;
close c_enrollments;

if v_graded_count > 0 then
v_average_score := round(v_total_score / v_graded_count, 2);
else v_average_score := null;
end if;
dbms_output.put_line('Graded Students: ' || v_graded_count);
dbms_output.put_line('Average Score: ' || nvl(to_char(v_average_score), 'N/A'));
dbms_output.put_line('Grade Distribution: A=' || v_a_count || ', B=' || v_b_count ||
', C=' || v_c_count ||
', D=' || v_d_count ||
', F=' || v_f_count
);
end loop;
close c_courses;
dbms_output.put_line('======================================');
dbms_output.put_line('TOTAL COURSES: ' || v_total_courses);
dbms_output.put_line('TOTAL ENROLLMENTS: ' || v_total_enrollments);
dbms_output.put_line('======================================');
end pr_course_report;
/



-- =========================================================
-- ADDITIONAL PHASE 3 TESTS
-- =========================================================

set serveroutput on;

declare
v_changed number;
v_unchanged number;
begin
dbms_output.put_line('===== GPA RECALCULATION: DEFAULT =====');
pr_recalculate_all_gpas(
p_changed => v_changed,
p_unchanged => v_unchanged
);
dbms_output.put_line('Changed: ' || v_changed);
dbms_output.put_line('Unchanged: ' || v_unchanged);

dbms_output.put_line('===== GPA RECALCULATION: MINIMUM 3 =====');
pr_recalculate_all_gpas(
p_min_graded => 3,
p_changed => v_changed,
p_unchanged => v_unchanged
);

dbms_output.put_line('Changed: ' || v_changed);
dbms_output.put_line('Unchanged: ' || v_unchanged);

dbms_output.put_line('===== COMPUTER SCIENCE REPORT =====');
pr_course_report('Computer Science');

dbms_output.put_line('===== ENGLISH COURSE REPORT =====');
pr_course_report(p_department => 'English');
dbms_output.put_line('===== ALL COURSES REPORT =====');
pr_course_report;
end;
/

rollback;


