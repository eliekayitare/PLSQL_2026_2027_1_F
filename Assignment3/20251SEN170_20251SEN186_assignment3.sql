set serveroutput on

-- ===========================================
-- TASK A1: sql recap - honor roll ranking
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- aggregates per student over their graded enrollments only (score is not null)
-- having filters to avg >= 85 before rank() is computed, so the rank is relative
-- to this qualifying group only, not the whole student table
select s.first_name || ' ' || s.last_name as full_name,
count(e.score) as graded_courses,
round(avg(e.score), 1) as avg_score,
max(e.score) as highest_score,
rank() over (order by avg(e.score) desc) as score_rank
from students s
join enrollments e on s.student_id = e.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name
having avg(e.score) >= 85
order by score_rank;


-- ===========================================
-- TASK A2: course fill rate (no cursors, chapter 2 approach)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- deliberately the chapter 2 approach: one select into per course_id, no cursor of any kind
-- enrolled count and fill rate are both derived with sql, never typed in
-- case labels each course, three if blocks keep one running count per label
declare
v_course_code courses.course_code%type;
v_credits courses.credits%type;
v_max_students courses.max_students%type;
v_enrolled number;
v_fill_rate number;
v_label varchar2(20);
v_low_count number := 0;
v_moderate_count number := 0;
v_high_count number := 0;
begin
for v_course_id in 101..115 loop
select course_code, credits, max_students
into v_course_code, v_credits, v_max_students
from courses
where course_id = v_course_id;

select count(*)
into v_enrolled
from enrollments
where course_id = v_course_id;

v_fill_rate := round(v_enrolled / v_max_students * 100, 1);

case
when v_fill_rate < 20 then v_label := 'Low Demand';
when v_fill_rate < 50 then v_label := 'Moderate Demand';
else v_label := 'High Demand';
end case;

if v_label = 'Low Demand' then
v_low_count := v_low_count + 1;
end if;
if v_label = 'Moderate Demand' then
v_moderate_count := v_moderate_count + 1;
end if;
if v_label = 'High Demand' then
v_high_count := v_high_count + 1;
end if;

dbms_output.put_line(v_course_code || ' | Credits: ' || v_credits || ' | Enrolled: ' || v_enrolled || ' | Fill Rate: ' || v_fill_rate || '% | ' || v_label);
end loop;

dbms_output.put_line('----------------------------------------');
dbms_output.put_line('Low Demand: ' || v_low_count);
dbms_output.put_line('Moderate Demand: ' || v_moderate_count);
dbms_output.put_line('High Demand: ' || v_high_count);
end;
/


-- ===========================================
-- TASK B1: sql%rowcount and sql%found
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- subquery finds mathematics course_ids by name, never typed in directly
-- sql%found and sql%rowcount belong to the implicit cursor behind the last dml statement,
-- so they are read immediately after the update, before anything else runs
-- ends with rollback per the ground rules, so the database stays identical for later tasks
begin
update enrollments
set status = 'Completed'
where score is not null
and course_id in (
select course_id
from courses
where department = 'Mathematics'
);

if sql%found then
dbms_output.put_line(sql%rowcount || ' enrollment(s) marked as Completed');
else
dbms_output.put_line('No enrollments updated');
end if;

rollback;
dbms_output.put_line('Changes rolled back');
-- a commit here would have made the 'Completed' status permanent for those
-- mathematics enrollments; rollback undoes the update instead so the data
-- stays exactly as the install guide set it up for every later task
end;
/


-- ===========================================
-- TASK B2: sql%notfound (run 1 of 2 - no match)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- run 1: student 1050, course 999 (course_id 999 does not exist, so no row can match)
-- sql%isopen always returns false for implicit cursors because oracle opens and closes
-- the implicit cursor automatically around each dml statement; it is never left open
-- for the session to check, unlike an explicit cursor that stays open until close runs
declare
v_student_id enrollments.student_id%type := 1050;
v_course_id enrollments.course_id%type := 999;
begin
delete from enrollments
where student_id = v_student_id
and course_id = v_course_id;

if sql%notfound then
dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else
dbms_output.put_line('Enrollment removed');
end if;

rollback;
end;
/


