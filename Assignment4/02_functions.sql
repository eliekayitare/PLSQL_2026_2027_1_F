
-- ===========================================
-- FUNCTION: fn_letter_grade
-- purpose : converts a score to a letter grade
-- params  : p_score in number
-- returns : varchar2 (A-F), or null when p_score is null
-- rules   : R6
-- author  :Umulisa Rugira Cynthia | id: 29581
-- ===========================================

create or replace function fn_letter_grade (p_score in number) 
return varchar2 is
    v_grade varchar2(1);
begin
    if p_score is null then
        v_grade := null;
    elsif p_score >= 90 then
        v_grade := 'A';
    elsif p_score >= 80 then
        v_grade := 'B';
    elsif p_score >= 70 then
        v_grade := 'C';
    elsif p_score >= 60 then
        v_grade := 'D';
    else
        v_grade := 'F';
    end if;
    return v_grade;
end fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' if the ID does not exist
-- Rules   : R9
-- Author  : Umulisa Rugira Cynthia | id: 29581
-- ===========================================#

create or replace function fn_student_name (
    p_student_id in students.student_id%type
) return varchar2
is
    v_name varchar2(120);
begin
    select first_name || ' ' || last_name
    into v_name
    from students
    where student_id = p_student_id;

    return v_name;
exception
    when no_data_found then
        return 'Unknown student';
end fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- purpose : free places left in a course
-- params  : p_course_id in courses.course_id%type
-- returns : number = max_students - active enrollments, or null when
--           the course does not exist
-- rules   : R3
-- author  : Umulisa Rugira Cynthia | id: 29581
-- ===========================================

create or replace function fn_seats_left (p_course_id in courses.course_id%type)
return number is
v_max_students courses.max_students%type;
v_active number;
begin
select max_students into v_max_students
from courses
where course_id = p_course_id;

select count(*) into v_active
from enrollments
where course_id = p_course_id
and status = 'Active';
return v_max_students - v_active;
exception
    when no_data_found then
    return null;
end fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimal places), or NULL if nothing is graded
-- Rules   : R7, R9
-- Author  :Umulisa Rugira Cynthia | id: 29581
-- ===========================================

create or replace function fn_student_average (
p_student_id in students.student_id%type) return number is
v_average number;
begin
select round(avg(score), 2) into v_average
from enrollments
where student_id = p_student_id    -- students with ungraded courses have a null average, not 0
and score is not null;
return v_average;
end fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', or the first rule that fails:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Umulisa Rugira Cynthia | id: 29581
-- ===========================================

create or replace function fn_can_enroll (
    p_student_id in students.student_id%type,
    p_course_id in courses.course_id%type
) return varchar2
is
    v_count number;
    v_status students.status%type;
    v_gpa students.gpa%type;
    v_course_code courses.course_code%type;
begin
    select count(*)
    into v_count
    from students
    where student_id = p_student_id;

    if v_count = 0 then
        return 'STUDENT NOT FOUND';
    end if;

    select status, gpa
    into v_status, v_gpa
    from students
    where student_id = p_student_id;

    if v_status <> 'Active' then
        return 'STUDENT NOT ACTIVE';
    end if;

    select count(*)
    into v_count
    from courses
    where course_id = p_course_id;

    if v_count = 0 then
        return 'COURSE NOT FOUND';
    end if;
    select count(*)
    into v_count
    from enrollments
    where student_id = p_student_id
    and course_id = p_course_id;

    if v_count > 0 then
        return 'ALREADY ENROLLED';
    end if;

    if fn_seats_left(p_course_id) <= 0 then
        return 'COURSE FULL';
    end if;

    select course_code
    into v_course_code
    from courses
    where course_id = p_course_id;

    if substr(v_course_code, -3, 1) = '5' and v_gpa < 3.0 then
        return 'GPA TOO LOW';
    end if;

    return 'OK';
end fn_can_enroll;
/

-- ---------------------------------------------------------------------
-- proof that all five functions work inside sql 
-- ---------------------------------------------------------------------

select
    s.student_id,
    fn_student_name(s.student_id) as student_name,
    fn_seats_left(101) as remaining_seats,
    fn_student_average(s.student_id) as student_average,
    fn_letter_grade(fn_student_average(s.student_id)) as average_grade,
    fn_can_enroll(s.student_id, 101) as enrollment_status
from students s
where s.student_id between 1001 and 1010
order by s.student_id;