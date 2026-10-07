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
select * from students;
select * from courses;
select * from enrollments;

declare
    cursor cursor_courses(p_course_id number) is
        select students.first_name || ' '|| students.last_name as full_name, 
                enrollments.grade, enrollments.score 
                from enrollments 
                join enrollments.student_id = students.student_id
                where enrollments.course_id = p_course_id
                order by enrollments.score desc;
begin
    
end;
/