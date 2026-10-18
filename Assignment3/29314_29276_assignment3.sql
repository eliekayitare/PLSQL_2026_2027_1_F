-- SECTION A
-- ===========================================
-- TASK A1: Graded students, average >= 85, ranked with RANK()
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
select s.first_name || ' ' || s.last_name as full_name, count(e.score) as graded_courses,
round(avg(e.score), 1) as avg_score,
max(e.score) as highest_score,
rank() over (order by avg(e.score) desc) as score_rank 
from students s
join enrollments e 
on e.student_id = s.student_id
where e.score is not null	-- graded enrollments only 
group by s.student_id, s.first_name, s.last_name
having avg(e.score) >= 85	-- keep averages of 85 or above 
order by score_rank;

-- ===========================================
-- TASK A2: Course demand report (FOR loop + SELECT INTO + CASE + IF)
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on 
declare
v_code courses.course_code%type; 
v_credits courses.credits%type; 
v_max courses.max_students%type; 
v_enrolled pls_integer;
v_rate number;	-- exact fill rate, used for the CASE 
v_label	varchar2(20);
v_low pls_integer := 0;
v_mod pls_integer := 0; 
v_high pls_integer := 0;
begin
for i in 101 .. 115 loop
-- one query for the course details, one for its enrollment count 
select course_code, credits, max_students
into v_code, v_credits, v_max 
from courses where course_id = i;

select count(*) into v_enrolled
from enrollments where course_id = i;
v_rate := v_enrolled / v_max * 100; 
v_label := case
when v_rate < 20 then 'Low Demand'
when v_rate < 50 then 'Moderate Demand' 
else 'High Demand'
end;

-- IF statements keep one counter per label 
if v_label = 'Low Demand' then
v_low := v_low + 1;
elsif v_label = 'Moderate Demand' then 
v_mod := v_mod + 1;
else
v_high := v_high + 1; 
end if;

dbms_output.put_line(v_code || ' | Credits: ' || v_credits || ' | Enrolled: ' || v_enrolled || '/' || v_max ||
' | Fill rate: ' || round(v_rate, 1) || '% | ' || v_label); 
end loop;

dbms_output.put_line('Low Demand: '	|| v_low); 
dbms_output.put_line('Moderate Demand: ' || v_mod); 
dbms_output.put_line('High Demand: '	|| v_high);
end;
/

-- SECTION B
-- ===========================================
-- TASK B1: SQL%FOUND and SQL%ROWCOUNT
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on 
begin
update enrollments
set	status = 'Completed' 
where score is not null
and	course_id in (select course_id from courses
where department = 'Mathematics');

-- read the implicit cursor attributes right after the UPDATE 
if sql%found then
dbms_output.put_line(sql%rowcount || ' enrollment(s) marked as Completed'); 
else
dbms_output.put_line('No enrollments updated'); 
end if;

-- COMMIT would have made the status change permanent for every session 
rollback;
dbms_output.put_line('Changes rolled back'); 
end;
/

-- ===========================================
-- TASK B2 (run 1): SQL%NOTFOUND - student 1050, course 999
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
v_student_id enrollments.student_id%type := 1050;
v_course_id  enrollments.course_id%type  := 999;
begin
delete from enrollments
where student_id = v_student_id
and course_id  = v_course_id;
 
if sql%notfound then
dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
  else
dbms_output.put_line('Enrollment removed');
end if;
rollback;
end;
/

-- ===========================================
-- TASK B2 (run 2): SQL%NOTFOUND - student 1050, course 105
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
v_student_id enrollments.student_id%type := 1050;
v_course_id  enrollments.course_id%type  := 105;
begin
delete from enrollments
where student_id = v_student_id
and course_id  = v_course_id;
 
if sql%notfound then
dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else
dbms_output.put_line('Enrollment removed');
end if;
rollback;
end;
/

-- SECTION C
-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
cursor c_cohort is
select student_id, first_name || ' ' || last_name as full_name, email, gpa
from students
where enrollment_date = date '2024-09-01'
order by gpa desc;
 