-- ===========================================
-- TASK B2: sql%notfound (run 2 of 2 - real match)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- run 2: student 1050, course 105 (a real enrollment, so the row is actually deleted)
declare
v_student_id enrollments.student_id%type := 1050;
v_course_id enrollments.course_id%type := 105;
begin
delete from enrollments
where student_id = v_student_id
and course_id = v_course_id;

if sql%notfound then
dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else
dbms_output.put_line('Enrollment removed');
end if;

rollback;
end;
/


-- ===========================================
-- TASK C1: explicit cursor with open-fetch-close
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- cursor_name%rowtype gives one record variable matching the cursor's own select list,
-- not the whole students table, so it only has the 4 columns actually selected
-- basic loop with exit when %notfound is the technique c1 requires, not a cursor for loop
-- average gpa is accumulated inside the loop and divided after, never avg()
declare
cursor c_cohort is
select student_id, first_name || ' ' || last_name as full_name, email, gpa
from students
where enrollment_date = date '2024-09-01'
order by gpa desc;
v_student c_cohort%rowtype;
v_count number := 0;
v_gpa_total number := 0;
begin
open c_cohort;
loop
fetch c_cohort into v_student;
exit when c_cohort%notfound;

v_count := v_count + 1;
v_gpa_total := v_gpa_total + v_student.gpa;

dbms_output.put_line(v_count || '. ' || v_student.full_name || ' (' || v_student.student_id || ') | ' || v_student.email || ' | gpa ' || v_student.gpa);
end loop;
close c_cohort;

dbms_output.put_line('----------------------------------------');
dbms_output.put_line('total students: ' || v_count);
dbms_output.put_line('average gpa: ' || round(v_gpa_total / v_count, 2));
end;
/


-- ===========================================
-- TASK C2: cursor attributes (%isopen, %rowcount)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- %isopen is checked before open (should be false), right after open (true),
-- and after close (false again) to show the cursor's open/closed state changing
-- %rowcount counts fetches done so far on this cursor, so it doubles as both
-- the line number and the loop-stopping condition, no separate counter needed
-- after the loop, %rowcount still equals 5 (the fetches actually done), not
-- the total number of employees in the table, because it only counts what was fetched
declare
cursor c_emp is
select first_name, last_name, salary
from employees
order by salary desc;
v_emp c_emp%rowtype;
begin
dbms_output.put_line('Before OPEN, %ISOPEN: ' || case when c_emp%isopen then 'TRUE' else 'FALSE' end);

open c_emp;
dbms_output.put_line('After OPEN, %ISOPEN: ' || case when c_emp%isopen then 'TRUE' else 'FALSE' end);

loop
fetch c_emp into v_emp;
exit when c_emp%notfound;

dbms_output.put_line(c_emp%rowcount || '. ' || v_emp.first_name || ' ' || v_emp.last_name || ' - ' || v_emp.salary);

exit when c_emp%rowcount = 5;
end loop;

dbms_output.put_line('Final %ROWCOUNT: ' || c_emp%rowcount);

close c_emp;
dbms_output.put_line('After CLOSE, %ISOPEN: ' || case when c_emp%isopen then 'TRUE' else 'FALSE' end);
end;
/


-- ===========================================
-- TASK D1: course roster (parameterized cursor, cursor for loop)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- the cursor takes p_course_id as a parameter, so the same cursor definition is reused
-- for all three courses just by opening it with a different value each time
-- nvl(score, -1) in order by pushes null scores to the end without affecting the real sort
-- a cursor for loop is used here since the task does not ask for open/fetch/close
declare
cursor c_roster(p_course_id courses.course_id%type) is
select s.first_name || ' ' || s.last_name as full_name, e.score, e.grade
from enrollments e
join students s on e.student_id = s.student_id
where e.course_id = p_course_id
order by nvl(e.score, -1) desc;

v_course_name courses.course_name%type;
v_total number;
v_graded number;
v_score_sum number;
begin
for v_course_id in (select course_id from courses where course_id in (101, 103, 110) order by course_id) loop

select course_name into v_course_name
from courses where course_id = v_course_id.course_id;

dbms_output.put_line('===== ' || v_course_name || ' =====');

v_total := 0;
v_graded := 0;
v_score_sum := 0;

