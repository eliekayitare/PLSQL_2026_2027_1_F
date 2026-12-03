-- =====================================================================
-- 03_reg_util_pkg.sql  --  PHASE 2: shared functions and overloading
-- Run order: after 02 (uses reg_constants_pkg).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only helper functions used by registrar_pkg
--           and report_pkg (R3, R5, R6, R10). None of them changes
--           data, so all can be called inside a SELECT.
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
--
-- OVERLOADING (how Oracle picks the version):
--   Oracle looks at the number, the order and the datatype FAMILY of the
--   arguments in the call and chooses the one version that matches.
--   student_name(1001)              -> 1 NUMBER argument     -> version 1
--   student_name('alice','johnson') -> 2 VARCHAR2 arguments  -> version 2
--   seats_left(103)                 -> NUMBER                -> version 1
--   seats_left('CS202')             -> VARCHAR2              -> version 2
--   Two versions that both take ONE NUMBER parameter (even with
--   different parameter names, or NUMBER vs INTEGER, which are in the
--   same family) would look identical to the caller. The call would
--   fail with PLS-00307 "too many declarations ... match this call",
--   so Oracle could not decide which one to run.
-- ===========================================
create or replace package reg_util_pkg is

    function letter_grade (p_score in number) return varchar2;

    function round_score (p_score in number) return number;

    function student_name (p_student_id in number) return varchar2;

    function student_name (p_first_name in varchar2,
                           p_last_name  in varchar2) return varchar2;

    function seats_left (p_course_id in number) return number;

    function seats_left (p_course_code in varchar2) return number;

    function format_rwf (p_amount in number) return varchar2;

end reg_util_pkg;
/

create or replace package body reg_util_pkg is

    -- ===========================================
    -- FUNCTION: letter_grade
    -- Purpose : converts a score to its letter grade
    -- Params  : p_score IN NUMBER
    -- Returns : 'A'..'F', or NULL when the score is NULL
    -- Rules   : R6
    -- ===========================================
    function letter_grade (p_score in number) return varchar2 is
    begin
        return case
                   when p_score is null                           then null
                   when p_score >= reg_constants_pkg.c_grade_a_min then reg_constants_pkg.c_letter_a
                   when p_score >= reg_constants_pkg.c_grade_b_min then reg_constants_pkg.c_letter_b
                   when p_score >= reg_constants_pkg.c_grade_c_min then reg_constants_pkg.c_letter_c
                   when p_score >= reg_constants_pkg.c_grade_d_min then reg_constants_pkg.c_letter_d
                   else reg_constants_pkg.c_letter_f
               end;
    end letter_grade;

    -- ===========================================
    -- FUNCTION: round_score
    -- Purpose : rounds a score to the nearest step (0.5)
    -- Params  : p_score IN NUMBER
    -- Returns : rounded score, e.g. 87.3 -> 87.5, 87.2 -> 87.0;
    --           NULL for NULL
    -- Rules   : R5 (rounding only; the range check is in registrar_pkg)
    -- ===========================================
    function round_score (p_score in number) return number is
    begin
        -- divide by the step, round to a whole number, multiply back
        return round(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    end round_score;

    -- ===========================================
    -- FUNCTION: student_name (version 2: from the two name parts)
    -- Purpose : builds 'First Last', trimmed and in proper case
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Returns : the formatted full name
    -- Rules   : none (helper for messages)
    -- Note    : written before version 1 because version 1 calls it
    -- ===========================================
    function student_name (p_first_name in varchar2,
                           p_last_name  in varchar2) return varchar2 is
    begin
        return initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name));
    end student_name;

    -- ===========================================
    -- FUNCTION: student_name (version 1: by student ID)
    -- Purpose : full name of a student, looked up by ID
    -- Params  : p_student_id IN NUMBER
    -- Returns : 'First Last', or 'Unknown student' when not found
    -- Rules   : none (helper for messages)
    -- ===========================================
    function student_name (p_student_id in number) return varchar2 is
        v_first students.first_name%type;
        v_last  students.last_name%type;
    begin
        select first_name, last_name
        into   v_first, v_last
        from   students
        where  student_id = p_student_id;

        -- reuse version 2 so the name is formatted in one place only
        return student_name(v_first, v_last);
    exception
        when no_data_found then
            return 'Unknown student';
    end student_name;

    -- ===========================================
    -- FUNCTION: seats_left (version 1: by course ID)
    -- Purpose : free seats in a course
    -- Params  : p_course_id IN NUMBER
    -- Returns : max_students minus Active enrollments,
    --           NULL when the course does not exist
    -- Rules   : R3
    -- ===========================================
    function seats_left (p_course_id in number) return number is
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
        and    status    = reg_constants_pkg.c_enrollment_active;

        return v_max - v_active;
    exception
        when no_data_found then
            return null;
    end seats_left;

    -- ===========================================
    -- FUNCTION: seats_left (version 2: by course code)
    -- Purpose : same as version 1, found by course code ('CS202')
    -- Params  : p_course_code IN VARCHAR2
    -- Returns : free seats, NULL when the code does not exist
    -- Rules   : R3 (the calculation stays in version 1 only)
    -- ===========================================
    function seats_left (p_course_code in varchar2) return number is
        v_course_id courses.course_id%type;
    begin
        select course_id
        into   v_course_id
        from   courses
        where  upper(course_code) = upper(trim(p_course_code));

        return seats_left(v_course_id);   -- NUMBER argument -> version 1
    exception
        when no_data_found then
            return null;
    end seats_left;

    -- ===========================================
    -- FUNCTION: format_rwf
    -- Purpose : formats an amount as money text
    -- Params  : p_amount IN NUMBER
    -- Returns : e.g. 'RWF 1,500,000'; NULL for NULL
    -- Rules   : R10 (display of tuition)
    -- ===========================================
    function format_rwf (p_amount in number) return varchar2 is
    begin
        if p_amount is null then
            return null;
        end if;
        return reg_constants_pkg.c_currency || ' '
               || to_char(p_amount, 'FM999,999,999,990');
    end format_rwf;

