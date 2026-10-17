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

-- ===========================================
-- TASK D1: Course roster with a parameterized cursor
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- print a roster for courses 101, 103 and 110 using one cursor with a parameter and a cursor for loop
declare
-- nulls last puts ungraded students at the bottom of each roster
cursor c_roster(p_course_id enrollments.course_id%type) is
select s.first_name || ' ' || s.last_name as full_name, e.score, e.grade
from enrollments e
join students s on s.student_id = e.student_id
where e.course_id = p_course_id
order by e.score desc nulls last;
v_ids sys.odcinumberlist := sys.odcinumberlist(101, 103, 110);
v_name courses.course_name%type;
v_total number;
v_graded number;
v_sum number;
begin
for i in 1..v_ids.count loop
select course_name into v_name from courses where course_id = v_ids(i);
dbms_output.put_line('course: ' || v_name || ' (' || v_ids(i) || ')');
v_total := 0;
v_graded := 0;
v_sum := 0;
-- the cursor for loop opens, fetches and closes the cursor by itself, and the parameter is passed in the call
for r in c_roster(v_ids(i)) loop
v_total := v_total + 1;
if r.score is null then
dbms_output.put_line(v_total || '. ' || r.full_name || ' | Not graded');
else
v_graded := v_graded + 1;
v_sum := v_sum + r.score;
dbms_output.put_line(v_total || '. ' || r.full_name || ' | score ' || r.score || ' | grade ' || r.grade);
end if;
end loop;
if v_total = 0 then
dbms_output.put_line('No students enrolled');
else
dbms_output.put_line('students: ' || v_total || ' | graded: ' || v_graded);
-- the average only uses graded scores, and it is guarded in case nobody is graded
if v_graded > 0 then
dbms_output.put_line('average score: ' || round(v_sum / v_graded, 1));
else
dbms_output.put_line('average score: n/a');
end if;
end if;
dbms_output.put_line('');
end loop;
end;
/

-- ===========================================
-- TASK D2: Staff above their department average, nested cursors
-- ID: 20251SEN045_29568
-- ===========================================


set serveroutput on;

-- goal: for each department, list the employees earning more than that department's average salary
declare
cursor c_dept is
select department_name -- check
from departments
order by department_name;
-- two parameters: the department and the minimum salary (the department average is passed in)
cursor c_staff(p_department employees.department%type, p_min_salary employees.salary%type) is -- check
select first_name || ' ' || last_name as full_name, salary
from employees
where department = p_department -- check
and salary > p_min_salary
order by salary desc;
v_avg number;
v_headcount number;
v_listed number;
v_grand_total number := 0;
begin
for d in c_dept loop
dbms_output.put_line('department: ' || d.department_name);
-- headcount and average in one query; avg is null when the department has no staff
select count(*), avg(salary) into v_headcount, v_avg
from employees
where department = d.department_name; -- check
if v_headcount = 0 then
dbms_output.put_line('No staff in this department');
else
dbms_output.put_line('average salary: ' || round(v_avg, 2));
v_listed := 0;
-- the unrounded average is passed so that the comparison is exact
for e in c_staff(d.department_name, v_avg) loop
v_listed := v_listed + 1;
dbms_output.put_line(v_listed || '. ' || e.full_name || ' | salary ' || e.salary || ' | above average by ' || round(e.salary - v_avg, 2));
end loop;
-- a department with staff can still have nobody above its average
if v_listed = 0 then
dbms_output.put_line('No employees above the average');
end if;
v_grand_total := v_grand_total + v_listed;
end if;
dbms_output.put_line('');
end loop;
dbms_output.put_line('total employees listed: ' || v_grand_total);
end;
/



-- ===========================================
-- TASK E1: One cursor variable, three reports
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- open one sys_refcursor for a different query per report type, then print the rows with one common loop
declare
v_report varchar2(20) := 'HONOURS';
v_cur sys_refcursor;
v_id students.student_id%type;
v_name varchar2(100);
v_gpa students.gpa%type;
v_date students.enrollment_date%type;
begin
if v_report = 'HONOURS' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa >= 3.7
order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where gpa < 3.0
order by gpa asc;
elsif v_report = 'NEW_INTAKE' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date
from students
where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');
end if;
-- the unknown case never opens the cursor, so everything that touches it must be guarded by %isopen
if v_cur%isopen then
dbms_output.put_line('report: ' || v_report);
loop
fetch v_cur into v_id, v_name, v_gpa, v_date;
exit when v_cur%notfound;
dbms_output.put_line(v_cur%rowcount || '. ' || v_name || ' (' || v_id || ') | GPA ' || to_char(v_gpa, 'FM0.00') || ' | enrolled ' || to_char(v_date, 'YYYY-MM-DD'));
end loop;
-- %rowcount must be read before close, after close it raises invalid_cursor
dbms_output.put_line('rows returned: ' || v_cur%rowcount);
close v_cur;
end if;
end;
/


