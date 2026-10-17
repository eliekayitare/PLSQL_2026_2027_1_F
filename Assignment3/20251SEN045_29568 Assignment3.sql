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
