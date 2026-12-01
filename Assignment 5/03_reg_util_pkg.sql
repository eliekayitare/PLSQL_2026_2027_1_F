
-- =====================================================================
-- package : reg_util_pkg
-- purpose : shared read-only helpers usable inside sql
-- public  : letter_grade, round_score, student_name ,seats_left , format_rwf
-- author  :Umulisa Rugira Cynthia | id: 29581
-- =====================================================================

create or replace package reg_util_pkg as

    function letter_grade(
        p_score in number
    ) return varchar2;

    function round_score(
        p_score in number
    ) return number;

    function student_name(
        p_student_id in number     -- receives student id(version 1)   
    ) return varchar2;

    function student_name(
        p_first_name in varchar2,   -- receives first and last name(version 2)
        p_last_name in varchar2
    ) return varchar2;

    function seats_left(
        p_course_id in number        -- receives course id(version 1)
    ) return number;

    function seats_left(
        p_course_code in varchar2    -- receives course code(version 2) 
    ) return number;

    function format_rwf(
        p_amount in number
    ) return varchar2;

end reg_util_pkg;
/

-- =====================================================================
-- the body contains the actual code for each function.
-- =====================================================================
create or replace package body reg_util_pkg as

    -- returns the letter grade based on the score
    function letter_grade(
        p_score in number
    ) return varchar2
    is
    begin
        if p_score is null then
            return null;
        elsif p_score >= reg_constants_pkg.c_grade_a then
            return 'A';
        elsif p_score >= reg_constants_pkg.c_grade_b then
            return 'B';
        elsif p_score >= reg_constants_pkg.c_grade_c then
            return 'C';
        elsif p_score >= reg_constants_pkg.c_grade_d then
            return 'D';
        else
            return 'F';
        end if;
    end letter_grade;


    -- rounds a score to the nearest 0.5
    function round_score(
        p_score in number
    ) return number
    is
    begin
        if p_score is null then
            return null;
        end if;

        return round(
            p_score / reg_constants_pkg.c_rounding_step
        ) * reg_constants_pkg.c_rounding_step;
    end round_score;


    -- version 1: finds a student's name using student id
    function student_name(
        p_student_id in number
    ) return varchar2
    is
        v_name varchar2(200);
    begin
        select first_name || ' ' || last_name
        into v_name
        from students
        where student_id = p_student_id;

        return v_name;

    exception
        when no_data_found then
            return 'Unknown student';
    end student_name;

    -- version 2: builds a name using first and last name
    function student_name(
        p_first_name in varchar2,
        p_last_name in varchar2
    ) return varchar2
    is
    begin
        return initcap(
            trim(p_first_name) || ' ' || trim(p_last_name)
        );
    end student_name;


    -- version 1: calculates seats left using course id
    function seats_left(
        p_course_id in number
    ) return number
    is
        v_max_students number;
        v_active_students number;
    begin
        select max_students
        into v_max_students
        from courses
        where course_id = p_course_id;

        select count(*)
        into v_active_students
        from enrollments
        where course_id = p_course_id
        and status = reg_constants_pkg.c_active_status;

        return v_max_students - v_active_students;

    exception
        when no_data_found then
            return null;
    end seats_left;

    -- version 2: finds course id using course code
    function seats_left(
        p_course_code in varchar2
    ) return number
    is
        v_course_id number;
    begin
        select course_id
        into v_course_id
        from courses
        where course_code = p_course_code;

        -- calls version 1 instead of repeating the calculation
        return seats_left(v_course_id);

    exception
        when no_data_found then
            return null;
    end seats_left;

    -- formats an amount in rwandan francs
    function format_rwf(
        p_amount in number
    ) return varchar2
    is
    begin
        return 'RWF ' || to_char(
            p_amount,
            'FM999,999,999,990'
        );
    end format_rwf;

end reg_util_pkg;
/

-- =====================================================================
--To prove that the functions can be used inside a select.
-- =====================================================================

select
    student_id,
    reg_util_pkg.student_name(student_id) as student_name,
    reg_util_pkg.student_name(first_name, last_name) as full_name,
    reg_util_pkg.letter_grade(85) as grade,
    reg_util_pkg.round_score(87.3) as rounded_score,
    reg_util_pkg.format_rwf(1500000) as tuition
from students
where student_id between 1001 and 1010;

-- =====================================================================
--test the two versions of seats_left
-- =====================================================================
select
    course_id,
    reg_util_pkg.seats_left(course_id) as seats_left
from courses
where course_id in (101, 102, 103);

select
    course_code,
    reg_util_pkg.seats_left(course_code) as seats_left
from courses
where course_code in ('CS101', 'CS102', 'CS103');