for v_student in c_roster(v_course_id.course_id) loop
v_total := v_total + 1;
if v_student.score is not null then
v_graded := v_graded + 1;
v_score_sum := v_score_sum + v_student.score;
dbms_output.put_line(v_student.full_name || ' | Score: ' || v_student.score || ' | Grade: ' || v_student.grade);
else
dbms_output.put_line(v_student.full_name || ' | Not graded');
end if;
end loop;

if v_total = 0 then
dbms_output.put_line('No students enrolled');
else
dbms_output.put_line('Total: ' || v_total || ' | Graded: ' || v_graded);
if v_graded > 0 then
dbms_output.put_line('Average graded score: ' || round(v_score_sum / v_graded, 1));
end if;
end if;

dbms_output.put_line(' ');
end loop;
end;
/


-- ===========================================
-- TASK D2: staff above their department average (nested cursors)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- outer cursor for loop walks every department; for each one the average salary
-- is calculated first, then passed as p_min_salary into the inner parameterized cursor
-- the inner cursor only returns employees strictly above that average, so the
-- department's own average employee never appears in its own list
declare
cursor c_above_avg(p_department departments.department_name%type, p_min_salary number) is
select first_name || ' ' || last_name as full_name, salary
from employees
where department = p_department
and salary > p_min_salary
order by salary desc;

v_avg_salary number;
v_dept_count number;
v_total_listed number := 0;
begin
for v_dept in (select department_name from departments order by department_name) loop

select count(*), nvl(avg(salary), 0)
into v_dept_count, v_avg_salary
from employees
where department = v_dept.department_name;

dbms_output.put_line('===== ' || v_dept.department_name || ' (avg salary: ' || round(v_avg_salary, 2) || ') =====');

if v_dept_count = 0 then
dbms_output.put_line('no staff in this department');
else
for v_emp in c_above_avg(v_dept.department_name, v_avg_salary) loop
dbms_output.put_line(v_emp.full_name || ' | salary: ' || v_emp.salary || ' | above avg by: ' || round(v_emp.salary - v_avg_salary, 2));
v_total_listed := v_total_listed + 1;
end loop;
end if;

dbms_output.put_line(' ');
end loop;

dbms_output.put_line('total employees listed: ' || v_total_listed);
end;
/


-- ===========================================
-- TASK E1: one cursor, three reports (run 1 of 4 - honours)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- v_cursor is a ref cursor variable, not tied to one fixed query like an explicit cursor;
-- open ... for picks which query it runs based on v_report
-- all three branches return the same 4 columns in the same order, so one shared
-- loop can fetch from any of them without knowing which query actually ran
-- any value other than the three valid ones prints a message and never opens the cursor
declare
v_cursor sys_refcursor;
v_report varchar2(20) := 'HONOURS';
v_student_id students.student_id%type;
v_full_name varchar2(101);
v_gpa students.gpa%type;
v_enrollment_date students.enrollment_date%type;
v_count number := 0;
begin
if v_report = 'HONOURS' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa < 3.0
order by gpa asc;
elsif v_report = 'NEW_INTAKE' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');
end if;

if v_report in ('HONOURS', 'PROBATION', 'NEW_INTAKE') then
dbms_output.put_line('===== ' || v_report || ' report =====');
loop
fetch v_cursor into v_student_id, v_full_name, v_gpa, v_enrollment_date;
exit when v_cursor%notfound;
v_count := v_count + 1;
dbms_output.put_line(v_count || '. ' || v_full_name || ' (' || v_student_id || ') | gpa ' || v_gpa || ' | enrolled ' || to_char(v_enrollment_date, 'dd-mon-yy'));
end loop;

dbms_output.put_line('row count: ' || v_cursor%rowcount);
close v_cursor;
end if;
end;
/


-- ===========================================
-- TASK E1: one cursor, three reports (run 2 of 4 - probation)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- same block as run 1, only v_report changes; demonstrates the same cursor variable
-- and the same fetch loop serving a completely different query
declare
v_cursor sys_refcursor;
v_report varchar2(20) := 'PROBATION';
v_student_id students.student_id%type;
v_full_name varchar2(101);
v_gpa students.gpa%type;
v_enrollment_date students.enrollment_date%type;
v_count number := 0;
begin
if v_report = 'HONOURS' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa < 3.0
order by gpa asc;
elsif v_report = 'NEW_INTAKE' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');
end if;