end reg_util_pkg;
/

-- ===========================================
-- OUTPUT LAYOUT (display only, no effect on the code or the results)
-- A function that returns VARCHAR2 is shown up to 4000 characters wide,
-- so Script Output wraps every row. These SQL*Plus commands give each
-- text column a fixed width so every row prints on one line.
-- ===========================================
set linesize 220
set pagesize 50
column object_name     format a20
column object_type     format a14
column status          format a8
column grade           format a5
column grade_null      format a10
column name_v1         format a16
column name_v2         format a16
column course_code     format a11
column course_fee      format a14
column missing_student format a16
column name_cleaned    format a14
column money           format a14

-- ===========================================
-- TEST 1: package status (spec and body must both be VALID)
-- ===========================================
select object_name, object_type, status
from user_objects
where object_name = 'REG_UTIL_PKG'
order by object_type;

-- ===========================================
-- TEST 2: every function called inside ONE SELECT on real rows
-- (proves none of them changes data). 150000 here is only test data
-- for format_rwf; the packages themselves use the constant.
-- ===========================================
select e.enrollment_id,
       e.score,
       reg_util_pkg.letter_grade(e.score)                   as grade,
       reg_util_pkg.round_score(e.score)                    as rounded,
       reg_util_pkg.student_name(e.student_id)              as name_v1,
       reg_util_pkg.student_name(s.first_name, s.last_name) as name_v2,
       c.course_code,
       reg_util_pkg.seats_left(c.course_id)                 as seats_v1,
       reg_util_pkg.seats_left(c.course_code)               as seats_v2,
       reg_util_pkg.format_rwf(c.credits * 150000)          as course_fee
from enrollments e
join students s on s.student_id = e.student_id
join courses  c on c.course_id  = e.course_id
where e.enrollment_id in (1, 2, 3, 5)
order by e.enrollment_id;

-- ===========================================
-- TEST 3: edge cases (NULL score, unknown student/course, rounding,
--         messy name parts, money format)
-- ===========================================
select reg_util_pkg.letter_grade(null)               as grade_null,
       reg_util_pkg.round_score(87.3)                as r_87_3,
       reg_util_pkg.round_score(87.2)                as r_87_2,
       reg_util_pkg.student_name(9999)               as missing_student,
       reg_util_pkg.student_name('  aLICE ', 'joHNSON') as name_cleaned,
       reg_util_pkg.seats_left(999)                  as missing_id,
       reg_util_pkg.seats_left('XX999')              as missing_code,
       reg_util_pkg.seats_left(103)                  as seats_103,
       reg_util_pkg.seats_left('cs202')              as seats_cs202,
       reg_util_pkg.format_rwf(1500000)              as money
from dual;

-- back to the default layout for the next scripts
clear columns
