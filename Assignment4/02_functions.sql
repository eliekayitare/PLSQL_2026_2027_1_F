-- ============================================================
-- SCRIPT: 02_functions.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 1 - Helper Functions
-- ============================================================

set serveroutput on;

-- ============================================================
-- FUNCTION: fn_letter_grade
-- Purpose: converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns: VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules  : R6
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace function fn_letter_grade(
    p_score in number
) return varchar2 is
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

-- ============================================================
-- FUNCTION: fn_student_name
-- Purpose: fetches student's full name by ID
-- Params : p_student_id IN students.student_id%TYPE
-- Returns: VARCHAR2 (Full name or 'Unknown student')
-- Rules  : None
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace function fn_student_name(
    p_student_id in students.student_id%type
) return varchar2 is
    v_full_name varchar2(101);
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

-- ============================================================
-- FUNCTION: fn_seats_left
-- Purpose: calculates remaining available seats in a course
-- Params : p_course_id IN courses.course_id%TYPE
-- Returns: NUMBER (seats remaining, or NULL if course not found)
-- Rules  : R3
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace function fn_seats_left(
    p_course_id in courses.course_id%type
) return number is
    v_max_students       courses.max_students%type;
    v_active_enrollments number;
begin
    -- Check if course exists and get max capacity
    select max_students
    into v_max_students
    from courses
    where course_id = p_course_id;

    -- Count active enrollments
    select count(*)
    into v_active_enrollments
    from enrollments
    where course_id = p_course_id
      and status = 'Active';

    return (v_max_students - v_active_enrollments);
exception
    when no_data_found then
        return null;
end fn_seats_left;
/

-- ============================================================
-- FUNCTION: fn_student_average
-- Purpose: calculates the average of a student's graded scores
-- Params : p_student_id IN students.student_id%TYPE
-- Returns: NUMBER (average rounded to 2 decimal places, or NULL)
-- Rules  : R7
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace function fn_student_average(
    p_student_id in students.student_id%type
) return number is
    v_avg_score number;
begin
    select round(avg(score), 2)
    into v_avg_score
    from enrollments
    where student_id = p_student_id
      and score is not null;

    return v_avg_score;
end fn_student_average;
/

-- ============================================================
-- FUNCTION: fn_can_enroll
-- Purpose: validates whether a student is eligible to enroll in a course
-- Params : p_student_id IN students.student_id%TYPE,
--          p_course_id  IN courses.course_id%TYPE
-- Returns: VARCHAR2 ('OK' or specific reason of rejection)
-- Rules  : R1, R2, R3, R4
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================
create or replace function fn_can_enroll(
    p_student_id in students.student_id%type,
    p_course_id  in courses.course_id%type
) return varchar2 is
    v_student_status students.status%type;
    v_student_gpa    students.gpa%type;
    v_course_code    courses.course_code%type;
    v_enrolled_count number;
    v_seats_remaining number;
begin
    -- 1. Check if student exists
    begin
        select status, gpa
        into v_student_status, v_student_gpa
        from students
        where student_id = p_student_id;
    exception
        when no_data_found then
            return 'Student not found';
    end;

    -- 2. Rule R1: Student must be Active
    if v_student_status != 'Active' then
        return 'Student not active';
    end if;

    -- 3. Check if course exists
    begin
        select course_code
        into v_course_code
        from courses
        where course_id = p_course_id;
    exception
        when no_data_found then
            return 'Course not found';
    end;

    -- 4. Rule R2: Duplicate enrollment check
    select count(*)
    into v_enrolled_count
    from enrollments
    where student_id = p_student_id
      and course_id = p_course_id;

    if v_enrolled_count > 0 then
        return 'Already enrolled';
    end if;

    -- 5. Rule R3: Capacity check using fn_seats_left
    v_seats_remaining := fn_seats_left(p_course_id);
    if v_seats_remaining <= 0 then
        return 'Course full';
    end if;

    -- 6. Rule R4: 500-level course GPA check (e.g., CS501)
    -- Check if course code contains '5' as the first numeric digit
    if REGEXP_LIKE(v_course_code, '[A-Za-z]+5[0-9]{2}') then
        if v_student_gpa < 3.0 or v_student_gpa is null then
            return 'GPA too low';
        end if;
    end if;

    -- All checks passed
    return 'Ok';
end fn_can_enroll;
/

-- ------------------------------------------------------------
-- Verification Query: Proving functions work within SQL
-- ------------------------------------------------------------
select
    e.enrollment_id,
    e.student_id,
    fn_student_name(e.student_id) as student_name,
    e.course_id,
    c.course_code,
    e.score,
    fn_letter_grade(e.score) as letter_grade,
    fn_seats_left(e.course_id) as seats_left_in_course,
    fn_student_average(e.student_id) as student_avg_score,
    fn_can_enroll(e.student_id, e.course_id) as eligibility_recheck
from 
    enrollments e
join 
    courses c on e.course_id = c.course_id
where 
    e.enrollment_id between 1 and 10;