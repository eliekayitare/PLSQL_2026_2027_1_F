-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 2: reg_util_pkg - shared functions and overloading
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only helper functions of the registrar module
--           (grades, score rounding, names, seats, money format).
--           none of them change data, so all can be called from sql.
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Uses    : reg_constants_pkg
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
--
-- overloading - how oracle picks the version:
--   student_name and seats_left each exist twice under the same name. when the
--   call is compiled, oracle compares the actual parameters with each version's
--   formal parameters: first the NUMBER of parameters (student_name(1001) has one,
--   student_name('ana', 'ito') has two), then their DATATYPE FAMILY
--   (seats_left(103) passes a number, seats_left('CS202') a character string).
--   exactly one version must match, otherwise the call does not compile.
--
--   two versions that both take a single NUMBER parameter would differ only in
--   the parameter name (or in a subtype of the same family, e.g. NUMBER vs
--   INTEGER). a positional call like seats_left(103) then matches both and fails
--   with PLS-00307 "too many declarations of 'SEATS_LEFT' match this call", and
--   from sql it cannot be told apart at all. the versions must differ in number,
--   order or family of their parameters.
create or replace package reg_util_pkg is

    function letter_grade(p_score in number) return varchar2;

    function round_score(p_score in number) return number;

    function student_name(p_student_id in number) return varchar2;

    function student_name(p_first_name in varchar2,
                          p_last_name  in varchar2) return varchar2;

    function seats_left(p_course_id in number) return number;

    function seats_left(p_course_code in varchar2) return number;

    function format_rwf(p_amount in number) return varchar2;

end reg_util_pkg;
/

create or replace package body reg_util_pkg is

    -- ===========================================
    -- function: letter_grade
    -- purpose : converts a score to its letter grade
    -- params  : p_score in number
    -- returns : 'A' to 'F', null for a null score
    -- rules   : r6
    -- ===========================================
    function letter_grade(p_score in number) return varchar2 is
    begin
        -- a case stops at the first match, so each branch only needs its lower bound
        return case
                   when p_score is null                         then null
                   when p_score >= reg_constants_pkg.c_grade_a_min then reg_constants_pkg.c_letter_a
                   when p_score >= reg_constants_pkg.c_grade_b_min then reg_constants_pkg.c_letter_b
                   when p_score >= reg_constants_pkg.c_grade_c_min then reg_constants_pkg.c_letter_c
                   when p_score >= reg_constants_pkg.c_grade_d_min then reg_constants_pkg.c_letter_d
                   else reg_constants_pkg.c_letter_f
               end;
    end letter_grade;

    -- ===========================================
    -- function: round_score
    -- purpose : rounds a score to the nearest step (0.5)
    -- params  : p_score in number
    -- returns : the rounded score, null for a null score (87.3 -> 87.5)
    -- rules   : r5
    -- ===========================================
    function round_score(p_score in number) return number is
    begin
        return round(p_score / reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
    end round_score;

    -- ===========================================
    -- function: student_name (version 2 - from the two parts)
    -- purpose : builds a full name from first and last name, trimmed and in proper case
    -- params  : p_first_name in varchar2, p_last_name in varchar2
    -- returns : 'First Last' (no extra space when one part is missing)
    -- rules   : none
    -- (written before version 1 because version 1 calls it)
    -- ===========================================
    function student_name(p_first_name in varchar2,
                          p_last_name  in varchar2) return varchar2 is
    begin
        return trim(initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name)));
    end student_name;

    -- ===========================================
    -- function: student_name (version 1 - by id)
    -- purpose : returns a student's full name
    -- params  : p_student_id in number
    -- returns : first and last name, or 'Unknown student'
    -- rules   : none
    -- ===========================================
    function student_name(p_student_id in number) return varchar2 is
        v_first_name students.first_name%type;
        v_last_name  students.last_name%type;
    begin
        select first_name, last_name
        into   v_first_name, v_last_name
        from   students
        where  student_id = p_student_id;

        -- reuse version 2 so both versions build the name the same way
        return student_name(v_first_name, v_last_name);
    exception
        when no_data_found then
            return 'Unknown student';
    end student_name;

    -- ===========================================
    -- function: seats_left (version 1 - by course id)
    -- purpose : seats still free in a course
    -- params  : p_course_id in number
    -- returns : max_students minus active enrollments; null if the course does not exist
    -- rules   : r3
    -- ===========================================
    function seats_left(p_course_id in number) return number is
        v_max    courses.max_students%type;
        v_active number;
    begin
        select max_students into v_max from courses where course_id = p_course_id;

        select count(*)
        into   v_active
        from   enrollments
        where  course_id = p_course_id
        and    status    = reg_constants_pkg.c_status_active;

        return v_max - v_active;
    exception
        when no_data_found then
            return null;
    end seats_left;

    -- ===========================================
    -- function: seats_left (version 2 - by course code)
    -- purpose : same as version 1, but the course is found by its code (e.g. 'CS202')
    -- params  : p_course_code in varchar2 (case and surrounding spaces ignored)
    -- returns : seats left, or null if no course has that code
    -- rules   : r3 (through version 1 - the calculation is not repeated)
    -- ===========================================
    function seats_left(p_course_code in varchar2) return number is
        v_course_id courses.course_id%type;
    begin
        select course_id
        into   v_course_id
        from   courses
        where  upper(course_code) = upper(trim(p_course_code));

        return seats_left(v_course_id);
    exception
        when no_data_found then
            return null;
    end seats_left;

    -- ===========================================
    -- function: format_rwf
    -- purpose : formats an amount of money as text
    -- params  : p_amount in number
    -- returns : e.g. 'RWF 1,500,000'; null for a null amount
    -- rules   : r10 (display of tuition)
    -- ===========================================
    function format_rwf(p_amount in number) return varchar2 is
    begin
        if p_amount is null then
            return null;
        end if;

        return reg_constants_pkg.c_currency || ' ' || to_char(p_amount, 'fm999,999,999,990');
    end format_rwf;

