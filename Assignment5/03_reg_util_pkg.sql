-- ==========================================================
-- PACKAGE: reg_util_pkg
-- Purpose: Provides shared functions used by the Registrar Module.
-- Public: Grade, score rounding, student names, available seats and RWF formatting.
-- Author: Nurssah Ufitinema | ID: 29584
-- ==========================================================

-- package specification

create or replace package reg_util_pkg as

    -- get grade from score
    function letter_grade(p_score number) return varchar2;

    -- round score to nearest 0.5
    function round_score(p_score number) return number;

    -- get student name using id
    function student_name(p_student_id number) return varchar2;

    -- get student name using first and last name
    function student_name(
        p_first_name varchar2,
        p_last_name varchar2
    ) return varchar2;

    -- get available seats using course id
    function seats_left(p_course_id number) return number;

    -- get available seats using course code
    function seats_left(p_course_code varchar2) return number;

    -- format amount in rwf
    function format_rwf(p_amount number) return varchar2;

end reg_util_pkg;
/

-- ==========================================================
-- package body
-- ==========================================================

create or replace package body reg_util_pkg as

    -- get grade from score
    function letter_grade(p_score number) return varchar2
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


    -- round score to nearest 0.5
    function round_score(p_score number) return number
    is
    begin
        if p_score is null then
            return null;
        elsif p_score < reg_constants_pkg.c_min_score
           or p_score > reg_constants_pkg.c_max_score then
            raise_application_error(-20001, 'invalid score');
        end if;

        return round(p_score * 2) / 2;
    end round_score;


    -- get student name using id
    function student_name(p_student_id number) return varchar2
    is
        v_name varchar2(100);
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


    -- get student name using first and last name
    function student_name(
        p_first_name varchar2,
        p_last_name varchar2
    ) return varchar2
    is
    begin
        return initcap(trim(p_first_name)) || ' ' ||
               initcap(trim(p_last_name));
    end student_name;


    -- get available seats using course id
    function seats_left(p_course_id number) return number
    is
        v_seats number;
    begin
        select c.max_students - count(e.enrollment_id)
        into v_seats
        from courses c
        left join enrollments e
            on c.course_id = e.course_id
            and e.status = reg_constants_pkg.c_active_status
        where c.course_id = p_course_id
        group by c.max_students;

        return v_seats;

    exception
        when no_data_found then
            return null;
    end seats_left;


    -- get available seats using course code
    function seats_left(p_course_code varchar2) return number
    is
        v_course_id number;
    begin
        select course_id
        into v_course_id
        from courses
        where upper(trim(course_code)) = upper(trim(p_course_code));

        -- call the version that uses course id
        return seats_left(v_course_id);

    exception
        when no_data_found then
            return null;
    end seats_left;


    -- format amount in rwf
    function format_rwf(p_amount number) return varchar2
    is
    begin
        return 'RWF ' || to_char(p_amount, 'FM999G999G999G990');
    end format_rwf;

end reg_util_pkg;
/

-- ==========================================================
-- explanation of overloading
-- ==========================================================

-- oracle selects the correct function using the number and
-- data types of the parameters.
-- student_name uses either one number or two varchar2 values.
-- seats_left uses either one number or one varchar2 value.
-- two functions with the same parameter count and data types
-- cannot be overloaded because oracle cannot distinguish them.

-- ==========================================================
-- test letter_grade and round_score
-- ==========================================================

set serveroutput on;

begin
    dbms_output.put_line('grade for 95: ' || reg_util_pkg.letter_grade(95));
    dbms_output.put_line('grade for 85: ' || reg_util_pkg.letter_grade(85));
    dbms_output.put_line('grade for 75: ' || reg_util_pkg.letter_grade(75));
    dbms_output.put_line('grade for 65: ' || reg_util_pkg.letter_grade(65));
    dbms_output.put_line('grade for 50: ' || reg_util_pkg.letter_grade(50));
    dbms_output.put_line('grade for null: ' ||
        nvl(reg_util_pkg.letter_grade(null), 'null'));

    dbms_output.put_line('rounded score: ' || reg_util_pkg.round_score(87.3));
end;
/

-- ==========================================================
-- test student_name
-- ==========================================================

begin
    dbms_output.put_line('name using id: ' ||
        reg_util_pkg.student_name(1001));

    dbms_output.put_line('unknown student: ' ||
        reg_util_pkg.student_name(99999));

    dbms_output.put_line('name using two names: ' ||
        reg_util_pkg.student_name('  john ', ' smith  '));
end;
/

-- ==========================================================
-- test seats_left
-- ==========================================================

begin
    dbms_output.put_line('seats for course 103: ' ||reg_util_pkg.seats_left(103));

    dbms_output.put_line('seats for cs202: ' ||reg_util_pkg.seats_left('CS202'));

    dbms_output.put_line('seats for missing course: ' ||nvl(to_char(reg_util_pkg.seats_left(99999)), 'null'));
end;
/

-- ==========================================================
-- test format_rwf
-- ==========================================================

begin
    dbms_output.put_line(reg_util_pkg.format_rwf(2100000));
end;
/

-- ==========================================================
-- test all seven function versions in one select query
-- ==========================================================

select reg_util_pkg.letter_grade(x.score) as letter_grade, reg_util_pkg.round_score(x.score) as rounded_score,
reg_util_pkg.student_name(x.student_id) as name_using_id, reg_util_pkg.student_name(x.first_name, x.last_name)
as name_using_two_names, reg_util_pkg.seats_left(x.course_id) as seats_using_id,
reg_util_pkg.seats_left(x.course_code) as seats_using_code, reg_util_pkg.format_rwf(x.credits * 150000) as tuition
from (select e.score, s.student_id, s.first_name, s.last_name, c.course_id, c.course_code, c.credits
from enrollments e join students s on e.student_id = s.student_id join courses c on e.course_id = c.course_id
where e.score is not null order by e.enrollment_id
) x
where rownum = 1;
