-- =============================================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =============================================================

select s.first_name || ' ' || s.last_name as full_name,
count(e.score) as graded_courses,
round(avg(e.score), 1) as average_score,
max(e.score) as highest_score,
rank() over (order by avg(e.score) desc) as score_rank
from students s
join enrollments e on e.student_id = s.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name
having avg(e.score) >= 85
order by score_rank;

-- ===============================================
-- TASK A2: SQL PL/SQL Fundamentals (no cursors)
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- ===============================================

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

    dbms_output.put_line(v_code || '  | Credits: ' 
                        || v_credits || ' | Num Enrolled: ' || v_enrolled || ' | Fill rate: ' || v_fill_rate || ' | ' || v_status);
end loop;

dbms_output.put_line('Low Demand courses: ' || v_low_count);
dbms_output.put_line('Moderate Demand courses: ' || v_mod_count);
dbms_output.put_line('High Demand courses: ' || v_high_count);
end;
/



-- =======================================================
-- TASK B1: Implicit Cursors, SQL%ROWCOUNT AND SQL%FOUND
-- =======================================================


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

-- =======================================================
-- TASK B2: Implicit Cursors, SQL%NOTFOUND
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================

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

declare
v_student_id enrollments.STUDENT_ID%TYPE :=1050;
v_course_id enrollments.COURSE_ID%TYPE :=105;
begin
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
    -- SQL%ISOPEN always returns false for implicit cursors because Oracle automatically closes the cursor immediately after executing the DML statement.


-- =======================================================
-- TASK c1: Explicit Cursors and Cursor Attributes
--      OPEN, FETCH, CLOSE WITH %ROWTYPE;
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================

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

-- =======================================================
-- TASK C2: Explicit Cursors and Cursor Attributes
--              Cursor Attributes
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================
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
    -- %ROWCOUNT after the loop is 5, not the total number of employees, because it only counts the rows that have been fetched so far.
    close emp_salary;

    if emp_salary%isopen then
        dbms_output.put_line('Cursor state after closing: OPEN');
    else
        dbms_output.put_line('Cursor state after closing: Closed');
    end if;
end;
/


-- =======================================================
-- TASK D1: Cursor FOR Loops and Cursors with Parameters
--               Course Roster
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================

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

-- =======================================================
-- TASK D2: Cursor FOR Loops and Cursors with Parameters
--           Staff Above Their Department Average
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================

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

-- =======================================================
--          TASK E1: Cursor Variables
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================



declare
    class_gpa sys_refcursor;
    v_report varchar2(50):='INVALID'; 
    -- To get all four cases, we change v_report to eitehr HONOURS, PROBATION, NEW_INTAKE or anoterh thing, which was documented in the report 

    v_student_id  students.student_id%type;
    v_full_name   varchar2(101);
    v_gpa         students.gpa%type;
    v_enrollment_date students.enrollment_date%type;
begin
    if v_report = 'HONOURS' then
        open class_gpa for 
            select student_id, first_name || ' ' || last_name as full_name, gpa, enrollment_date from students where gpa>=3.7 order by gpa desc;
    elsif v_report= 'PROBATION' then
        open class_gpa for
            select student_id, first_name || ' ' || last_name as full_name, gpa, enrollment_date from students where gpa<3.0 order by gpa ;
    elsif v_report = 'NEW_INTAKE' then
        open class_gpa for
            select student_id, first_name || ' ' || last_name as full_name, gpa, enrollment_date from students where enrollment_date >= date '2024-09-01' order by enrollment_date desc;
    else
        dbms_output.put_line('Uknown report type');
    end if;

    if class_gpa%ISOPEN then
    loop
        fetch class_gpa into v_student_id,v_full_name,v_gpa,v_enrollment_date;
        exit when class_gpa%notfound;
        
        dbms_output.put_line(v_student_id || ' | ' || v_full_name || ' | ' || v_gpa || ' | ' || v_enrollment_date);
    end loop;
    dbms_output.put_line('Rows fetched: ' || class_gpa%rowcount || ' From '||v_report);

    close class_gpa;
    END IF;
end;
/

-- =======================================================
--          TASK F1: FOR UPDATE and WHERE CURRENT OF (Score Curve)
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================

declare
    v_count number:=0;
    v_new_grade enrollments.grade%type;
    v_new_score enrollments.score%type;

    cursor enrollments_grade is
        select * from enrollments where score < 80 and course_id=101 for update of score, grade;

