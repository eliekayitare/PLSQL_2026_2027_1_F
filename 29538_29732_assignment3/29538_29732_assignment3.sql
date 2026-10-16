/*  NAMES: ATETE Simbi Aliyah Samuella   ID: 29538
           SEZERANO  Pacific             ID: 29732
           
    ACTIVITIES: ASSIGNMENT3 DATABASE DEVELOPMENT WITH PL/SQL
    
    */
    
/* SECRION A : Recap of Previous Chapters with using select,roops,case,and select into.
    NAMES: 29538_____29732 ASSIGNEMNT3*/
    
    --A1 Select,join, count,round,max(),having avg(),rank()order by () with sql query.
    select s.first_name || ' ' || s.last_name as full_student_names, count(e.score) as graded_courses,round(avg(e.score),1) as average_score, 
    max(e.score) as highest_score, rank() over (order by avg(e.score) desc) as rank from students s 
    join enrollments e on s.student_id =e.student_id where e.score is not null group by s.student_id, s.first_name, s.last_name 
    having avg(e.score) >= 85 order by rank;
    
    --A2 pl/sql program with select into, for roop, and %type and case 
    set serveroutput on
    set verify off
    
    declare 
    -- varriable declaration  and use % type to asgning the datatype from table to the variable 
    v_course_id courses.course_code%type;
    v_credit courses.credits%type;
    v_student_max courses.max_students%type;
    v_enroll number;
    v_fill number;
    v_demand varchar(50);
    v_low_count number := 0;
    v_mod_count number := 0;
    v_high_count number := 0;
    
    begin
    -- program body and looping section for the id which is between 101 and 115 and select statement and contain the if and case statement
    for i in 101..115 loop 
    select course_code,credits,max_students into v_course_id,v_credit,v_student_max from courses where course_id = i;
    select count (*) into v_enroll from enrollments where course_id = i;
    if v_student_max > 0 then 
    v_fill := round((v_enroll / v_student_max) * 100, 1);
    else 
    v_fill := 0;
    end if;
    case 
    when v_fill < 20 then 
    v_demand := 'Low Demand';
    when v_fill < 50 then 
    v_demand := 'Moderate Demand';
    else 
    v_demand := 'High Demand';
    end case;
    if v_demand = 'Low Demand' then 
    v_low_count := v_low_count + 1;
    elsif 
     v_demand = 'Moderate Demand' then 
     v_mod_count := v_mod_count + 1;
     else 
    v_high_count := v_high_count + 1;
  end if;
  -- outputing section from the for loop section and if and case statemnt
  dbms_output.put_line('courses: '|| V_course_id || 'credit: '|| v_credit || 'enrollment: ' || v_enroll || 'fill late:' || to_char(v_fill,'990.0')
  || '%' || 'demand' ||v_demand);
  end loop; 
  -- outputing the report or summary to the demand
  dbms_output.put_line('         ');
dbms_output.put_line('----demand sammary----');
dbms_output.put_line('low demand' ||v_low_count);
dbms_output.put_line('moderate' ||v_mod_count);
dbms_output.put_line('high demand' ||v_high_count);

end;
 /
--SECTION B Implicit Cursors
--NAMES: 29538_____29732 ASSIGNEMNT3
-- B1 SQL%ROWCOUNT and SQL%FOUND
 begin 
 update enrollments set status ='completed' where score is not null and course_id in 
 (select course_id from courses where department= 'mathematics');
 if sql%found then 
 dbms_output.put_line(sql%rowcount || 'enrollment(s) marked as Completed');
 else 
 dbms_output.put_line('No enrollments updated');
 end if;
 rollback;
 dbms_output.put_line('Changes rolled back');
 end;
 /
--B2  SQL%NOTFOUND
declare 
v_student enrollments.student_id%type :=1050;
v_course  enrollments.course_id%type :=999;

begin 
delete from enrollments where student_id = v_student and course_id = v_course;
if sql%notfound then 
dbms_output.put_line('No enrollment found for student'|| v_student || 'in course' || v_course);
else 
dbms_output.put_line('Enrollment removed');
end if;
rollback;
end;
/