v_rec c_cohort%rowtype;   -- one record shaped like the cursor row
v_count number := 0;
v_gpa_sum number := 0;
begin
open c_cohort;
loop
fetch c_cohort into v_rec;
exit when c_cohort%notfound;
 
v_count := v_count + 1;
v_gpa_sum := v_gpa_sum + v_rec.gpa;   -- average computed in the loop, no AVG
 
dbms_output.put_line(v_count || '. ' || v_rec.full_name || ' (' || v_rec.student_id || ') | ' || v_rec.email || ' | GPA ' ||
        to_char(v_rec.gpa, 'FM0.0'));
end loop;
close c_cohort;
 
dbms_output.put_line('Total students: ' || v_count);
if v_count > 0 then
dbms_output.put_line('Cohort average GPA: ' || to_char(v_gpa_sum / v_count, 'FM0.00'));
end if;
exception
when others then
if c_cohort%isopen then close c_cohort; end if;   -- never leave it open
raise;
end;
/

-- ===========================================
-- TASK C2: Cursor attributes %ISOPEN and %ROWCOUNT
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
cursor c_emp is
select employee_id, first_name || ' ' || last_name as full_name, salary
from employees
order by salary desc nulls last;
v_rec c_emp%rowtype;
begin
dbms_output.put_line('State before OPEN: ' || case when c_emp%isopen then 'OPEN' else 'CLOSED' end);
 
open c_emp;
dbms_output.put_line('State after OPEN: ' || case when c_emp%isopen then 'OPEN' else 'CLOSED' end);
 
loop
fetch c_emp into v_rec;
exit when c_emp%notfound;
-- %ROWCOUNT numbers each line (no separate counter variable)
dbms_output.put_line(c_emp%rowcount || '. ' || v_rec.full_name || ' - Salary: ' || v_rec.salary);
exit when c_emp%rowcount >= 5;   -- %ROWCOUNT also stops the loop
end loop;

dbms_output.put_line('ROWCOUNT after loop: ' || c_emp%rowcount);
close c_emp;
dbms_output.put_line('State after CLOSE: ' || case when c_emp%isopen then 'OPEN' else 'CLOSED' end);
exception
when others then
if c_emp%isopen then close c_emp; end if;
raise;
end;
/

-- SECTION D
-- ===========================================
-- TASK D1: Course roster - parameterised cursor + cursor FOR loops
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
  -- Cursor with one parameter; ungraded students sort last
cursor c_roster (p_course_id number) is
select s.first_name || ' ' || s.last_name as full_name, e.score, e.grade
from   enrollments e
join   students s on s.student_id = e.student_id
where  e.course_id = p_course_id
order by e.score desc nulls last;
v_total  number;
v_graded number;
v_sum    number;
begin
  -- Outer cursor FOR loop over the three requested courses
for c in (select course_id, course_name
from   courses
where  course_id in (101, 103, 110)
order  by course_id) loop
 
dbms_output.put_line('=== ' || c.course_name || ' (Course ' || c.course_id || ') ===');
v_total := 0; v_graded := 0; v_sum := 0;
 -- Inner cursor FOR loop calls the parameterised cursor
for r in c_roster(c.course_id) loop
v_total := v_total + 1;
if r.score is null then
dbms_output.put_line('  ' || r.full_name || ' | Not graded');
else
v_graded := v_graded + 1;
v_sum    := v_sum + r.score;
dbms_output.put_line('  ' || r.full_name || ' | ' || r.score || ' | ' || r.grade);
end if;
end loop;
 
if v_total = 0 then
dbms_output.put_line('  No students enrolled');
else
dbms_output.put_line('  Students: ' || v_total || ' | Graded: ' || v_graded);
if v_graded > 0 then
dbms_output.put_line('  Average of graded scores: ' || round(v_sum / v_graded, 1));
else
dbms_output.put_line('  Average of graded scores: n/a');
end if;
end if;
end loop;
end;
/

-- ===========================================
-- TASK D2: Staff above their department average
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on;

