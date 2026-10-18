-- ===========================================
-- TASK A1: SQL Recap
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Combine each student's graded results to compare averages, highest scores, and ranks.
select 
s.first_name || ' ' || s.last_name as fullname,
count(e.enrollment_id) as graded_courses,
round(avg(e.score),1) as average_score,
max(e.score) as highest_score,
rank() over (order by avg(e.score) desc) as score_rank
from students s
join enrollments e on e.student_id=s.student_id
where e.score is not null
group by s.student_id, s.first_name, s.last_name
having avg(e.score) >=85
order by score_rank; 















-- ===========================================
-- TASK A2: PL/SQL Fundamentals (no cursors)
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Check the selected courses one by one and classify how full each course is.
declare
v_course_code courses.course_code%type;
v_credits courses.credits%type;
v_max_students courses.max_students%type;
v_enrolled number;
v_fill_rate number;
v_label varchar2(20);
v_low_count number := 0;
v_moderate_count number := 0;
v_high_count number := 0;

begin

for v_course_id in 101..115 loop
-- Get the course details and count its enrollments before calculating the fill rate.
select course_code, credits, max_students
into v_course_code, v_credits, v_max_students
from courses
where course_id = v_course_id;

select count(*) into v_enrolled
from enrollments
where course_id = v_course_id;

v_fill_rate := round(v_enrolled / v_max_students * 100, 1);
-- Use the fill rate to choose a demand label, then count the course under that label.
v_label := 
    case 
        when v_fill_rate < 20 then 'Low Demand'
        when v_fill_rate < 50 then 'Moderate Demand'
        else 'High demand'
    end;
dbms_output.put_line(v_course_code || ' | Credits: ' || v_credits || ' |  Enrolled ' || v_enrolled || '/' || v_max_students || ' | Fill rate: ' || v_fill_rate || '% ' || v_label);

if v_label = 'Low Demand' then
v_low_count := v_low_count + 1;
elsif v_label = 'Moderate Demand' then 
v_moderate_count := v_moderate_count + 1;
else
v_high_count := v_high_count +1;
end if;
end loop;

dbms_output.put_line('Low demand: ' || v_low_count);
dbms_output.put_line('Moderate demand: ' || v_moderate_count);
dbms_output.put_line('High demand: ' || v_high_count);





end;
/












-- ===========================================
-- TASK B1: SQL%ROWCOUNT and SQL%FOUND
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Update scored enrollments in Mathematics courses and report whether rows changed.
begin 

update ENROLLMENTS
set status = 'Completed'
where score is not null
and course_id in (
    select course_id
    from courses
    where department = 'Mathematics'
);


if sql%found then
dbms_output.put_line(sql%rowcount || ' enrollment(s) marked as completed');
else
dbms_output.put_line('No enrollments updated');
end if;

-- ROLLBACK restores the lab data; COMMIT would make this update permanent.
rollback;
dbms_output.put_line('Changed rolled back');

end;
/





















-- ===========================================
-- TASK B2: SQL%NOTFOUND
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================



-- Try deleting two sample enrollments to show how SQL%NOTFOUND detects a missing row.
-- Each delete is rolled back so the examples leave no permanent change.
declare
v_course_id enrollments.COURSE_ID%TYPE := 999;
v_student_id enrollments.STUDENT_ID%TYPE := 1050;

begin

delete from ENROLLMENTS where STUDENT_ID=v_student_id and COURSE_ID=v_course_id;

if sql%notfound then
DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else 
DBMS_OUTPUT.PUT_LINE('Enrollment removed');
end if;

-- ROLLBACK restores the lab data; COMMIT would make this delete permanent.
rollback;


end;
/




declare
v_course_id enrollments.COURSE_ID%TYPE := 105;
v_student_id enrollments.STUDENT_ID%TYPE := 1050;

begin

delete from ENROLLMENTS where STUDENT_ID=v_student_id and COURSE_ID=v_course_id;

if sql%notfound then
DBMS_OUTPUT.PUT_LINE('No enrollment found for student ' || v_student_id || ' in course ' || v_course_id);
else 
DBMS_OUTPUT.PUT_LINE('Enrollment removed');
end if;

