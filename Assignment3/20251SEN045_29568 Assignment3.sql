-- ===========================================
-- TASK A1: Graded students with average score of 85 or above, ranked
-- ID: 20251SEN045_29568
-- ===========================================

-- list students with graded enrollments and an average score of 85 or above, ranked by average
select s.first_name || ' ' || s.last_name as full_name,
count(e.course_id) as graded_courses,
round(avg(e.score), 1) as avg_score,
max(e.score) as highest_score,
-- rank students by average score, highest first (ties share a rank)
rank() over (order by avg(e.score) desc) as rank_by_avg
from students s
join enrollments e on e.student_id = s.student_id
-- keep only graded enrollments
where e.score is not null
group by s.student_id, s.first_name, s.last_name
-- keep only students averaging 85 or above
having avg(e.score) >= 85
order by rank_by_avg;

-- ===========================================
-- TASK A2: PL/SQL fundamentals, course demand report (no cursors)
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- loop over course_id 101 to 115, fetch each course with select into, and label it by fill rate
declare
-- variables typed from the table columns
v_code courses.course_code%type;
v_credits courses.credits%type;
v_max courses.max_students%type;
v_enrolled number;
v_rate number(5,1);
v_label varchar2(20);
-- counters, one per label
v_low number := 0;
v_moderate number := 0;
v_high number := 0;
begin
-- numeric for loop over the course ids
for i in 101..115 loop
-- one query per course: course details plus its enrolled student count
select c.course_code, c.credits, c.max_students, count(e.student_id)
into v_code, v_credits, v_max, v_enrolled
from courses c
left join enrollments e on e.course_id = c.course_id
where c.course_id = i
group by c.course_code, c.credits, c.max_students;
-- fill rate as a percentage, one decimal place
v_rate := round(v_enrolled / v_max * 100, 1);
-- label the course by fill rate
v_label := case
when v_rate < 20 then 'Low Demand'
when v_rate < 50 then 'Moderate Demand'
else 'High Demand'
end;
-- update the counter that matches the label
if v_label = 'Low Demand' then
v_low := v_low + 1;
elsif v_label = 'Moderate Demand' then
v_moderate := v_moderate + 1;
else
v_high := v_high + 1;
end if;
-- one output line per course
dbms_output.put_line('course ' || v_code || ' | credits: ' || v_credits || ' | enrolled: ' || v_enrolled || ' | fill rate: ' || v_rate || '% | ' || v_label);
end loop;
-- totals after the loop
dbms_output.put_line('low demand: ' || v_low);
dbms_output.put_line('moderate demand: ' || v_moderate);
dbms_output.put_line('high demand: ' || v_high);
end;
/

-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND, mark Mathematics enrollments as completed
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- update graded Mathematics enrollments in one statement, report the result, then undo it
begin
-- single update, Mathematics courses found with a subquery on courses.department
update enrollments
set status = 'Completed'
where score is not null
and course_id in (select course_id from courses where department = 'Mathematics');
-- check the implicit cursor right after the update
if sql%found then
dbms_output.put_line(sql%rowcount || ' enrollment(s) marked as Completed');
else
dbms_output.put_line('No enrollments updated');
end if;
-- undo the change
rollback;
dbms_output.put_line('Changes rolled back');
end;
/

-- ===========================================
-- TASK B2: SQL%NOTFOUND, delete one enrollment by student and course
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- delete the enrollment that matches both ids and report whether anything was deleted
-- run 1: student 1050, course 999 (expected: no enrollment found)
declare
v_student_id enrollments.student_id%type := 1050;
v_course_id enrollments.course_id%type := 999;
begin
-- delete the enrollment matching both ids
delete from enrollments
where student_id = v_student_id
and course_id = v_course_id;
-- check the implicit cursor right after the delete
if sql%notfound then
dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else
dbms_output.put_line('Enrollment removed');
end if;
-- sql%isopen is always false because oracle opens an implicit cursor for each dml statement
-- and closes it automatically as soon as the statement finishes, so by the time we can test it, it is already closed
rollback;
end;
/

-- run 2: student 1050, course 105 (expected: enrollment removed, if that row exists)
declare
v_student_id enrollments.student_id%type := 1050;
v_course_id enrollments.course_id%type := 105;
begin
-- delete the enrollment matching both ids
delete from enrollments
where student_id = v_student_id
and course_id = v_course_id;
-- check the implicit cursor right after the delete
if sql%notfound then
dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else
dbms_output.put_line('Enrollment removed');
end if;
-- undo the delete
rollback;
end;
/

-- ===========================================
-- TASK C1: OPEN, FETCH, CLOSE with %ROWTYPE, 2024-09-01 cohort list
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- list the 2024-09-01 cohort by gpa with an explicit cursor, then print the total and average gpa
declare
cursor c_cohort is
select student_id, first_name || ' ' || last_name as full_name, email, gpa
from students
where enrollment_date = date '2024-09-01'
order by gpa desc;
r_student c_cohort%rowtype;
v_count number := 0;
v_gpa_sum number := 0;
begin
open c_cohort;
loop
-- exit must come right after fetch, otherwise the last row would be processed twice
fetch c_cohort into r_student;
exit when c_cohort%notfound;
v_count := v_count + 1;
v_gpa_sum := v_gpa_sum + r_student.gpa;
dbms_output.put_line(v_count || '. ' || r_student.full_name || ' (' || r_student.student_id || ') | ' || r_student.email || ' | GPA ' || to_char(r_student.gpa, 'FM0.0'));
end loop;
close c_cohort;
-- average is gpa sum divided by count (not avg), guarded so an empty cohort does not divide by zero
if v_count > 0 then
dbms_output.put_line('total students: ' || v_count);
dbms_output.put_line('average gpa: ' || to_char(v_gpa_sum / v_count, 'FM0.0'));
else
dbms_output.put_line('total students: 0');
dbms_output.put_line('average gpa: n/a');
end if;
end;
/


-- ===========================================
-- TASK C2: Cursor attributes, top 5 earners
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- show %isopen before open, after open and after close, and use %rowcount to number and stop the loop
declare
cursor c_top is
select employee_id, first_name || ' ' || last_name as full_name, salary
from employees
order by salary desc;
r_emp c_top%rowtype;
begin
-- state before opening
if c_top%isopen then
dbms_output.put_line('cursor state: open');
else
dbms_output.put_line('cursor state: closed');
end if;
open c_top;
-- state after opening
if c_top%isopen then
dbms_output.put_line('cursor state: open');
else
dbms_output.put_line('cursor state: closed');
end if;
loop
fetch c_top into r_emp;
-- %rowcount counts rows fetched so far, so it numbers each line and stops the loop after 5
exit when c_top%notfound or c_top%rowcount > 5;
dbms_output.put_line(c_top%rowcount || '. ' || r_emp.full_name || ' (' || r_emp.employee_id || ') | salary ' || r_emp.salary);
end loop;
-- %rowcount is the number of rows fetched so far, not the table size: the loop stopped after the 6th fetch,
-- so it shows 6 (5 printed plus the extra row fetched to trigger the exit), and the remaining rows were never fetched
dbms_output.put_line('rowcount after loop: ' || c_top%rowcount);
close c_top;
-- state after closing
if c_top%isopen then
dbms_output.put_line('cursor state: open');
else
dbms_output.put_line('cursor state: closed');
end if;
end;
/