--SECTION C Explicit Cursors and Cursor Attributes
--NAMES: 29538_____29732 ASSIGNEMNT3
--C1 OPEN, FETCH, CLOSE with %ROWTYPE
declare 
cursor student is 
select student_id, first_name || ' ' || last_name as student_fullname, email,gpa from students where enrollment_date = date '2024-09-01'
order by gpa desc;
v_students student%rowtype;
v_count number :=0;
v_total_gpa number :=0;
v_average_gpa number;
begin 
open student;
loop
fetch student into v_students;
exit when student%notfound;

v_count := v_count + 1;
v_total_gpa := v_total_gpa + v_students.gpa;
dbms_output.put_line(v_count ||'.'|| v_students.student_fullname || '  ('|| v_students.student_id || ')     |' || v_students.email ||'     | gpa'|| to_char(v_students.gpa, 'fm990.0'));
end loop;
close student;
dbms_output.put_line ('   ');
if v_count >0 then
v_average_gpa := v_total_gpa / v_count;

dbms_output.put_line ('average gpa '|| to_char(v_students.gpa, 'fm990.0'));
else 
dbms_output.put_line('the student gpa not found');
end if;
end;
/

-- C2 Cursor Attributes
declare 
cursor employee is 
select employee_id, first_name,last_name, salary from employees order by salary desc;
v_employees employee%rowtype;
begin 

--check the cursor before opening it
if employee%isopen then 
dbms_output.put_line('the cursor is open');
else 
dbms_output.put_line('not opened');
end if;
open employee;
-- check cursor after opening it
if employee%isopen then 
dbms_output.put_line('the cursor is open');
else 
dbms_output.put_line('not opened');
end if;

loop
fetch employee into v_employees;
exit when employee%notfound or employee%rowcount > 5;
dbms_output.put_line(employee%rowcount ||'.'|| v_employees.first_name ||'  ' || v_employees.last_name|| 'ID' || v_employees.employee_id||'salary'||v_employees.salary);
end loop;
-- counting the row of the employee cursor after loop
dbms_output.put_line('row count after the loop'||employee%rowcount);
close employee;
-- check cursor after closing 
if employee%isopen then
dbms_output.put_line('the cursor is open');
else 
dbms_output.put_line('not opened');
end if;
end;
/
--SECTION D:  Cursor FOR Loops and Cursors with Parameters
--NAMES: 29538_____29732 ASSIGNEMNT3
--D1 Course Roster
declare 
cursor roster (p_course_id number) is
select s.first_name || '  ' || s.last_name as full_name , e.score, e.grade from students s join enrollments e on s.student_id = e.student_id
where e.course_id = p_course_id order by e.score desc nulls last;

v_course_name courses.course_name%type;
v_total_student number;
v_student_grade number;
v_average number;
v_score number;
begin 
for c in (select course_id from courses where course_id in (101, 103, 110) order by course_id ) loop 
select course_name  into v_course_name from courses where course_id = c.course_id;
dbms_output.put_line ('  ');
dbms_output.put_line ('----course name:'|| v_course_name ||'----course_id '|| c.course_id ||'----');
v_total_student :=0;
v_student_grade :=0;
v_score :=0;

for student_rec in roster (c.course_id) loop
v_total_student := v_total_student +1;
if student_rec.score is not null then 
v_student_grade := v_student_grade +1;
v_score := v_score + student_rec.score;
end if;
dbms_output.put_line(student_rec.full_name ||'|the score: '||   case
when student_rec.score is null then 'not graded'
else to_char (student_rec.score) end);
end loop;

if v_total_student = 0 then 
dbms_output.put_line('no student found');
else
dbms_output.put_line('the number off student is:'|| v_total_student);
dbms_output.put_line('their grade is:'|| v_student_grade);
 if v_student_grade > 0 then 
 v_average := v_score / v_student_grade;
 dbms_output.put_line('the average score is:'|| to_char (round (v_average, 1), 'fm990.0'));
 else 
  dbms_output.put_line('not graded score');
  end if;
  end if;
  end loop;