-- ROLLBACK restores the lab data; COMMIT would make this delete permanent.
rollback;


end;
/



-- sql%isopen always returns FALSE in implicit cursor becuse oracle opens it manages it 
-- and closes it when running the query or command, and hence by the time our code that 
-- checks if it is open, the actual qury will have finished or not yet run, becuaseu the 
-- cursor is only open when the query is running itself in the query code but not elsewhere 
-- in the code block, hence the code always finds it already closed 



















-- ===========================================
-- TASK C1: Explicit Cursor with OPEN-FETCH-CLOSE
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================
-- List the target cohort in GPA order and total their GPAs while fetching each student.
declare 

cursor c_cohort is
select student_id,
first_name || ' ' || last_name as full_name,
email,
gpa
from students
where enrollment_date = date '2024-09-01'
order by gpa desc;

v_student c_cohort%rowtype;
v_count number := 0;
v_gpa_total number := 0;
v_line_num number := 0;

begin

open c_cohort;

-- Fetch and print rows until the cursor has no more students.
loop
fetch c_cohort into v_student;
exit when c_cohort%notfound;

v_line_num := v_line_num + 1;
dbms_output.put_line(v_line_num || '. ' || v_student.full_name || ' (' || v_student.student_id || ') | ' || v_student.email || ' | GPA ' || v_student.gpa);

v_count := v_count + 1;
v_gpa_total := v_gpa_total + v_student.gpa;

end loop;

close c_cohort;

dbms_output.put_line('Total Students: ' || v_count);
if v_count > 0 then
dbms_output.put_line('Average GPA: ' || round(v_gpa_total/ v_count, 2));
else
dbms_output.put_line('Average GPA: N/A (no students in this cohort)');
end if;

exception
    when others then
        if c_cohort%isopen then
            close c_cohort;
        end if;
        raise;

end;
/





























-- ===========================================
-- TASK C2: Cursor Attributes
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Check the cursor's state as it opens and closes, and stop fetching after five employees.
declare

cursor c_employees is
select employee_id, first_name, last_name, salary
from EMPLOYEES
order by salary desc;

v_emp c_employees%rowtype;

begin

if c_employees%isopen then 
DBMS_OUTPUT.PUT_LINE('Conter state before open is Open');
else
DBMS_OUTPUT.PUT_LINE('Conter state before open is Closed');
end if;

open c_employees;

if c_employees%isopen then 
DBMS_OUTPUT.PUT_LINE('Conter state after open is Open');
else
DBMS_OUTPUT.PUT_LINE('Conter state after open is Closed');
end if;


loop
fetch c_employees into v_emp;
exit when c_employees%notfound;

DBMS_OUTPUT.PUT_LINE(c_employees%rowcount || '- '|| v_emp.first_name || ' ' || v_emp.last_name || ' Salary: -  FRW ' || v_emp.salary );

exit when c_employees%rowcount >= 5;
end loop;


-- The loop stops after five fetches, so %ROWCOUNT counts those fetched rows, not every employee in the table.
DBMS_OUTPUT.PUT_LINE('Row count after fetch: ' || c_employees%rowcount);

close c_employees;

if c_employees%isopen then 
DBMS_OUTPUT.PUT_LINE('Conter state after close is Open');
else
DBMS_OUTPUT.PUT_LINE('Conter state after close is Closed');
end if;

exception
    when others then
        if c_employees%isopen then
            close c_employees;
        end if;
        raise;


end;
/




























-- ===========================================
-- TASK D1: Cursor FOR Loops and Cursors with Parameters
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Process each chosen course, using its ID to list and summarize its students.
declare 

-- -- this cursor will help in the later code to print the course name before the list of top students enrolled in that course
cursor c_courses is
select course_id, course_name
from courses
where course_id in (101, 103, 110)
order by course_id;

cursor c_students_of_course(p_course_id number) is
select s.first_name || ' ' || s.last_name as full_name,
e.score,
e.grade from ENROLLMENTS e
join STUDENTS s on e.STUDENT_ID=s.student_id
where e.COURSE_ID = p_course_id
order by e.score desc nulls last;

v_students number;
v_graded number;
v_score_total number;

