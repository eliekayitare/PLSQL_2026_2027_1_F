-- Names:- Niyokwizigirwa Carmel    ID:29559
--       - Ineza Ange Promise       ID:29803
-- ASSIGNMENT 3
-- =============================================

-- Section A: Recap of Previous Chapter
--Task A1: SQL Query for Graded Students
-- ID: 29559  | ID: 29803
-- =========================================

select s.first_name || ' ' || s.last_name as full_name,  
count(e.course_id) as num_graded_courses, 
round(avg(e.score),1) as avg_score, 
max(e.score) as highest_score,
rank () over (order by avg(e.score) desc) as Rankings
from STUDENTS s
join ENROLLMENTS e on s.student_id = e.student_id
where e.score is not null 
group by s.student_id, s.first_name, s.last_name
having avg(e.score) >= 85
order by Rankings;
-- Task A2: PL/SQL Fundamentals (no cursors)
-- ID: 29559  | ID: 29803
-- =========================================

set serveroutput on
declare
v_code courses.COURSE_CODE%TYPE;
v_credits courses.CREDITS%TYPE;
v_enrolled courses.MAX_STUDENTS%TYPE;
v_max_students courses.MAX_STUDENTS%TYPE;
v_fill_rate number;
v_demand varchar2(50);


v_low_count    number := 0;
v_mod_count    number := 0;
v_high_count   number := 0;
begin   
for i in 101..115 loop
    
select course_code, credits, max_students,
(select count(*) from enrollments where enrollments.course_id = courses.course_id) 
into v_code, v_credits,v_max_students,v_enrolled 
from courses where courses.course_id = i;

v_fill_rate := round((v_enrolled / v_max_students * 100),1);
case 
when v_fill_rate < 20 then
v_demand   := 'Low Demand';
when v_fill_rate >=20 and v_fill_rate < 50 then
v_demand :='Moderate Demand';
else   
v_demand := 'High Demand';
end case;

if v_demand = 'Low Demand' then
v_low_count := v_low_count + 1;
  elsif v_demand = 'Moderate Demand' then
    v_mod_count := v_mod_count + 1;
    else
      v_high_count := v_high_count + 1;
    end if;

dbms_output.put_line(v_code || '  | Credits: ' || v_credits || ' | Num Enrolled: ' || v_enrolled || ' | Fill rate: ' || v_fill_rate || ' | ' || v_demand);
end loop;
dbms_output.put_line('Low Demand courses: ' || v_low_count);
dbms_output.put_line('Moderate Demand courses: ' || v_mod_count);
dbms_output.put_line('High Demand courses: ' || v_high_count);
end;
/

-- Section B: Implicit Cursors

-- Task B1:  SQL%ROWCOUNT and SQL%FOUND.
-- ID: 29559  | ID: 29803
-- =========================================

declare
v_updated_count number;
begin 
update enrollments set status = 'Completed' where course_id in (select course_id from courses where department = 'Mathematics');
    if sql%found then
    v_updated_count := sql%rowcount;
        dbms_output.put_line( v_updated_count || ' enrollment(s) marked as Completed');
    else
        dbms_output.put_line('No enrollments updated');
    end if;

    rollback;
    dbms_output.put_line('Changes rolled back');

end;
/
-- Task B2: SQL%NOTFOUND
-- ID: 29559  | ID: 29803 
-- =========================================

declare
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE := 999;
begin
    delete from enrollments
    where student_id = v_student_id and course_id = v_course_id;
    if SQL%NOTFOUND then
        dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    else
        dbms_output.put_line('Enrollment removed');
    end if;
    rollback;
    dbms_output.put_line('Changes rolled back');
end;
/
declare
    v_student_id enrollments.student_id%TYPE := 1050;
    v_course_id  enrollments.course_id%TYPE := 105;
begin
    delete from enrollments
    where student_id = v_student_id and course_id = v_course_id;
    if SQL%NOTFOUND then
        dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    else
        dbms_output.put_line('Enrollment removed');
    end if;
    rollback;
    dbms_output.put_line('Changes rolled back');
end;
/

-- Section C: Explicit Cursors and Cursor Attributes

-- Task C1: OPEN, FETCH, CLOSE with %ROWTYPE. 
-- ID: 29559  | ID: 29803
-- =========================================

set serveroutput on
declare
    cursor cur_cohort is
        select student_id, first_name || ' ' || last_name AS full_name, email, gpa from STUDENTS where enrollment_date = DATE '2024-09-01' order by gpa desc;        
    v_student  cur_cohort%ROWTYPE;
    v_count  NUMBER := 0;
    v_sum_gpa  NUMBER := 0;
begin
    dbms_output.put_line('Cohort Students (Enrolled on 2024-09-01):');
    dbms_output.put_line('--------------------------------------------------');
    open cur_cohort;
    loop
        fetch cur_cohort into v_student;
        exit when cur_cohort%NOTFOUND;
        
        v_count := v_count + 1;
        v_sum_gpa := v_sum_gpa + NVL(v_student.gpa, 0);
        
        dbms_output.put_line(v_count || '. ' || v_student.full_name || ' (' || v_student.student_id || ') | ' || 
                             v_student.email || ' | GPA ' || TO_CHAR(v_student.gpa, '999.9'));
    end loop;
     close cur_cohort;

    dbms_output.put_line('--------------------------------------------------');
    dbms_output.put_line('Total Students in Cohort: ' || v_count);
    if v_count > 0 then
        dbms_output.put_line('Cohort Average GPA: ' || ROUND(v_sum_gpa / v_count, 2));
    else
        dbms_output.put_line('Cohort Average GPA: 0.00');
    end if;
end;
/

-- Task C2:  Cursor Attributes. 
-- ID: 29559  | ID: 29803
-- =========================================
set serveroutput on
declare
    cursor cur_emp is
        select * from employees order by salary desc;
    
    v_emp employees%ROWTYPE;
begin
    if cur_emp%ISOPEN then
        dbms_output.put_line('Cursor State Before Open: OPEN');
    else
        dbms_output.put_line('Cursor State Before Open: CLOSED');
    end if;
    open cur_emp;
    if cur_emp%ISOPEN then
        dbms_output.put_line('Cursor State After Open: OPEN');
    else
        dbms_output.put_line('Cursor State After Open: CLOSED');
    end if;
    loop
        fetch cur_emp into v_emp;
        exit when cur_emp%NOTFOUND OR cur_emp%ROWCOUNT > 5;
      dbms_output.put_line(cur_emp%ROWCOUNT || ' ' || v_emp.first_name || ' ' || v_emp.last_name || ' | Salary: ' || v_emp.salary);
    end loop ;
    dbms_output.put_line('Value of %ROWCOUNT after loop: ' || cur_emp%ROWCOUNT);
    close cur_emp;
    if cur_emp%ISOPEN then
        dbms_output.put_line('Cursor State After Close: OPEN');
    else
        dbms_output.put_line('Cursor State After Close: CLOSED');
    end if;
end;
/