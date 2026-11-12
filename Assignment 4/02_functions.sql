-- ============================================================
-- File    : 02_functions.sql
-- Phase   : 1 - Helper functions
-- Benitha Laura Iribagiza  ID: 29594

-- ============================================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Its purpose is to convert a score to a letter grade
-- Parameters:  p_score IN NUMBER
-- Returns VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R1, R2, R3, R4, R9
-- Benitha Laura Iribagiza ID:29594
-- ===========================================

create or replace function fn_letter_grade (
    p_score in number
) return varchar2
is
begin
    return case
               when p_score is null then null
               when p_score >= 90   then 'A'
               when p_score >= 80   then 'B'
               when p_score >= 70   then 'C'
               when p_score >= 60   then 'D'
               else 'F'
           end;
end fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- It returns the first and last name of a student
-- Parameters   p_student_id IN students.student_id%TYPE
-- Returns VARCHAR2, or 'Unknown student' if the ID does not exist
-- Rules   : R9
-- Benitha Laura Iribagiza  ID: 29594
-- ===========================================
create or replace function fn_student_name (
    p_student_id in students.student_id%type
) return varchar2
is
    v_name varchar2(120);
begin
    select first_name || ' ' || last_name
    into   v_name
    from   students
    where  student_id = p_student_id;

    return v_name;
exception
    when no_data_found then
        return 'unknown student';
end fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- It returns seats still available in a course
-- Parameters  : p_course_id IN courses.course_id%TYPE
-- Returns NUMBER (max_students minus Active enrollments),or NULL if the course does not exist
-- Rules   : R3, R9
-- Benitha Laura Iribagiza  ID: 29594

-- ===========================================
create or replace function fn_seats_left (
    p_course_id in courses.course_id%type
) return number
is
    v_max    courses.max_students%type;
    v_active number;
begin
    select max_students
    into   v_max
    from   courses
    where  course_id = p_course_id;

    select count(*)
    into   v_active
    from   enrollments
    where  course_id = p_course_id
    and    status    = 'Active';

    return v_max - v_active;
exception
    when no_data_found then
        return null;
end fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- It gives average of a student's graded scores
-- Parameters : p_student_id IN students.student_id%TYPE
-- Returns  NUMBER (2 decimal places), or NULL if nothing is graded
-- Rules   : R7 (the average used for the GPA), R9
-- Benitha Laura Iribagiza  ID: 29594
-- ===========================================
create or replace function fn_student_average (
    p_student_id in students.student_id%type
) return number
is
    v_average number;
begin
    select round(avg(score), 2)
    into   v_average
    from   enrollments
    where  student_id = p_student_id
    and    score is not null;

    return v_average;
end fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- It checks whether a student may enroll in a course
-- Parameters  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', or the first rule that fails:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4, R9
-- Benitha Laura Iribagiza  ID: 29594
-- ===========================================
create or replace function fn_can_enroll (
    p_student_id in students.student_id%type,
    p_course_id  in courses.course_id%type
) return varchar2
is
    v_status      students.status%type;
    v_gpa         students.gpa%type;
    v_course_code courses.course_code%type;
    v_count       number;
begin
    begin
        select status, gpa
        into   v_status, v_gpa
        from   students
        where  student_id = p_student_id;
    exception
        when no_data_found then
            return 'STUDENT NOT FOUND';
    end;

    if v_status <> 'Active' then
        return 'STUDENT NOT ACTIVE';
    end if;

    begin
        select course_code
        into   v_course_code
        from   courses
        where  course_id = p_course_id;
    exception
        when no_data_found then
            return 'COURSE NOT FOUND';
    end;

    select count(*)
    into   v_count
    from   enrollments
    where  student_id = p_student_id
    and    course_id  = p_course_id;

    if v_count > 0 then
        return 'ALREADY ENROLLED';
    end if;

    if fn_seats_left(p_course_id) <= 0 then
        return 'COURSE FULL';
    end if;

    if regexp_substr(v_course_code, '[0-9]') = '5' and nvl(v_gpa, 0) < 3.0 then
        return 'GPA TOO LOW';
    end if;

    return 'OK';
end fn_can_enroll;
/

-- ------------------------------------------------------------
-- Proof: one SELECT that calls all five functions on real rows
-- (the first 10 students checked against course CS501)
-- ------------------------------------------------------------
select s.student_id,
       fn_student_name(s.student_id)                        as student_name,
       fn_student_average(s.student_id)                     as average_score,
       fn_letter_grade(fn_student_average(s.student_id))    as average_letter,
       c.course_code,
       fn_seats_left(c.course_id)                           as seats_left,
       fn_can_enroll(s.student_id, c.course_id)             as can_enroll
from   students s
       cross join courses c
where  c.course_code = 'CS501'
and    s.student_id between 1001 and 1010
order  by s.student_id;

select fn_letter_grade(null)      as null_score,
       fn_student_name(9999)      as unknown_student,
       fn_seats_left(999)         as unknown_course,
       fn_can_enroll(9999, 101)   as no_student,
       fn_can_enroll(1001, 999)   as no_course
from   dual;