end;
/
 -- D2 Staff Above Their Department Average
 
 declare 
 cursor staff ( p_department number , p_min_salary number)is 
 select employee_id, first_name, last_name, salary from employees where department =(select department_name from departments where department_id = p_department) and
 salary > p_min_salary order by salary desc;
 
 v_avg_salary number;
 v_staff number;
 v_total number :=0;
 
 begin 
 for d in (select department_id, department_name from departments order by department_id )
 loop
 select avg (salary), count (*) into v_avg_salary, v_staff from employees where department = d.department_name;
 dbms_output.put_line(' ');
 dbms_output.put_line('dept:'|| d.department_name);
 if v_staff = 0 then 
 dbms_output.put_line('no staff in this department');
 else 
 dbms_output.put_line('average salary:'|| to_char (round (v_avg_salary, 2)));
 for e in staff(d.department_id, v_avg_salary)
 loop
 dbms_output.put_line(e.first_name ||''||e.last_name ||'salary:'|| to_char( e.salary)|| 'in the average of:'|| to_char(round (e.salary - v_avg_salary, 2 )));
 v_total := v_total +1;
 end loop;
 end if;
 end loop;
 dbms_output.put_line('  ');
 dbms_output.put_line ('the total of employees is:'|| v_total);
 end;
 /
 
 -- SECTION E Cursor Variables
 --NAMES:  29538_____29732 ASSIGNEMNT3
 --E1 One Cursor, Three Reports

 declare 
 v_cursor sys_refcursor;
 v_rep varchar (30) := 'makeup';
 v_student_id students.student_id%type;
 v_names varchar (200);
 v_gpa students.gpa%type;
 v_enroll_date students.enrollment_date%type;
 
 begin 
 
 if v_rep = 'honours' then 
 open v_cursor for 
 select student_id, first_name || '  '|| last_name as full_name, gpa, enrollment_date from students 
 where gpa >= 3.7 order by gpa desc;
 
 elsif v_rep = ' probation' then 
 open v_cursor for 
 select student_id, first_name || '  '|| last_name as full_name, gpa, enrollment_date from students 
 where gpa < 3.0 order by gpa desc; 
 
 elsif v_rep = 'new_intake' then 
 open v_cursor for 
 select student_id, first_name || '  '|| last_name as full_name, gpa, enrollment_date from students 
 where enrollment_date >= date '2024-09-01' order by enrollment_date desc; 

else 
dbms_output.put_line('unkown report type');
end if;
if v_rep in ('honours', ' probation', 'new_intake') then 
loop 
fetch v_cursor into v_student_id, v_names, v_gpa, v_enroll_date;
exit when v_cursor%notfound;
dbms_output.put_line(v_student_id ||'   full names'||v_names ||'    gpa'|| nvl(to_char(v_gpa), 'null')||'    enrollment_date'||nvl(to_char(v_enroll_date, 'dd-mon-yyyy'), 'null'));
end loop;
dbms_output.put_line('all rows counted is:'||v_cursor%rowcount);
close v_cursor;
end if;
end;
/

--SECTION F FOR UPDATE and WHERE CURRENT OF
--NAMES:  29538_____29732 ASSIGNEMNT3
--E1: Score Curve for Introduction to Programming
 
declare 
-- cursor for update decaration which will update the  score and grade and varialbe declaration
cursor curve is 
select student_id, score, grade from enrollments where course_id = 101 and score is not null and score <80
for update of score, grade;
v_new_score number;
v_new_grade varchar(5);
v_count number :=0;

begin 
for e in curve loop
-- add new 3 point to the score with those who in 100 above 
v_new_score := least(e.score + 3, 100);
--culculation of the grade
if v_new_score >=90 then 
v_new_grade := 'A';
elsif v_new_score >=80 then 
v_new_grade := 'B';
elsif v_new_score >=70 then 
v_new_grade := 'C';
elsif v_new_score >= 60 then 
v_new_grade := 'D';
else 
v_new_grade := 'F';
end if;