declare
cursor c_above ( p_department employees.department%type, p_min_salary employees.salary%type ) is
select first_name || ' ' || last_name as full_name, salary
from employees
where department = p_department and salary > p_min_salary
order by salary desc;
v_avg    number;
v_staff  pls_integer;
v_listed pls_integer;
v_grand  pls_integer := 0;

begin
-- Outer cursor FOR loop over DEPARTMENTS
for d in ( select department_name from departments
order by department_name ) loop
dbms_output.put_line( '--- ' || d.department_name || ' ---' );
-- Calculate staff count and average salary
select count(*), avg(salary)
into v_staff, v_avg
from employees
where department = d.department_name;

if v_staff = 0 then
dbms_output.put_line( 'No staff in this department' );
else
dbms_output.put_line( 'Average salary: ' || round(v_avg, 2) );
v_listed := 0;
-- Pass department name and average salary
for e in c_above(d.department_name, v_avg) loop
v_listed := v_listed + 1;
v_grand := v_grand + 1;
dbms_output.put_line( e.full_name || ' | Salary: ' || e.salary || ' | +' || round(e.salary - v_avg, 2) || ' above average' );
end loop;
if v_listed = 0 then
dbms_output.put_line( 'No employee earns above the average' );
end if;
end if;
end loop;
-- Total employees listed across all departments
dbms_output.put_line( 'Total employees listed: ' || v_grand );
end;
/



-- SECTION E
-- ===========================================
-- TASK E1(HONOURS): Cursor variable: report type HONOURS
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
v_report varchar2(20) := 'HONOURS';	-- HONOURS, PROBATION, NEW_INTAKE or other
v_cur	sys_refcursor;
v_id	students.student_id%type; v_name	varchar2(100);
v_gpa	students.gpa%type;
v_date	students.enrollment_date%type; 
begin
-- one cursor variable, a different query per report; same four columns 
if v_report = 'HONOURS' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa >= 3.7 order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa < 3.0 order by gpa asc;
elsif v_report = 'NEW_INTAKE' then open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');	-- cursor never opened 
return;
end if;

dbms_output.put_line('Report: ' || v_report);
loop	-- one common loop for all reports 
fetch v_cur into v_id, v_name, v_gpa, v_date;
exit when v_cur%notfound;
dbms_output.put_line(v_id || ' | ' || v_name || ' | GPA ' ||
to_char(v_gpa, 'FM0.00') || ' | ' || to_char(v_date, 'YYYY-MM-DD'));
end loop;
dbms_output.put_line('Rows: ' || v_cur%rowcount);
close v_cur;
exception
when others then
if v_cur%isopen then close v_cur; end if; 
raise;
end;
/

-- TASK E1(PROBATION): Cursor variable: report type PROBATION

set serveroutput on 
declare
v_report varchar2(20) := 'PROBATION';	-- HONOURS, PROBATION, NEW_INTAKE or other
v_cur	sys_refcursor;
v_id	students.student_id%type; v_name	varchar2(100);
v_gpa	students.gpa%type;
v_date	students.enrollment_date%type;
begin
-- one cursor variable, a different query per report; same four columns 
if v_report = 'HONOURS' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa >= 3.7 order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa < 3.0 order by gpa asc;
elsif v_report = 'NEW_INTAKE' then open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');	-- cursor never opened 
return;
end if;

dbms_output.put_line('Report: ' || v_report);
loop	 -- one common loop for all reports 
fetch v_cur into v_id, v_name, v_gpa, v_date;
exit when v_cur%notfound;
dbms_output.put_line(v_id || ' | ' || v_name || ' | GPA ' ||
to_char(v_gpa, 'FM0.00') || ' | ' || to_char(v_date, 'YYYY-MM-DD'));
end loop;
dbms_output.put_line('Rows: ' || v_cur%rowcount);
close v_cur;
exception
when others then
if v_cur%isopen then close v_cur; end if; 
raise;
end;
/

-- TASK E1(NEW_INTAKE): Cursor variable: report type NEW_INTAKE