begin
    for enroll in enrollments_grade loop

        v_count:=v_count+1;
        v_new_score := least(enroll.score + 3,100);

        case 
            when v_new_score >= 90 then
                v_new_grade:='A';
            when v_new_score >= 80 then
                v_new_grade:= 'B';
            when v_new_score >= 70 then
                v_new_grade:= 'C';
            when v_new_score >= 60 then
                v_new_grade:= 'D';
            else
                v_new_grade:= 'F';
        end case;


        update enrollments
        set score = v_new_score,
        grade = v_new_grade
        where current of enrollments_grade;


        dbms_output.put_line('Student ' || enroll.student_id || ': '||enroll.score || ' ('|| enroll.grade || ')  -> ' || v_new_score || ' ('|| v_new_grade || ')');
    end loop;

    dbms_output.put_line('Number of enrollments curved: ' || v_count);

    rollback;
    dbms_output.put_line('Changes rolledback');

    -- for update protects against lost updates meaning other sessions cannot change or delete these
    -- rows while we work on them, so the score we read is still the score we are updating.
    -- the locks are released when the processing ends
    -- commit would have made the curve permanent. That's why we chose rollback
end;
/

-- =======================================================
--    TASK G1: Computer Science Course Performance Report
-- Student: JURU Jean Lionel | ID: 20251SEN182
-- Student: UMUNYEHIRWE Aminah Jireh Jehovah | ID: 20251SEN247
-- =======================================================

declare
    v_enroll_course enrollments%rowtype;

    cursor comp_science is
        select * from courses where department='Computer Science' order by course_code;

    v_comp_science courses%rowtype;

    cursor course_cursor(p_course_id number) is
        select students.first_name || ' '||students.last_name as full_name,
        enrollments.score from enrollments join students on students.student_id = enrollments.student_id
        where enrollments.course_id=p_course_id
        order by students.first_name;

    
    v_enrolled number;
    v_graded number;
    v_sum number;
    v_max number;
    v_min number;
    v_average number;
    v_below_avg number;
    v_label varchar2(20);


    v_courses_completed number:=0;
    v_total_below_avg number:=0;
    v_best_avg number;
    v_best_course varchar2(50);


begin
    open comp_science;
    loop
        fetch comp_science into v_comp_science;
        exit when comp_science%notfound;

        v_courses_completed:=v_courses_completed +1;

        v_enrolled :=0;
        v_graded :=0;
        v_sum :=0;
        v_max :=null;
        v_min :=null;
        v_average :=null;
        v_below_avg :=0;


        for enr in course_cursor(v_comp_science.course_id) loop
            v_enrolled:= v_enrolled + 1;

            if enr.score is not null then
                v_graded:= v_graded +1;
                v_sum := v_sum+enr.score;

                if v_min is null or enr.score < v_min then
                    v_min := enr.score;
                end if;

                if v_max is null or  enr.score > v_max then
                    v_max:= enr.score;
                end if;
            end if;
        end loop;

        if v_graded > 0 then
            v_average:= v_sum/v_graded;
        end if;


        case
            when v_graded = 0 then
                v_label:= 'No results yet';
            when v_average >= 85 then
                v_label:= 'Strong';
            when v_average >= 75 then
                v_label:= 'Satisfactory';
            else
                v_label:= 'Needs Attention';
        end case;

        if v_graded >0 and (v_average>v_best_avg or v_best_avg is null ) then
            v_best_avg:=v_average;
            v_best_course:=v_comp_science.course_code || ' - ' || v_comp_science.course_name;
        end if;

        
        dbms_output.put_line( v_comp_science.course_code || ' - ' || v_comp_science.course_name );
        dbms_output.put_line('Instructor: ' || v_comp_science.instructor);
        dbms_output.put_line('Enrolled: ' || v_enrolled || ' of ' || v_comp_science.max_students
                            || ' | Graded: ' || v_graded);
        dbms_output.put_line('Min: ' || v_min|| ' | Max: ' || v_max || ' | Average: ' || round(v_average,2));
        dbms_output.put_line('Label: ' || v_label);

        if v_graded > 0 then
            dbms_output.put_line('Below average:');
            for v_enr in course_cursor(v_comp_science.course_id) loop

                if  v_enr.score < v_average then
                    v_below_avg := v_below_avg + 1;
                    dbms_output.put_line('  - ' || v_enr.full_name || ' (' || v_enr.score || ')');
                end if;
            end loop;
            if v_below_avg = 0 then
                dbms_output.put_line('none');
            end if;
            v_total_below_avg := v_total_below_avg + v_below_avg;
        end if;
    end loop;
    close comp_science;

    dbms_output.put_line('Courses processed: ' || v_courses_completed);
    dbms_output.put_line('Highest average: ' || v_best_course || ' (' || round(v_best_avg,2) || ')');
    dbms_output.put_line('Below average students: ' || v_total_below_avg);

end;
/