begin

for c in c_courses loop
    -- Start fresh totals for this course.
    v_students := 0;
    v_graded := 0;
    v_score_total := 0;

    dbms_output.put_line('==== ' || c.course_name || ' (' || c.course_id || ') ======'  );

    for s in c_students_of_course(c.course_id) loop
        -- Count every enrollment, but include only scored students in the average.
        v_students := v_students + 1;
        if s.score is null then
            dbms_output.put_line(s.full_name || ' | Not graded');
        else
            dbms_output.put_line(s.full_name || ' | Score: ' || s.score || ' | Grade: ' || s.grade);
            v_graded := v_graded + 1;
            v_score_total := v_score_total + s.score;
        end if;
    end loop;
    dbms_output.put_line('');
    if v_students = 0 then 
        dbms_output.put_line('No students enrolled');
    else
        dbms_output.put_line('Students: ' || v_students || ' | Graded: ' || v_graded);
        if v_graded > 0 then
            dbms_output.put_line('Average: ' || round(v_score_total/v_graded, 2)); 
        else
        dbms_output.put_line('No average since there are is no graded');
        end if;
    end if;
    -- empty line to see empty line after each course
    dbms_output.put_line('');

end loop;


end;
/


















































-- ===========================================
-- TASK D2: Staff Above Their Department Average
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Find each department's average salary, then list and count employees earning more.
declare 

cursor c_departments is 
select department_name
from DEPARTMENTS
order by DEPARTMENT_NAME;


cursor c_above_avg (p_department employees.department%type, p_min_salary employees.salary%type) is 
select first_name, last_name, salary
from EMPLOYEES
where DEPARTMENT = p_department
and salary > p_min_salary;

v_avg_salary number;
v_employees_in_dept number;
v_total_employees number := 0;

begin

for d in c_departments loop
    DBMS_OUTPUT.PUT_LINE('--- ' || d.department_name || ' ---');
    select avg(salary) into v_avg_salary from employees where DEPARTMENT=d.department_name;

    -- A department with no employees has no average salary to compare against.
    if v_avg_salary is null then 
        DBMS_OUTPUT.PUT_LINE('No staff in this department ');
    else
        DBMS_OUTPUT.PUT_LINE('Average Salary: ' || round(v_avg_salary, 2));

        v_employees_in_dept := 0;

        for e in c_above_avg(d.department_name, v_avg_salary) loop
            DBMS_OUTPUT.PUT_LINE(e.first_name || ' ' ||e.last_name || ' | Salary: ' || e.salary || ' | Above average by ' || round(e.salary - v_avg_salary,2));

            v_employees_in_dept := v_employees_in_dept + 1;
            v_total_employees := v_total_employees + 1;
            
        end loop;
        if v_employees_in_dept = 0 then
            DBMS_OUTPUT.PUT_LINE('No employees above the average');
        else
            DBMS_OUTPUT.PUT_LINE('Employees over average in this dept: ' || v_employees_in_dept);
        end if;
    end if;
    
end loop;

DBMS_OUTPUT.PUT_LINE('');
DBMS_OUTPUT.PUT_LINE('Total employees listed: ' || v_total_employees);




end;
/







































-- ===========================================
-- TASK E1: One Cursor, Three Reports (SYS_REFCURSOR)
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Choose one student report, open a shared ref cursor for its query, then print its rows.




declare

v_cursor sys_refcursor;

v_report varchar2(20) := 'NEW_INTAKE';


v_student_id students.STUDENT_ID%TYPE;
v_full_name varchar2(100);
v_gpa students.GPA%TYPE;
v_enrollment_date students.ENROLLMENT_DATE%TYPE;

begin

DBMS_OUTPUT.PUT_LINE('===== Report: ' || v_report || ' =====');

-- The report name selects which query supplies rows to the same cursor.
if v_report = 'HONOURS' then
    open v_cursor for 
        select student_id, first_name || ' ' || last_name, gpa, enrollment_date
        from STUDENTS
        where gpa >= 3.7
        order by gpa desc;
