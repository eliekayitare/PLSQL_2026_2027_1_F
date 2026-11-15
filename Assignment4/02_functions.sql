-- ===========================================
-- PHASE 1: Helper functions
-- Script  : 02_functions.sql
-- Order   : fn_seats_left must exist before fn_can_enroll (it is called there)
-- ===========================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

create or replace function fn_letter_grade (p_score in number) return varchar2 is
begin
    return case
        when p_score is null then null
        when p_score >= 90 then 'A'
        when p_score >= 80 then 'B'
        when p_score >= 70 then 'C'
        when p_score >= 60 then 'D'
        else 'F'
    end;
end;
/


-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 ('First Last'), or 'Unknown student' when the
--           student does not exist
-- Rules   : none (helper used in messages)
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

create or replace function fn_student_name (p_student_id in students.student_id%type) return varchar2 is
v_name varchar2(150);
begin
    select first_name || ' ' || last_name into v_name
    from students
    where student_id = p_student_id;
    
    return v_name;
exception
    when no_data_found then
        return 'Unknown student';
end;
/


-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments), or NULL when
--           the course does not exist
-- Rules   : R3
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================


create or replace function fn_seats_left (p_course_id in courses.course_id%type) return number is
v_max courses.max_students%type;
v_active number;

begin
    select max_students
    into v_max
    from courses
    where course_id = p_course_id;
    
    select count(*)
    into v_active
    from enrollments
    where course_id = p_course_id and status = 'Active';
    
    return v_max - v_active;
    
exception
    when no_data_found then
        return null;
    
end fn_seats_left;
/
    




-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of the graded scores of one student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimal places, or NULL when the student
--           has no graded course (AVG over no rows gives NULL)
-- Rules   : R7 (the average that the GPA is based on)
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

create or replace function fn_student_average (p_student_id in students.student_id%type) return number is
v_avg number;
begin
select round(avg(score),2)
    into v_avg
    from enrollments
    where student_id = p_student_id
    and score is not null;

return v_avg;

end fn_student_average;
/





-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : tells whether a student may enroll in a course; returns the
--           first rule that fails, checked in the order listed below
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK', 'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED', 'COURSE FULL',
--           'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================






create or replace function fn_can_enroll (p_student_id in students.student_id%type, p_course_id in courses.course_id%type) return varchar2 is

c_min_gpa_advanced constant number := 3.0;
c_advanced_level constant varchar2(1) := '5';

v_status students.status%type;
v_gpa students.gpa%type;
v_code courses.course_code%type;
v_count number;

begin
-- 1.student must exist
begin
    select status, gpa
    into v_status, v_gpa
    from students
    where student_id = p_student_id;
exception
    when no_data_found then
        return 'STUDENT NOT FOUND';
end;


-- 2. student must be active

if v_status is null or v_status <> 'Active' then
    return 'STUDENT NOT ACTIVE';
end if;

begin
    select course_code
    into v_code
    from courses
    where course_id = p_course_id;
exception
    when no_data_found then
        return 'COURSE NOT FOUND';
end;

-- 4. student can not enroll twice in the same course

select count(*)
into v_count
from enrollments 
where student_id = p_student_id and course_id = p_course_id;

if v_count > 0 then 
    return 'ALREADY ENROLLED';
end if;

-- 5. R3

if fn_seats_left(p_course_id) <= 0 then
    return 'COURSE FULL';
end if;

-- 6. 500-level course constraint

if substr(regexp_substr(v_code, '[0-9]+'),1,1) = c_advanced_level and nvl(v_gpa, 0) < c_min_gpa_advanced then
    return 'GPA TOO LOW';
end if;

return 'OK';


end fn_can_enroll;
/


-- ===========================================
-- PROOF QUERIES
-- ===========================================

-- fn_letter_grade

select enrollment_id, score, fn_letter_grade(score) as letter
from enrollments
where enrollment_id in (1,2,3,5,20)
order by enrollment_id;


-- fn_student_name (exists and does not exist)

select student_id, fn_student_name(student_id) as student_name
from students
where student_id in (1001, 1010)
order by student_id;

select fn_student_name(9999) as missing_student from dual;


-- fn_seats left 
select course_code, max_students, fn_seats_left(course_id) as seats_left
from courses
order by course_code;

select fn_seats_left(999) as missing_course from dual;

-- fn_students_average

select student_id, fn_student_average(student_id) as average_score
from students
where student_id in (1001, 1010)
order by student_id;

-- fn_can_enroll: three real students against course 110 (CS501)

select s.student_id,
    fn_student_name(s.student_id) as student_name,
    s.gpa,
    fn_can_enroll(s.student_id, 110) as can_enroll_cs501
from students s
where s.student_id in (1001, 1010, 1016)
order by s.student_id;

-- fn_can_enroll: the other rejection reasons that neeed no data change
select fn_can_enroll(9999, 101) as t_students_not_found,
       fn_can_enroll(1030, 999) as t_course_not_found,
       fn_can_enroll(1001, 101) as t_already_enrolled
from dual;
