if v_report in ('HONOURS', 'PROBATION', 'NEW_INTAKE') then
dbms_output.put_line('===== ' || v_report || ' report =====');
loop
fetch v_cursor into v_student_id, v_full_name, v_gpa, v_enrollment_date;
exit when v_cursor%notfound;
v_count := v_count + 1;
dbms_output.put_line(v_count || '. ' || v_full_name || ' (' || v_student_id || ') | gpa ' || v_gpa || ' | enrolled ' || to_char(v_enrollment_date, 'dd-mon-yy'));
end loop;

dbms_output.put_line('row count: ' || v_cursor%rowcount);
close v_cursor;
end if;
end;
/


-- ===========================================
-- TASK E1: one cursor, three reports (run 3 of 4 - new_intake)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
declare
v_cursor sys_refcursor;
v_report varchar2(20) := 'NEW_INTAKE';
v_student_id students.student_id%type;
v_full_name varchar2(101);
v_gpa students.gpa%type;
v_enrollment_date students.enrollment_date%type;
v_count number := 0;
begin
if v_report = 'HONOURS' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa < 3.0
order by gpa asc;
elsif v_report = 'NEW_INTAKE' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');
end if;

if v_report in ('HONOURS', 'PROBATION', 'NEW_INTAKE') then
dbms_output.put_line('===== ' || v_report || ' report =====');
loop
fetch v_cursor into v_student_id, v_full_name, v_gpa, v_enrollment_date;
exit when v_cursor%notfound;
v_count := v_count + 1;
dbms_output.put_line(v_count || '. ' || v_full_name || ' (' || v_student_id || ') | gpa ' || v_gpa || ' | enrolled ' || to_char(v_enrollment_date, 'dd-mon-yy'));
end loop;

dbms_output.put_line('row count: ' || v_cursor%rowcount);
close v_cursor;
end if;
end;
/


-- ===========================================
-- TASK E1: one cursor, three reports (run 4 of 4 - invalid value)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- confirms the else branch: an unrecognised v_report never opens the cursor at all
declare
v_cursor sys_refcursor;
v_report varchar2(20) := 'XYZ';
v_student_id students.student_id%type;
v_full_name varchar2(101);
v_gpa students.gpa%type;
v_enrollment_date students.enrollment_date%type;
v_count number := 0;
begin
if v_report = 'HONOURS' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa < 3.0
order by gpa asc;
elsif v_report = 'NEW_INTAKE' then
open v_cursor for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');
end if;

if v_report in ('HONOURS', 'PROBATION', 'NEW_INTAKE') then
dbms_output.put_line('===== ' || v_report || ' report =====');
loop
fetch v_cursor into v_student_id, v_full_name, v_gpa, v_enrollment_date;
exit when v_cursor%notfound;
v_count := v_count + 1;
dbms_output.put_line(v_count || '. ' || v_full_name || ' (' || v_student_id || ') | gpa ' || v_gpa || ' | enrolled ' || to_char(v_enrollment_date, 'dd-mon-yy'));
end loop;

dbms_output.put_line('row count: ' || v_cursor%rowcount);
close v_cursor;
end if;
end;
/


-- ===========================================
-- TASK F1: score curve for introduction to programming (for update, where current of)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- for update of score, grade locks each fetched row so no other session can change
-- it while this transaction is deciding what to update; where current of then updates
-- exactly the row the cursor is sitting on, with no separate where condition to repeat
-- least(score + 3, 100) caps the curve at 100 so no score goes above the max
-- row locks are held from the moment each row is fetched until the transaction ends
-- (here, at rollback), which is also when for update's protection against concurrent
-- changes is released
declare
cursor c_curve is
select enrollment_id, student_id, score, grade
from enrollments
where course_id = 101
and score is not null
and score < 80
for update of score, grade;

v_old_score enrollments.score%type;
v_new_score enrollments.score%type;
v_old_grade enrollments.grade%type;
v_new_grade enrollments.grade%type;
v_count number := 0;
begin
for v_row in c_curve loop
v_old_score := v_row.score;
v_old_grade := v_row.grade;
v_new_score := least(v_row.score + 3, 100);

