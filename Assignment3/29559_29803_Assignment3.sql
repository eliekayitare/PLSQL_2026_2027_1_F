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

-- Section D: Cursor FOR Loops and Cursors with Parameters

-- Task D1:  Course Roster.
-- ID: 29559  | ID: 29803
-- =========================================
set serveroutput on
declare
    v_total_student number:=0;
    v_num_graded number:=0;
    v_score_graded number:=0;
    cursor cur_courses(p_course_id number) is
        select s.first_name || ' '|| s.last_name as full_name, 
                e.grade, e.score 
                from enrollments e
                join students s on e.student_id = s.student_id
                where e.course_id = p_course_id
                order by e.score desc;
begin
    for course in (select course_id, course_name from courses where course_id in(101,103,110)) loop
        dbms_output.put_line('====================================');
        dbms_output.put_line('Course Name: '|| course.course_name || '  Course ID: ' || course.course_id);
        for v_student in cur_courses(course.course_id) loop
            v_total_student:=  v_total_student+1;
            if v_student.score is null then
                dbms_output.put_line(v_student.full_name || ' Not yet graded');
            else
                v_num_graded := v_num_graded + 1;
                v_score_graded := v_score_graded + v_student.score;
                dbms_output.put_line('Name: ' || v_student.full_name || ' | score: ' || v_student.score || ' | grade ' || v_student.grade);
            end if;
        end loop;
        if v_total_student = 0 then
            dbms_output.put_line('No students enrolled');
        else 
            dbms_output.put_line('Students: ' || v_total_student || ' | Graded: '  || v_num_graded || ' Average: ' || round(v_score_graded/v_num_graded,2));
        end if;
        dbms_output.put_line('====================================');
    end loop;
end;
/

-- Task D2: Staff Above Their Department Average.
-- ID: 29559  | ID: 29803
-- =========================================
set serveroutput on
declare 
    cursor cur_avg(p_department varchar2, p_min_salary number) is
        select first_name || ' ' || last_name as full_name, salary, job_title from employees where department = p_department and salary > p_min_salary;
    v_staff_count number;
    avg_salary number;
    v_num_department number:=0;
    total_employees number:= 0;
begin
    for depart in (select department_name from departments) loop    
        select count(*), avg(salary) into v_staff_count, avg_salary from employees where department = depart.department_name;
        dbms_output.put_line('-------------------------------------------');
        if v_staff_count <>0 then
            dbms_output.put_line('Average salary: ' || round(avg_salary,2) || ' rwf in ' || depart.department_name);
            v_num_department :=0;

            for emp in cur_avg(depart.department_name, avg_salary) loop
                v_num_department := v_num_department + 1;
                total_employees := total_employees + 1;
                dbms_output.put_line(emp.full_name ||' | ' ||emp.salary || ' rwf |  and  ' || round(emp.salary - avg_salary,1) || ' above average  ' || ' | Title: | ' || emp.job_title);
            end loop;
        else 
            dbms_output.put_line('No staff in (' ||depart.department_name || ') department');
        end if;
        dbms_output.put_line('-------------------------------------------');

    end loop;
    dbms_output.put_line('Total employees listed acrooss all departments: ' || total_employees);
end;
/

-- Section E:Cursor Variables

-- Task E1: One Cursor, Three Reports.
-- ID: 29559  | ID: 29803
-- =========================================
set serveroutput on
declare
    v_grad           sys_refcursor;
    v_report       varchar2(30) := 'HONOURS'; -- Options: 'HONOURS', 'PROBATION', 'NEW_INTAKE', 'UNKNOWN'
    v_student_id   STUDENTS.student_id%TYPE;
    v_full_name    varchar2(100);
    v_gpa          STUDENTS.gpa%TYPE;
    v_enroll_date  STUDENTS.enrollment_date%TYPE;
    v_row_counter  number := 0;