update enrollments set score = v_new_score, grade = v_new_grade where current of curve;
dbms_output.put_line('student: '||e.student_id|| ':'|| to_char(e.score)||'(' ||e.grade||') ->'||to_char(v_new_score)||'('||v_new_score||')');
v_count := v_count + 1;
end loop;
dbms_output.put_line('total enrollments curved is: '|| v_count);
rollback;
end;
/

--SECTION G Combined Challenge
--NAMES:  29538_____29732 ASSIGNEMNT3
--G1 Computer Science Course Performance Report.
declare 
-- explicit outer cursor
cursor course is
select course_id, course_code, course_name, instructor, max_students from courses where
department = 'computer science' order by course_code;

-- inner curseor with parameter
cursor enrollment (p_course_id number)is 
select s.student_id, s.first_name || '  ' || s.last_name as full_name, e.score from students s join enrollments e on 
s.student_id =e.student_id where e.course_id = p_course_id;

-- variables
v_id courses.course_id%type;
v_code courses.course_code%type;
v_name courses.course_name%type;
v_max_st courses.max_students%type;
v_instr courses.instructor%type;

-- statistics of courses
v_enroll number;
v_grade number;
v_total number;
v_avg number;
v_min number;
v_max number;
v_label varchar2(40);

-- summary
v_process number :=0;
v_avg_below number :=0;
v_high_avg number := null;
v_high_course varchar(100);

begin 
open course;
loop
fetch course into v_id, v_code, v_name, v_instr, v_max_st;
exit when course%notfound;
-- reset statistic for each course
v_enroll :=0;
v_grade:=0;
v_total:=0;
v_min:=null;
v_max:=null;
v_avg:=null;
v_process := v_process + 1;
--first pass
for e in enrollment (v_id)loop
v_enroll := v_enroll + 1;
if e.score is not null then 
v_grade :=v_grade + 1;
v_total := v_total + e.score;
if v_min is null or e.score < v_min then 
v_min := e.score;
end if;
if v_max is null or e.score > v_max then 
v_max := e.score;
end if;
end if;
end loop;

-- the performance
if v_grade > 0 then 
v_avg := v_total / v_grade;
v_label := case 
when v_avg >= 85 then 'strong'
when v_avg >= 75 then 'satisfactory'
else 'need attention'
end;
-- cursor with the highest value
if v_high_avg is null or v_avg > v_high_avg then 
v_high_avg := v_avg;
v_high_course := v_code || '---'|| v_name;
end if;
else v_label := 'no results yet';
end if;
dbms_output.put_line ('  ');
dbms_output.put_line ('-------------------');
dbms_output.put_line ('courses  ' ||v_code||'--'||v_name);
dbms_output.put_line ('instructor  ' ||v_instr);
dbms_output.put_line ('enrolled  ' ||v_enroll || '/' ||v_max_st);
dbms_output.put_line ('graded ' ||v_grade);
if v_grade > 0 then 
dbms_output.put_line ('minmum score  ' ||v_min);
dbms_output.put_line ('maxum score  ' ||v_max);
dbms_output.put_line ('average score is: '||to_char(round (v_avg, 2), 'fm990.00'));
else 
dbms_output.put_line ('minmun score: n/a');
dbms_output.put_line ('maxmum sacore: n/a');
dbms_output.put_line ('average score: n/a');
end if;
dbms_output.put_line ('perfomance ' ||v_label);
-- student average
dbms_output.put_line ('---student average courses is here----');
if v_grade >0 then 
for e in enrollment(v_id)loop
if e.score is not null and e.score < v_avg then
dbms_output.put_line (' '||e.full_name|| '(score: '||e.score || ')');

v_avg_below := v_avg_below + 1;
end if;
end loop;
else 
dbms_output.put_line ('no graded student');
end if;
end loop;

close course;
dbms_output.put_line ('  ');
dbms_output.put_line ('-------summary-----');
dbms_output.put_line ('course processed: '||v_process );
if v_high_avg is not null then 
dbms_output.put_line('highest average course:'|| v_high_course);
dbms_output.put_line ('highest score: '|| to_char (round(v_high_avg, 2),'fm990.00'));

else 
dbms_output.put_line('highest average course: no graded courses');
end if;
dbms_output.put_line('total student found: '||v_avg_below);
end;
/