case
when v_new_score >= 90 then v_new_grade := 'A';
when v_new_score >= 80 then v_new_grade := 'B';
when v_new_score >= 70 then v_new_grade := 'C';
when v_new_score >= 60 then v_new_grade := 'D';
else v_new_grade := 'F';
end case;

update enrollments
set score = v_new_score, grade = v_new_grade
where current of c_curve;

dbms_output.put_line('Student ' || v_row.student_id || ': ' || v_old_score || ' (' || v_old_grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
v_count := v_count + 1;
end loop;

dbms_output.put_line('Enrollments curved: ' || v_count);

rollback;
end;
/


-- ===========================================
-- TASK G1: computer science course performance report (combined challenge)
-- Students: Ishimwe Ghislain | ID: 20251SEN170
--           Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ===========================================
-- outer cursor: explicit open/fetch/close over cs courses, in course_code order, as required
-- inner cursor: takes p_course_id, processed with a cursor for loop, as required
-- every figure (enrolled, graded, min/max/avg, below-average names) is computed
-- inside these two loops as they run, never with a separate aggregate query
-- the below-average comparison uses each course's own average, calculated from
-- its own enrollments first, then compared against on a second pass through them
declare
cursor c_courses is
select course_id, course_code, course_name, instructor, max_students
from courses
where department = 'Computer Science'
order by course_code;
v_course c_courses%rowtype;

cursor c_enrollments(p_course_id courses.course_id%type) is
select s.first_name || ' ' || s.last_name as full_name, e.score
from enrollments e
join students s on e.student_id = s.student_id
where e.course_id = p_course_id;

v_enrolled number;
v_graded number;
v_min_score number;
v_max_score number;
v_score_sum number;
v_avg_score number;
v_label varchar2(20);
v_below_count number;

v_courses_processed number := 0;
v_best_course_name courses.course_name%type;
v_best_avg number := -1;
v_total_below_avg number := 0;
begin
open c_courses;
loop
fetch c_courses into v_course;
exit when c_courses%notfound;

v_enrolled := 0;
v_graded := 0;
v_min_score := null;
v_max_score := null;
v_score_sum := 0;
v_below_count := 0;

for v_enr in c_enrollments(v_course.course_id) loop
v_enrolled := v_enrolled + 1;
if v_enr.score is not null then
v_graded := v_graded + 1;
v_score_sum := v_score_sum + v_enr.score;
if v_min_score is null or v_enr.score < v_min_score then
v_min_score := v_enr.score;
end if;
if v_max_score is null or v_enr.score > v_max_score then
v_max_score := v_enr.score;
end if;
end if;
end loop;

dbms_output.put_line('===== ' || v_course.course_code || ' - ' || v_course.course_name || ' =====');
dbms_output.put_line('instructor: ' || v_course.instructor);
dbms_output.put_line('enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
dbms_output.put_line('graded: ' || v_graded);

if v_graded = 0 then
dbms_output.put_line('label: no results yet');
else
v_avg_score := round(v_score_sum / v_graded, 1);

case
when v_avg_score >= 85 then v_label := 'strong';
when v_avg_score >= 75 then v_label := 'satisfactory';
else v_label := 'needs attention';
end case;

dbms_output.put_line('min: ' || v_min_score || ' | max: ' || v_max_score || ' | avg: ' || v_avg_score);
dbms_output.put_line('label: ' || v_label);

dbms_output.put_line('below average:');
for v_enr in c_enrollments(v_course.course_id) loop
if v_enr.score is not null and v_enr.score < v_avg_score then
dbms_output.put_line('  - ' || v_enr.full_name || ' (' || v_enr.score || ')');
v_below_count := v_below_count + 1;
v_total_below_avg := v_total_below_avg + 1;
end if;
end loop;
if v_below_count = 0 then
dbms_output.put_line('  (none)');
end if;

if v_avg_score > v_best_avg then
v_best_avg := v_avg_score;
v_best_course_name := v_course.course_name;
end if;
end if;

v_courses_processed := v_courses_processed + 1;
dbms_output.put_line(' ');
end loop;
close c_courses;

dbms_output.put_line('========== summary ==========');
dbms_output.put_line('courses processed: ' || v_courses_processed);
dbms_output.put_line('highest average course: ' || v_best_course_name || ' (' || v_best_avg || ')');
dbms_output.put_line('total below-average students: ' || v_total_below_avg);
end;
/