begin
    dbms_output.put_line('----------------------------------------');
    dbms_output.put_line('Generating Report Type: ' || v_report);
    dbms_output.put_line('----------------------------------------');
    if v_report = 'HONOURS' then
        open v_grad for 
   select student_id, first_name || ' ' || last_name, gpa, enrollment_date from STUDENTS where gpa >= 3.7 order by gpa DESC;           
  elsif v_report = 'PROBATION' then
  open v_grad for
   select student_id, first_name || ' ' || last_name, gpa, enrollment_date from STUDENTS where gpa < 3.0 order by gpa asc;        
    elsif v_report = 'NEW_INTAKE' then
    open v_grad for
    select student_id, first_name || ' ' || last_name, gpa, enrollment_date from STUDENTS where enrollment_date >= DATE '2024-09-01' order by enrollment_date DESC;
    else
        dbms_output.put_line('Unknown report type');
        return;
    end if;
    loop
        fetch v_grad into v_student_id, v_full_name, v_gpa, v_enroll_date;
        exit when v_grad%NOTFOUND;
        
        v_row_counter := v_row_counter + 1;
        dbms_output.put_line(v_row_counter || '. ID: ' || v_student_id || ' | ' || RPAD(v_full_name, 18) ||  ' | GPA: ' || NVL(TO_CHAR(v_gpa, '999.9'), 'N/A') ||  ' | Enrolled: ' || TO_CHAR(v_enroll_date, 'DD-MON-YYYY'));
    end loop;
    dbms_output.put_line('--------------------------------------------------');
    dbms_output.put_line('Total Rows Printed via %ROWCOUNT: ' || v_grad%ROWCOUNT);   
    close v_grad;
end;
/

-- Section F: FOR UPDATE and WHERE CURRENT OF

-- Task F1: Score Curve for Introduction to Programming. 
-- ID: 29559  | ID: 29803
-- =========================================
set serveroutput on
declare
    v_count number:=0;
    v_new_grade enrollments.grade%type;
    v_new_score enrollments.score%type;
    cursor e_grade is
        select * from enrollments where score < 80 and course_id=101 for update of score, grade;
begin
    for enroll in e_grade loop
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
        where current of e_grade;
        dbms_output.put_line('Student ' || enroll.student_id || ': '||enroll.score || ' ('|| enroll.grade || ')  ------- ' || v_new_score || ' ('|| v_new_grade || ')');
    end loop;

    dbms_output.put_line('Number of enrollments curved: ' || v_count);

    rollback;
    dbms_output.put_line('Changes rolledback');
    end;
    /
    
    -- Section G: Combined Challenges

    -- Task G1: Student Performance Report.
    -- ID: 29559  | ID: 29803
    -- =========================================
    set serveroutput on
declare
    -- Outer explicit cursor over Computer Science courses
    cursor c_cs_courses is
        select course_id, course_code, course_name, instructor, max_students
        from courses
        where department = 'Computer Science'
        order by course_code asc;

    -- Inner parameterized cursor
    cursor c_enrollments (p_course_id courses.course_id%type) is
        select s.first_name || ' ' || s.last_name as student_name, e.score
        from enrollments e, students s
        where e.student_id = s.student_id
          and e.course_id = p_course_id;

    v_course c_cs_courses%rowtype;

    type t_student_score is record (
        student_name varchar2(100),
        score number
    );
    type t_student_list is table of t_student_score index by pls_integer;
    v_students t_student_list;

    -- Per-course counters
    v_total_enrolled number;
    v_graded_count number;
    v_sum_score number;
    v_min_score number;
    v_max_score number;
    v_avg_score number;
    v_perf_label varchar2(30);

    -- global department counts
    v_courses_processed number := 0;
    v_highest_avg_score number := -1;
    v_top_course_code courses.course_code%type;
    v_top_course_name courses.course_name%type;
    v_total_below_avg number := 0;