set serveroutput on 
declare
v_report varchar2(20) := 'NEW_INTAKE';	-- HONOURS, PROBATION, NEW_INTAKE or other
v_cur	sys_refcursor;
v_id	students.student_id%type; v_name	varchar2(100);
v_gpa	students.gpa%type;
v_date	students.enrollment_date%type; 
begin
-- one cursor variable, a different query per report; same four columns 
if v_report = 'HONOURS' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa >= 3.7 order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa < 3.0 order by gpa asc;
elsif v_report = 'NEW_INTAKE' then open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');	-- cursor never opened 
return;
end if;

dbms_output.put_line('Report: ' || v_report);
loop	  -- one common loop for all reports 
fetch v_cur into v_id, v_name, v_gpa, v_date;
exit when v_cur%notfound;
dbms_output.put_line(v_id || ' | ' || v_name || ' | GPA ' ||
to_char(v_gpa, 'FM0.00') || ' | ' || to_char(v_date, 'YYYY-MM-DD'));
end loop;
dbms_output.put_line('Rows: ' || v_cur%rowcount);
close v_cur;
exception
when others then
if v_cur%isopen then close v_cur; end if; 
raise;
end;
/

-- TASK E1(unknown type): Cursor variable: report type SOMETHING_ELSE

set serveroutput on 
declare
v_report varchar2(20) := 'SOMETHING_ELSE';	-- HONOURS, PROBATION, NEW_INTAKE or other
v_cur	sys_refcursor;
v_id	students.student_id%type; v_name	varchar2(100);
v_gpa	students.gpa%type;
v_date	students.enrollment_date%type; 
begin
-- one cursor variable, a different query per report; same four columns 
if v_report = 'HONOURS' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa >= 3.7 order by gpa desc;
elsif v_report = 'PROBATION' then
open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where gpa < 3.0 order by gpa asc;
elsif v_report = 'NEW_INTAKE' then open v_cur for
select student_id, first_name || ' ' || last_name, gpa, enrollment_date from	students where enrollment_date >= date '2024-09-01'
order by enrollment_date desc;
else
dbms_output.put_line('Unknown report type');	-- cursor never opened 
return;
end if;

dbms_output.put_line('Report: ' || v_report);
loop	 -- one common loop for all reports 
fetch v_cur into v_id, v_name, v_gpa, v_date;
exit when v_cur%notfound;
dbms_output.put_line(v_id || ' | ' || v_name || ' | GPA ' ||
to_char(v_gpa, 'FM0.00') || ' | ' || to_char(v_date, 'YYYY-MM-DD'));
end loop;
dbms_output.put_line('Rows: ' || v_cur%rowcount);
close v_cur;
exception
when others then
if v_cur%isopen then close v_cur; end if; 
raise;
end;
/

-- SECTION F
-- ===========================================
-- TASK F1: FOR UPDATE and WHERE CURRENT OF - score curve, course 101
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
-- FOR UPDATE OF locks the selected rows (score, grade columns)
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
v_new_score := least(r.score + 3, 100);   -- +3 points, capped at 100
 -- Grade scale from Assignment 2
v_new_grade := case
when v_new_score >= 90 then 'A'
when v_new_score >= 80 then 'B'
when v_new_score >= 70 then 'C'
when v_new_score >= 60 then 'D'
else 'F'
end;
 -- Updates exactly the row the cursor is positioned on
update enrollments
set score = v_new_score,
grade = v_new_grade
where current of c_curve;
 v_count := v_count + 1;
dbms_output.put_line('Student ' || r.student_id || ': ' || r.score ||
        ' (' || r.grade || ') -> ' || v_new_score || ' (' || v_new_grade || ')');
end loop;
 dbms_output.put_line('Enrollments curved: ' || v_count);
-- FOR UPDATE locks the fetched rows so no other session can change them
-- between our SELECT and our UPDATE (prevents lost updates). The locks are
-- released when the transaction ends with COMMIT or ROLLBACK.
-- COMMIT would have made the curve permanent.
rollback;
end;
/


