-- function: fn_letter_grade
-- purpose: return the letter grade for a score.
-- params: p_score in number
-- returns: varchar2 or null
-- rules: r6
-- author: davy karl karuranga | id: 29197
create or replace function fn_letter_grade(p_score in number)
return varchar2 is
begin
    if p_score is null then return null;
    elsif p_score >= 90 then return 'A';
    elsif p_score >= 80 then return 'B';
    elsif p_score >= 70 then return 'C';
    elsif p_score >= 60 then return 'D';
    else return 'F';
    end if;
end;
/

-- function: fn_student_name
-- purpose: return a student's first and last name.
-- params: p_student_id in students.student_id%type
-- returns: varchar2 name or unknown student
-- rules: none
-- author: davy karl karuranga | id: 29197
create or replace function fn_student_name(p_student_id in students.student_id%type)
return varchar2 is
    v_name varchar2(250);
begin
    select first_name || ' ' || last_name into v_name
    from students where student_id = p_student_id;
    return v_name;
exception
    when no_data_found then return 'Unknown student';
end;
/

-- function: fn_seats_left
-- purpose: return capacity minus active enrollments.
-- params: p_course_id in courses.course_id%type
-- returns: number or null for missing course
-- rules: r3
-- author: davy karl karuranga | id: 29197
create or replace function fn_seats_left(p_course_id in courses.course_id%type)
return number is
    v_capacity courses.max_students%type;
    v_count number;
begin
    select max_students into v_capacity from courses where course_id = p_course_id;
    select count(*) into v_count from enrollments
    where course_id = p_course_id and status = 'Active';
    return v_capacity - v_count;
exception
    when no_data_found then return null;
end;
/

-- function: fn_student_average
-- purpose: return the average of graded scores.
-- params: p_student_id in students.student_id%type
-- returns: number, null if no graded scores
-- rules: r7
-- author: davy karl karuranga | id: 29197
create or replace function fn_student_average(p_student_id in students.student_id%type)
return number is
    v_average number;
begin
    select round(avg(score), 2) into v_average from enrollments
    where student_id = p_student_id and score is not null;
    return v_average;
end;
/

-- function: fn_can_enroll
-- purpose: validate an enrollment request in the required order.
-- params: p_student_id in students.student_id%type; p_course_id in courses.course_id%type
-- returns: varchar2 status message
-- rules: r1, r2, r3, r4
-- author: davy karl karuranga | id: 29197
create or replace function fn_can_enroll(
    p_student_id in students.student_id%type,
    p_course_id in courses.course_id%type
) return varchar2 is
    v_status students.status%type;
    v_gpa students.gpa%type;
    v_code courses.course_code%type;
    v_count number;
begin
    begin
        select status, gpa into v_status, v_gpa
        from students where student_id = p_student_id;
    exception when no_data_found then return 'STUDENT NOT FOUND';
    end;
    if v_status is null or v_status <> 'Active' then return 'STUDENT NOT ACTIVE'; end if;
    begin
        select course_code into v_code from courses where course_id = p_course_id;
    exception when no_data_found then return 'COURSE NOT FOUND';
    end;
    select count(*) into v_count from enrollments
    where student_id = p_student_id and course_id = p_course_id;
    if v_count > 0 then return 'ALREADY ENROLLED'; end if;
    if fn_seats_left(p_course_id) <= 0 then return 'COURSE FULL'; end if;
    if regexp_like(v_code, '^[^0-9]*5[0-9]{2}') and (v_gpa is null or v_gpa < 3) then
        return 'GPA TOO LOW';
    end if;
    return 'OK';
end;
/

select fn_letter_grade(87.3) as letter_grade from dual;
select student_id, fn_student_name(student_id) as student_name from students where rownum <= 5;
select course_id, course_code, fn_seats_left(course_id) as seats_left from courses where rownum <= 5;
select student_id, fn_student_average(student_id) as average_score from students where rownum <= 5;
select s.student_id, c.course_id, fn_can_enroll(s.student_id, c.course_id) as result
from students s cross join courses c where rownum = 1;
