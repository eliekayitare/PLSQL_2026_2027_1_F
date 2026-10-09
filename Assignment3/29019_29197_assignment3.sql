-- A1)
-- ====================================




select students.first_name || ' ' || students.last_name as full_name,  
    count(enrollments.course_id) as num_graded_courses, 
    round(avg(enrollments.score),1) as avg_score, 
    max(enrollments.score) as highest_score,
    rank () over (order by avg(enrollments.score) desc) as positions
    from STUDENTS
    join ENROLLMENTS on students.student_id = enrollments.student_id
    where enrollments.score is not null 
    group by students.student_id,students.first_name,students.last_name
    having avg(enrollments.score) >= 85
    order by positions;


-- A2)
-- ====================================

select * from courses;
select * from ENROLLMENTS;

set serveroutput on
declare
v_code courses.COURSE_CODE%TYPE;
v_credits courses.CREDITS%TYPE;
v_enrolled courses.MAX_STUDENTS%TYPE;
v_max_students courses.MAX_STUDENTS%TYPE;
v_fill_rate number;
v_status varchar2(50);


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
            v_status := 'Low Demand';
        when v_fill_rate >=20 and v_fill_rate < 50 then
            v_status :='Moderate Demand';
        else   
            v_status := 'High Demand';
    end case;

    if v_status = 'Low Demand' then
      v_low_count := v_low_count + 1;
    elsif v_status = 'Moderate Demand' then
      v_mod_count := v_mod_count + 1;
    else
      v_high_count := v_high_count + 1;
    end if;

    dbms_output.put_line('Code: '||v_code || '  | Credits: ' 
                        || v_credits || ' | Num Enrolled: ' || v_enrolled || ' | Fill rate: ' || v_fill_rate || ' | ' || v_status);
end loop;

dbms_output.put_line('Low Demand courses: ' || v_low_count);
dbms_output.put_line('Moderate Demand courses: ' || v_mod_count);
dbms_output.put_line('High Demand courses: ' || v_high_count);
end;
/


-- Section B: Implicit cursors
-- B1


begin 
update enrollments set status = 'Completed' where course_id in (select course_id from courses where department = 'Mathematics');
    if sql%found then
        dbms_output.put_line( sql%rowcount || ' enrollment(s) marked as Completed');
    else
        dbms_output.put_line('No enrollments updated');
    end if;

    rollback;
    dbms_output.put_line('Changes rolled back');

end;
/

-- B2