begin
    dbms_output.put_line('---------------------------------------------------------------');
    dbms_output.put_line('           COMPUTER SCIENCE DEPARTMENT - COURSE PERFORMANCE Results');          
    dbms_output.put_line('---------------------------------------------------------------');

    open c_cs_courses;
    loop
        fetch c_cs_courses into v_course;
        exit when c_cs_courses%notfound;

        v_courses_processed := v_courses_processed + 1;
        v_total_enrolled    := 0;
        v_graded_count      := 0;
        v_sum_score         := 0;
        v_min_score         := null;
        v_max_score         := null;
        v_avg_score         := null;
        v_students.delete;  -- Clear previous course's student list

        -- loop through course enrollments
        for rec in c_enrollments(v_course.course_id) loop
            v_total_enrolled := v_total_enrolled + 1;
            v_students(v_total_enrolled).student_name := rec.student_name;
            v_students(v_total_enrolled).score        := rec.score;

            if rec.score is not null then
                v_graded_count := v_graded_count + 1;
                v_sum_score    := v_sum_score + rec.score;

                if v_min_score is null or rec.score < v_min_score then
                    v_min_score := rec.score;
                end if;

                if v_max_score is null or rec.score > v_max_score then
                    v_max_score := rec.score;
                end if;
            end if;
        end LOOP;

        -- Evaluate course performance label based on average score
        if v_graded_count > 0 then
            v_avg_score := round(v_sum_score / v_graded_count, 2);

            case 
                when v_avg_score >= 85.0 then
                    v_perf_label := 'Strong';
                when v_avg_score >= 75.0 then
                    v_perf_label := 'Satisfactory';
                else
                    v_perf_label := 'Needs Attention';
            end case;

            if v_avg_score > v_highest_avg_score then
                v_highest_avg_score := v_avg_score;
                v_top_course_code   := v_course.course_code;
                v_top_course_name   := v_course.course_name;
            end if;
        else
            v_perf_label := 'No results yet';
        end if;

        -- Print course details
        dbms_output.put_line('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        dbms_output.put_line('Instructor: ' || v_course.instructor);
        dbms_output.put_line('Enrollment: ' || v_total_enrolled || '/' || v_course.max_students || 
                             ' | Graded: ' || v_graded_count);
        
        if v_graded_count > 0 then
            dbms_output.put_line('Score Stats -> Min: ' || to_char(v_min_score, 'FM990.0') || 
                                 ' | Max: ' || to_char(v_max_score, 'FM990.0') || 
                                 ' | Avg: ' || to_char(v_avg_score, 'FM990.00'));
            dbms_output.put_line('Performance Rating: ' || v_perf_label);

            dbms_output.put_line('Students scoring below course average (' || to_char(v_avg_score, 'FM990.00') || '):');
            declare
                v_has_below boolean := false;
            begin
                for idx in 1..v_students.count loop
                    if v_students(idx).score is not null and v_students(idx).score < v_avg_score then
                        v_has_below := true;
                        v_total_below_avg := v_total_below_avg + 1;
                        dbms_output.put_line('   * ' || rpad(v_students(idx).student_name, 22) || 
                                             ' | Score: ' || to_char(v_students(idx).score, 'FM990.0'));
                    end if;
                end loop;

                if not v_has_below then
                    dbms_output.put_line('   (None - all graded students scored at or above average)');
                end if;
            end;
        else
            dbms_output.put_line('Performance Rating: ' || v_perf_label || ' (No graded data available)');
        end if;

        dbms_output.put_line('--------------------------------------------------------------------------------');
    end loop;
    close c_cs_courses;

    -- Final department summary
    dbms_output.put_line('DEPARTMENT SUMMARY');
    dbms_output.put_line('Total CS Courses Processed:       ' || v_courses_processed);
    if v_highest_avg_score >= 0 then
        dbms_output.put_line('Highest Average Score Course:     ' || v_top_course_code || ' (' || 
                             v_top_course_name || ') with Avg: ' || to_char(v_highest_avg_score, 'FM990.00'));
    else
        dbms_output.put_line('Highest Average Score Course:     None graded');
    end if;
    dbms_output.put_line('Total Below-Average Students:     ' || v_total_below_avg);
    dbms_output.put_line('---------------------------------------------------------------');
end;
/