-- ===========================================
-- TASK F1: Score curve for Introduction to Programming (course 101)
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- add 3 points (max 100) to every graded score below 80 in course 101, recalculate the grade, then undo it
-- for update locks the selected rows so no other session can change or delete them while we curve them,
-- which protects against lost updates (another session overwriting our change, or us overwriting theirs);
-- the locks are held until the transaction ends and are released by the commit or rollback, not by closing the cursor
declare
cursor c_curve is
select student_id, score, grade
from enrollments
where course_id = 101
and score is not null
and score < 80
for update of score, grade;
v_new_score enrollments.score%type;
v_new_grade enrollments.grade%type;
v_count number := 0;
begin
for r in c_curve loop
-- least keeps the curved score from going above 100
v_new_score := least(r.score + 3, 100);
-- grade scale from assignment 2
v_new_grade := case
when v_new_score >= 90 then 'A'
when v_new_score >= 80 then 'B'
when v_new_score >= 70 then 'C'
when v_new_score >= 60 then 'D'
else 'F'
end;
-- where current of updates exactly the row just fetched, no key lookup needed
update enrollments
set score = v_new_score,
grade = v_new_grade
where current of c_curve;
v_count := v_count + 1;
dbms_output.put_line('Student ' || r.student_id || ': ' || to_char(r.score, 'FM990.0') || ' (' || r.grade || ') -> ' || to_char(v_new_score, 'FM990.0') || ' (' || v_new_grade || ')');
end loop;
dbms_output.put_line('enrollments curved: ' || v_count);
-- rollback undoes the curve and releases the row locks
rollback;
end;
/


-- ===========================================
-- TASK G1: Computer Science course performance report
-- ID: 20251SEN045_29568
-- ===========================================

set serveroutput on;

-- report on every computer science course using an explicit outer cursor and a parameterized inner cursor
declare
cursor c_course is
select course_id, course_code, course_name, instructor, max_students
from courses
where department = 'Computer Science'
order by course_code;
r_course c_course%rowtype;
cursor c_enr(p_course_id enrollments.course_id%type) is
select s.first_name || ' ' || s.last_name as full_name, e.score
from enrollments e
join students s on s.student_id = e.student_id
where e.course_id = p_course_id
order by s.last_name, s.first_name;
v_enrolled number;
v_graded number;
v_sum number;
v_min number;
v_max number;
v_avg number;
v_label varchar2(20);
v_names varchar2(4000);
v_below number;
v_courses number := 0;
v_below_total number := 0;
v_best_avg number;
v_best_code courses.course_code%type;
begin
open c_course;
loop
fetch c_course into r_course;
exit when c_course%notfound;
v_courses := v_courses + 1;
v_enrolled := 0;
v_graded := 0;
v_sum := 0;
v_min := null;
v_max := null;
v_avg := null;
v_names := null;
v_below := 0;
-- first pass: count, sum, min and max, the average is not known until every row has been read
for r in c_enr(r_course.course_id) loop
v_enrolled := v_enrolled + 1;
if r.score is not null then
v_graded := v_graded + 1;
v_sum := v_sum + r.score;
if v_min is null or r.score < v_min then
v_min := r.score;
end if;
if v_max is null or r.score > v_max then
v_max := r.score;
end if;
end if;
end loop;
if v_graded > 0 then
v_avg := v_sum / v_graded;
end if;
v_label := case
when v_graded = 0 then 'No results yet'
when v_avg >= 85 then 'Strong'
when v_avg >= 75 then 'Satisfactory'
else 'Needs Attention'
end;
-- second pass: the same cursor is run again, now that the average is known, to find who scored below it
if v_graded > 0 then
for r in c_enr(r_course.course_id) loop
if r.score is not null and r.score < v_avg then
v_below := v_below + 1;
v_names := v_names || case when v_names is null then '' else ', ' end || r.full_name;
end if;
end loop;
end if;
v_below_total := v_below_total + v_below;
if v_avg is not null and (v_best_avg is null or v_avg > v_best_avg) then
v_best_avg := v_avg;
v_best_code := r_course.course_code;
end if;
dbms_output.put_line('course: ' || r_course.course_code || ' - ' || r_course.course_name);
dbms_output.put_line('instructor: ' || r_course.instructor);
dbms_output.put_line('enrolled: ' || v_enrolled || ' of ' || r_course.max_students || ' | graded: ' || v_graded);
if v_graded > 0 then
dbms_output.put_line('min: ' || v_min || ' | max: ' || v_max || ' | average: ' || round(v_avg, 2));
else
dbms_output.put_line('min: n/a | max: n/a | average: n/a');
end if;
dbms_output.put_line('label: ' || v_label);
dbms_output.put_line('below average: ' || nvl(v_names, 'none'));
dbms_output.put_line('');
end loop;
close c_course;
dbms_output.put_line('courses processed: ' || v_courses);
if v_best_code is not null then
dbms_output.put_line('highest average: ' || v_best_code || ' (' || round(v_best_avg, 2) || ')');
else
dbms_output.put_line('highest average: n/a');
end if;
dbms_output.put_line('below-average students found: ' || v_below_total);
end;
/