declare
v_student_id enrollments.STUDENT_ID%TYPE :=1050;
v_course_id enrollments.COURSE_ID%TYPE :=999;
begin
    -- this outputted no enrollment found for student 1050 in course 999
    -- but with v_course_id changed to 105, it outputted enrollment removed, because that row exists
    delete from enrollments where student_id = v_student_id and course_id  = v_course_id;
    if sql%notfound then
        dbms_output.put_line('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
    else
        dbms_output.put_line('Enrollment removed');
    end if;
    rollback;
    dbms_output.put_line('Changes rolled back');

end;
/

-- Section C: Explicit cursors
-- C1

declare

    cursor sept_cohort is
        select * from students where enrollment_date = date '2024-09-01' order by gpa desc, student_id;

    v_stu students%rowtype;
    v_count number:=0;
    v_gpa_count number:=0;
begin
    open sept_cohort;
    loop
        fetch sept_cohort into v_stu;
        exit when sept_cohort%notfound;

        v_count:= v_count +1;
        v_gpa_count := v_gpa_count + v_stu.gpa;


        dbms_output.put_line(v_count ||'. '|| v_stu.first_name || ' ' || v_stu.last_name || ' | ' 
                        || v_stu.student_id || ' | ' || v_stu.email || ' | GPA '|| v_stu.gpa);
    end loop;
    close sept_cohort;

    dbms_output.put_line('Total Number of students: ' || v_count);
    dbms_output.put_line('Cohorts average GPA: ' || round(v_gpa_count / v_count,2));
end;
/

-- C2
declare
    cursor emp_salary is    
        select * from employees order by salary desc;
    v_emp employees%rowtype;
begin
    if emp_salary%isopen then
        dbms_output.put_line('Cursor state before opening: OPEN');
    else
        dbms_output.put_line('Cursor state before opening: Closed');
    end if;

    open emp_salary;
    if emp_salary%isopen then
        dbms_output.put_line('Cursor state after opening: OPEN');
    else
        dbms_output.put_line('Cursor state after opening: Closed');
    end if;

    loop 
        fetch emp_salary into v_emp;
        exit when emp_salary%notfound;

        dbms_output.put_line(emp_salary%rowcount ||' '|| v_emp.first_name || ' ' || v_emp.last_name);
        exit when emp_salary%rowcount = 5;
    end loop;
    dbms_output.put_line('ROWCOUNT after loop: ' || emp_salary%ROWCOUNT);
    close emp_salary;

    if emp_salary%isopen then
        dbms_output.put_line('Cursor state after closing: OPEN');
    else
        dbms_output.put_line('Cursor state after closing: Closed');
    end if;

end;
/


-- Section D: Cursor for loop, with cursor parameters
-- D1


declare
    v_total_stu number:=0;
    v_num_graded number:=0;
    v_score_graded number:=0;
    cursor cursor_courses(p_course_id number) is
        select students.first_name || ' '|| students.last_name as full_name, 
                enrollments.grade, enrollments.score 
                from enrollments 
                join students on enrollments.student_id = students.student_id
                where enrollments.course_id = p_course_id
                order by enrollments.score desc;
begin
    for course in (select course_id, course_name from courses where course_id in(101,103,110)) loop
        dbms_output.put_line('==============START======================');

        dbms_output.put_line('Course Name: '|| course.course_name || '  Course ID: ' || course.course_id);

        for v_stu in cursor_courses(course.course_id) loop
            v_total_stu:=  v_total_stu+1;

            if v_stu.score is null then
                dbms_output.put_line(v_stu.full_name || ' Not yet graded');
            else
                v_num_graded := v_num_graded + 1;
                v_score_graded := v_score_graded + v_stu.score;
                dbms_output.put_line('Name: ' || v_stu.full_name || ' | score: ' || v_stu.score 
                                    || ' | grade ' || v_stu.grade);
            end if;

        end loop;

        if v_total_stu = 0 then
            dbms_output.put_line('No students enrolled');
        else 
            dbms_output.put_line('Students: ' || v_total_stu || ' | Graded: ' 
                                || v_num_graded || ' Average: ' || round(v_score_graded/v_num_graded,2));
        end if;

        dbms_output.put_line('==============end======================');
    end loop;
end;
/

-- D2

declare
avg_salary number:=0;
salary number:=0;
row_count number:= 0;
begin
    for depart in (select department_name from departments) loop
        for empDepart in (select salary from employees where department = depart.department_name) loop
            salary := salary + empDepart.salary;
            row_count:= row_count + 1;
        end loop;
            avg_salary := salary / row_count;
            dbms_output.put_line( 'Average salary in '|| depart.department_name || '  is '|| round(avg_salary,2));
    end loop;
end;
/




declare 
    cursor cursor_avg(p_department varchar2, p_min_salary number) is
        select first_name || ' ' || last_name as full_name, salary, job_title from employees
            where department = p_department and salary > p_min_salary;

    v_staff_count number;
    avg_salary number;
    v_num_department number:=0;
    total_employees number:= 0;
begin
    for depart in (select department_name from departments) loop    

        select count(*), avg(salary) into v_staff_count, avg_salary from employees where department = depart.department_name;
        dbms_output.put_line('=================================START=============================================');
        if v_staff_count <>0 then
            dbms_output.put_line('Average salary: ' || round(avg_salary,2) || ' rwf in ' || depart.department_name);
            v_num_department :=0;

            for emp in cursor_avg(depart.department_name, avg_salary) loop
                v_num_department := v_num_department + 1;
                total_employees := total_employees + 1;
                dbms_output.put_line(emp.full_name ||' | ' ||emp.salary || ' rwf |  and  ' || round(emp.salary - avg_salary,1) || ' above average  ' || ' | Title: | ' || emp.job_title);
            end loop;
        else 
            dbms_output.put_line('No staff in (' ||depart.department_name || ') department');
        end if;
        dbms_output.put_line('=================================END=============================================');

    end loop;
    dbms_output.put_line('Total employees listed acrooss all departments: ' || total_employees);
end;
/