end reg_util_pkg;
/

-- ========================================= tests =====
-- every function called inside one select on real rows (proves they are usable from sql)
select e.enrollment_id,
       e.student_id,
       reg_util_pkg.student_name(e.student_id)           as name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) as name_by_parts,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                 as rounded_score,
       reg_util_pkg.letter_grade(e.score)                as letter_grade,
       reg_util_pkg.seats_left(c.course_id)              as seats_by_id,
       reg_util_pkg.seats_left(c.course_code)            as seats_by_code,
       -- a package constant cannot be read inside sql in oracle 21c (PLS-221),
       -- so this test query multiplies by the rate itself
       reg_util_pkg.format_rwf(c.credits * 150000)         as course_tuition
from   enrollments e
join   students s on s.student_id = e.student_id
join   courses  c on c.course_id  = e.course_id
where  e.student_id between 1001 and 1010
order by e.student_id, c.course_code;

-- edge cases: unknown ids, null score, messy name parts, rounding
select reg_util_pkg.student_name(9999)               as unknown_student,
       reg_util_pkg.student_name('  aLiCe ', 'MUGISHA') as proper_case,
       reg_util_pkg.seats_left(999)                  as unknown_course_id,
       reg_util_pkg.seats_left('XX999')              as unknown_course_code,
       reg_util_pkg.letter_grade(null)               as null_grade,
       reg_util_pkg.round_score(87.3)                as r_87_3,
       reg_util_pkg.round_score(87.2)                as r_87_2,
       reg_util_pkg.round_score(89.75)               as r_89_75,
       reg_util_pkg.format_rwf(1500000)              as money
from   dual;

-- check: specification and body both valid
select object_name, object_type, status
from   user_objects
where  object_name = 'REG_UTIL_PKG'
order by object_type;