elsif v_report = 'PROBATION' then 
    open v_cursor for
        select student_id, first_name || ' ' || last_name, gpa, enrollment_date
        from STUDENTS
        where gpa < 3.0
        order by gpa asc;
elsif v_report = 'NEW_INTAKE' then 
    open v_cursor for 
    select student_id, first_name || ' ' || last_name, gpa, enrollment_date
    from STUDENTS
    where ENROLLMENT_DATE >= date '2024-09-01'
    order by ENROLLMENT_DATE desc;
else
    DBMS_OUTPUT.PUT_LINE('Unknown report type');
end if;


if v_cursor%isopen then
    -- Fetch the selected report's rows and close the cursor when finished.
    loop 
        fetch v_cursor into v_student_id, v_full_name, v_gpa, v_enrollment_date;
        exit when v_cursor%notfound;

        DBMS_OUTPUT.PUT_LINE(v_student_id || ' | ' || v_full_name || ' | GPA ' || v_gpa || ' | ' || to_char(v_enrollment_date, 'DD-MON-YYYY'));
    end loop;

    DBMS_OUTPUT.PUT_LINE('Row fetched: ' || v_cursor%rowcount);

    close v_cursor;
end if;

exception
    when others then
        -- Close the cursor if an error occurs, then let the error reach the caller.
        if v_cursor%isopen then
            close v_cursor;
        end if;
        raise;



end;
/




































-- ===========================================
-- TASK F1: Score Curve for Introduction to Programming
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Add three points to low scores in course 101, recalculate grades, and roll back the trial.

declare

    cursor c_curve is
        select enrollment_id, student_id, score, grade
        from ENROLLMENTS
        where COURSE_ID = 101
        and score is not null
        and score < 80
        order by score 
        for update of score, grade;
    
    v_new_score enrollments.score%type;
    v_new_grade enrollments.grade%TYPE;
    v_curved number := 0;

begin
    -- Lock qualifying rows so each score can be updated safely through the cursor.
    for r in c_curve loop
        -- Cap the adjusted score at 100 before assigning its new letter grade.
        v_new_score := LEAST(r.score + 3, 100);

        v_new_grade := 
            case
                when v_new_score >= 90 then 'A'
                when v_new_score >= 80 then 'B'
                when v_new_score >= 70 then 'C'
                when v_new_score >= 60 then 'D'
                else 'F'
            end;

        update ENROLLMENTS
        set SCORE = v_new_score,
            grade = v_new_grade
        where current of c_curve;

        DBMS_OUTPUT.PUT_LINE('Student' || r.student_id || ': ' || r.score || ' (' || r.grade || ')  -> ' || v_new_score || ' (' || v_new_grade || ')');
        v_curved := v_curved + 1;
    end loop;
DBMS_OUTPUT.PUT_LINE('Enrollments curved: ' || v_curved);

-- ROLLBACK restores the lab scores; COMMIT would make the adjusted scores permanent.
rollback;

DBMS_OUTPUT.PUT_LINE('Changes rolled back');


    -- FOR UPDATE protects against another session changing (or deleting) these
    -- rows between the moment we read them and the moment we update them: it
    -- locks them as soon as the cursor opens, so a second session that tries
    -- to update them has to wait. Without it, two sessions could both read the
    -- same score and one could overwrite the other's change (a lost update).
    -- The locks are released when the transaction ends, at COMMIT or ROLLBACK.
    -- Closing the cursor does not release them.

exception
    when others then
        rollback;
        raise;


end;
/




























-- ===========================================
-- TASK G1: Computer Science Course Performance Report
-- Student: Mpano Benjamin & Rwigamaba Irakoze Corban | ID: 20251SEN254 & 20251SEN283
-- ===========================================

-- Summarize each Computer Science course, identify below-average students, and track the top average.