-- SECTION G
-- ===========================================
-- TASK G1: Computer Science course performance report
-- Student: Umuhire Sangwa Thania & Muyango Hirwa Herve | ID: 29314 & 29276
-- ===========================================
set serveroutput on
declare
-- Outer explicit cursor (OPEN/FETCH/CLOSE), ordered by course_code
cursor c_course is
select course_id, course_code, course_name, instructor, max_students
from courses
where department = 'Computer Science'
order by course_code;
 
-- Inner cursor with parameter, used in cursor FOR loops
cursor c_enr (p_course_id number) is
select s.first_name || ' ' || s.last_name as full_name, e.score
from enrollments e
join students s on s.student_id = e.student_id
where e.course_id = p_course_id
order by s.last_name, s.first_name;
v_course c_course%rowtype;
v_enrolled number;
v_graded number;
v_min number;
v_max number;
v_sum number;
v_avg number;
v_label varchar2(20);
v_names varchar2(4000);
v_below number;
 
v_courses_done number := 0;
v_total_below  number := 0;
v_best_avg     number := null;
v_best_course  courses.course_code%type;
begin
open c_course;
loop
fetch c_course into v_course;
exit when c_course%notfound;
v_enrolled := 0; v_graded := 0; v_sum := 0;
v_min := null;   v_max := null; v_avg := null;
v_names := null; v_below := 0;
 
-- PASS 1: compute count, graded, min, max, sum
for r in c_enr(v_course.course_id) loop
v_enrolled := v_enrolled + 1;
if r.score is not null then
v_graded := v_graded + 1;
v_sum    := v_sum + r.score;
if v_min is null or r.score < v_min then v_min := r.score; end if;
if v_max is null or r.score > v_max then v_max := r.score; end if;
end if;
end loop;
 
if v_graded > 0 then
v_avg := v_sum / v_graded;
end if;
 
-- CASE label
v_label := case
when v_graded = 0 then 'No results yet'
when v_avg >= 85 then 'Strong'
when v_avg >= 75 then 'Satisfactory'
else 'Needs Attention'
end;
 

-- PASS 2: the average is only known now, so a second pass finds the
-- students scoring below it
if v_graded > 0 then
for r in c_enr(v_course.course_id) loop
if r.score is not null and r.score < v_avg then
v_below := v_below + 1;
v_names := v_names || case when v_names is null then '' else ', ' end || r.full_name || ' (' || r.score || ')';
end if;
end loop;
end if;
 v_total_below  := v_total_below + v_below;
v_courses_done := v_courses_done + 1;
 
-- Track the course with the highest average
if v_avg is not null and (v_best_avg is null or v_avg > v_best_avg) then
v_best_avg    := v_avg;
v_best_course := v_course.course_code;
end if;
 
-- Report for this course
dbms_output.put_line('==== ' || v_course.course_code || ' - ' || v_course.course_name || ' ====');
dbms_output.put_line('Instructor: ' || v_course.instructor);
dbms_output.put_line('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
dbms_output.put_line('Graded: ' || v_graded);
if v_graded > 0 then
dbms_output.put_line('Min: ' || v_min || ' | Max: ' || v_max || ' | Average: ' || round(v_avg, 1));
end if;
dbms_output.put_line('Label: ' || v_label);
if v_graded > 0 then
dbms_output.put_line('Below average (' || v_below || '): ' || nvl(v_names, 'none'));
end if;
dbms_output.put_line('');
end loop;
close c_course;
 
-- Summary
dbms_output.put_line('======== SUMMARY ========');
dbms_output.put_line('Courses processed: ' || v_courses_done);
if v_best_course is not null then
dbms_output.put_line('Highest average: ' || v_best_course || ' (' || round(v_best_avg, 1) || ')');
else
dbms_output.put_line('Highest average: n/a (no graded results)');
end if;
dbms_output.put_line('Total below-average students: ' || v_total_below);
exception
when others then
if c_course%isopen then close c_course; end if;
raise;
end;
/
 