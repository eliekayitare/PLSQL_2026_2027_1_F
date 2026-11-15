-- ============================================================================
-- SCRIPT: 02_functions.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Cynthia Uwase | ID: 29582
-- PHASE: 1 - Helper Functions
-- ============================================================================

set serveroutput on;

-- ----------------------------------------------------------------------------
-- 1. fn_letter_grade
-- ----------------------------------------------------------------------------
create or replace function fn_letter_grade (
    p_score in number
) return varchar2 is
/*
===============================================================================
FUNCTION: fn_letter_grade
Purpose : converts a score to a letter grade
Params  : p_score IN NUMBER
Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
Rules   : R6
Author  : Cynthia Uwase | ID: 29582
===============================================================================
*/
begin
    if p_score is null then
        return null;
    elsif p_score >= 90 then
        return 'A';
    elsif p_score >= 80 then
        return 'B';
    elsif p_score >= 70 then
        return 'C';
    elsif p_score >= 60 then
        return 'D';
    else
        return 'F';
    end if;
end fn_letter_grade;
/

-- ----------------------------------------------------------------------------
-- 2. fn_student_name
-- ----------------------------------------------------------------------------
create or replace function fn_student_name (
    p_student_id in students.student_id%type
) return varchar2 is
/*
===============================================================================
FUNCTION: fn_student_name
Purpose : returns student's first and last name, or 'Unknown student'
Params  : p_student_id IN students.student_id%TYPE
Returns : VARCHAR2
Rules   : Helper
Author  : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_full_name varchar2(100);
begin
    select first_name || ' ' || last_name
    into v_full_name
    from students
    where student_id = p_student_id;

    return v_full_name;
exception
    when no_data_found then
        return 'Unknown student';
end fn_student_name;
/

-- ----------------------------------------------------------------------------
-- 3. fn_seats_left
-- ----------------------------------------------------------------------------
create or replace function fn_seats_left (
    p_course_id in courses.course_id%type
) return number is
/*
===============================================================================
FUNCTION: fn_seats_left
Purpose : calculates available seats (max_students minus Active enrollments)
Params  : p_course_id IN courses.course_id%TYPE
Returns : NUMBER, or NULL if the course does not exist
Rules   : R3
Author  : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_max_students courses.max_students%type;
    v_active_count number;
begin
    select max_students
    into v_max_students
    from courses
    where course_id = p_course_id;

    select count(*)
    into v_active_count
    from enrollments
    where course_id = p_course_id
      and status = 'Active';

    return v_max_students - v_active_count;
exception
    when no_data_found then
        return null;
end fn_seats_left;
/

-- ----------------------------------------------------------------------------
-- 4. fn_student_average
-- ----------------------------------------------------------------------------
create or replace function fn_student_average (
    p_student_id in students.student_id%type
) return number is
/*
===============================================================================
FUNCTION: fn_student_average
Purpose : calculates average of student's graded scores rounded to 2 decimals
Params  : p_student_id IN students.student_id%TYPE
Returns : NUMBER, or NULL if nothing is graded
Rules   : R7
Author  : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_avg number;
begin
    select round(avg(score), 2)
    into v_avg
    from enrollments
    where student_id = p_student_id
      and score is not null;

    return v_avg;
end fn_student_average;
/

-- ----------------------------------------------------------------------------
-- 5. fn_can_enroll
-- ----------------------------------------------------------------------------
create or replace function fn_can_enroll (
    p_student_id in students.student_id%type,
    p_course_id  in courses.course_id%type
) return varchar2 is
/*
===============================================================================
FUNCTION: fn_can_enroll
Purpose : checks if a student can enroll in a course in strict rule order
Params  : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
Returns : VARCHAR2 ('OK' or first failing rule message)
Rules   : R1, R2, R3, R4
Author  : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_status      students.status%type;
    v_gpa         students.gpa%type;
    v_course_code courses.course_code%type;
    v_enrolled    number;
    v_seats       number;
begin
    -- 1. Check student existence
    begin
        select status, nvl(gpa, 0)
        into v_status, v_gpa
        from students
        where student_id = p_student_id;
    exception
        when no_data_found then
            return 'STUDENT NOT FOUND';
    end;

    -- 2. Check student active status (R1)
    if v_status != 'Active' then
        return 'STUDENT NOT ACTIVE';
    end if;

    -- 3. Check course existence
    begin
        select course_code
        into v_course_code
        from courses
        where course_id = p_course_id;
    exception
        when no_data_found then
            return 'COURSE NOT FOUND';
    end;

    -- 4. Check duplicate enrollment (R2)
    select count(*)
    into v_enrolled
    from enrollments
    where student_id = p_student_id
      and course_id = p_course_id;

    if v_enrolled > 0 then
        return 'ALREADY ENROLLED';
    end if;

    -- 5. Check course capacity using fn_seats_left (R3)
    v_seats := fn_seats_left(p_course_id);
    if v_seats is null or v_seats <= 0 then
        return 'COURSE FULL';
    end if;

    -- 6. Check 500-level GPA requirement (R4)
    if substr(regexp_substr(v_course_code, '[0-9]+'), 1, 1) = '5' and v_gpa < 3.0 then
        return 'GPA TOO LOW';
    end if;

    return 'OK';
end fn_can_enroll;
/

-- ----------------------------------------------------------------------------
-- Verification query calling every function in SQL
-- ----------------------------------------------------------------------------
select c.course_code,
       fn_seats_left(c.course_id) as seats_left,
       fn_student_name(1010) as student_name,
       fn_student_average(1010) as student_avg,
       fn_letter_grade(fn_student_average(1010)) as avg_grade,
       fn_can_enroll(1010, c.course_id) as enroll_status
from courses c
where rownum <= 5;