declare

    cursor c_cs_courses is
        select course_id, course_code, course_name, instructor, max_students
        from courses 
        where DEPARTMENT = 'Computer Science'
        order by course_code;

    cursor c_enrollments (p_course_id enrollments.course_id%type) is
        select s.first_name || ' ' || s.last_name as full_name, e.score
        from ENROLLMENTS e
        join STUDENTS s on s.STUDENT_ID = e.STUDENT_ID
        where e.COURSE_ID = p_course_id
        order by e.SCORE;

    v_course c_cs_courses%rowtype;

    v_enrolled number;
    v_graded number;
    v_total number;

    v_min ENROLLMENTS.SCORE%TYPE;
    v_max ENROLLMENTS.SCORE%TYPE;
    v_avg number;
    v_label varchar2(20);
    v_below number;

    v_courses_processed number := 0;
    v_total_below number := 0;
    v_best_avg number;
    v_best_code courses.COURSE_CODE%TYPE;
    v_best_name courses.COURSE_NAME%TYPE;

begin
    open c_cs_courses;

    -- Process courses one by one and reset course-specific totals for each one.
    loop 
        fetch c_cs_courses into v_course;
        exit when c_cs_courses%notfound;

        v_courses_processed := v_courses_processed + 1;

        v_enrolled := 0;
        v_graded := 0;
        v_total := 0;
        v_min := null;
        v_max := null;
        v_below := 0;


        -- Use scored enrollments for score statistics; keep all rows in the enrollment count.
        for r in c_enrollments(v_course.course_id) loop
            v_enrolled := v_enrolled + 1;
            if r.score is not null then
                v_graded := v_graded + 1;
                v_total := v_total + r.score;

                if v_min is null or r.score < v_min then
                    v_min := r.score;
                end if;
                if v_max is null or r.score > v_max then
                    v_max := r.score;
                end if;
            end if;
        end loop;


        -- Calculate the average only when at least one enrollment has a score.
        if v_graded > 0 then 
            v_avg := v_total / v_graded;
        else
            v_avg := null;
        end if;

        v_label := 
            case 
                when v_avg is null then 'No results yet'
                when v_avg >= 85 then 'Strong'
                when v_avg >= 75 then 'Satisfactory'
                else 'Needs Attention'
            end;

        DBMS_OUTPUT.PUT_LINE('===== ' || v_course.course_code || ' - ' ||
                             v_course.course_name || ' =====');
        DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_course.instructor);
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || v_enrolled || ' / ' || v_course.max_students);
        DBMS_OUTPUT.PUT_LINE('Graded: ' || v_graded);

        IF v_graded > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Min: ' || v_min || ' | Max: ' || v_max ||
                                 ' | Average: ' || ROUND(v_avg, 2));
        ELSE
            DBMS_OUTPUT.PUT_LINE('Min / Max / Average: N/A');
        END IF;
        DBMS_OUTPUT.PUT_LINE('Label: ' || v_label);

        -- Make a second pass to list students whose scores are below this course's average.
        if v_graded > 0 then 
            DBMS_OUTPUT.PUT_LINE('Students below the course average: ');
        for r in c_enrollments(v_course.course_id) loop
            if r.score is not null and r.score < v_avg then 
                DBMS_OUTPUT.PUT_LINE('   - ' || r.full_name || ' (' || r.score || ')');
                v_below := v_below + 1;
            end if;
        end loop;

        if v_below = 0 then
            DBMS_OUTPUT.PUT_LINE('  None');
        end if;

        v_total_below := v_total_below + v_below;

        -- Keep the course with the highest average seen so far.
        if v_best_avg is null or v_avg > v_best_avg then
            v_best_avg := v_avg;
            v_best_code := v_course.course_code;
            v_best_name := v_course.course_name;
        end if;
    end if;

    DBMS_OUTPUT.PUT_LINE('');
    end loop;

    close c_cs_courses;

    DBMS_OUTPUT.PUT_LINE('========== SUMMARY ==========');
    DBMS_OUTPUT.PUT_LINE('Courses processed: ' || v_courses_processed);
    IF v_best_code IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('Highest average: ' || v_best_code || ' - ' ||
                             v_best_name || ' (' || ROUND(v_best_avg, 2) || ')');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Highest average: N/A (no graded scores)');
    END IF;
    DBMS_OUTPUT.PUT_LINE('Total below-average students: ' || v_total_below);

exception
    when others then 
    -- Release the course cursor if an error interrupts processing.
    IF c_cs_courses%ISOPEN THEN
            CLOSE c_cs_courses;
        END IF;
        RAISE;


end;
/

