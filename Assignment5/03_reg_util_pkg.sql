-- package: reg_util_pkg
-- purpose: shared read-only functions and overloaded names
-- public: letter_grade, round_score, student_name (2 versions), seats_left (2 versions), format_rwf
-- author: davy karl karuranga | id: 29197
create or replace package reg_util_pkg is
    function letter_grade(p_score in number) return varchar2;
    function round_score(p_score in number) return number;
    function student_name(p_student_id in number) return varchar2;
    function student_name(p_first_name in varchar2, p_last_name in varchar2) return varchar2;
    function seats_left(p_course_id in number) return number;
    function seats_left(p_course_code in varchar2) return number;
    function format_rwf(p_amount in number) return varchar2;
end reg_util_pkg;
/

create or replace package body reg_util_pkg is
    -- function: letter_grade
    -- purpose: convert numeric score to A-F
    -- params: p_score in number; rules: r6
    function letter_grade(p_score in number) return varchar2 is
    begin
        if p_score is null then return null;
        elsif p_score >= reg_constants_pkg.c_grade_a then return reg_constants_pkg.c_letter_a;
        elsif p_score >= reg_constants_pkg.c_grade_b then return reg_constants_pkg.c_letter_b;
        elsif p_score >= reg_constants_pkg.c_grade_c then return reg_constants_pkg.c_letter_c;
        elsif p_score >= reg_constants_pkg.c_grade_d then return reg_constants_pkg.c_letter_d;
        else return reg_constants_pkg.c_letter_f;
        end if;
    end;

    -- function: round_score
    -- purpose: round to nearest permitted step
    -- params: p_score in number; rules: r5
    function round_score(p_score in number) return number is
    begin
        return round(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    end;

    -- function: student_name (two parts)
    -- purpose: build a proper-case name
    -- params: p_first_name in varchar2, p_last_name in varchar2; rules: none
    function student_name(p_first_name in varchar2, p_last_name in varchar2) return varchar2 is
    begin
        return initcap(trim(p_first_name || ' ' || p_last_name));
    end;

    -- function: student_name (id)
    -- purpose: look up a student's name and use the two-part version
    -- params: p_student_id in number; rules: none
    function student_name(p_student_id in number) return varchar2 is
        v_first students.first_name%type;
        v_last students.last_name%type;
    begin
        select first_name, last_name into v_first, v_last
        from students where student_id = p_student_id;
        return student_name(v_first, v_last);
    exception
        when no_data_found then return 'Unknown student';
    end;

    -- function: seats_left (id)
    -- purpose: subtract active enrollments from course capacity
    -- params: p_course_id in number; rules: r3
    function seats_left(p_course_id in number) return number is
        v_capacity courses.max_students%type;
        v_enrolled number;
    begin
        select max_students into v_capacity from courses where course_id = p_course_id;
        select count(*) into v_enrolled from enrollments
        where course_id = p_course_id and status = reg_constants_pkg.c_enrollment_active;
        return v_capacity - v_enrolled;
    exception
        when no_data_found then return null;
    end;

    -- function: seats_left (code)
    -- purpose: find course id and call the id version
    -- params: p_course_code in varchar2; rules: r3
    function seats_left(p_course_code in varchar2) return number is
        v_course_id courses.course_id%type;
    begin
        select course_id into v_course_id from courses where course_code = p_course_code;
        return seats_left(v_course_id);
    exception
        when no_data_found then return null;
    end;

    -- function: format_rwf
    -- purpose: show a number as RWF text
    -- params: p_amount in number; rules: r10
    function format_rwf(p_amount in number) return varchar2 is
    begin
        if p_amount is null then return null; end if;
        return 'RWF ' || trim(to_char(p_amount, 'FM999,999,999,990'));
    end;
end reg_util_pkg;
/

-- overloads use the number/type of parameters: number id versus varchar2 code.
-- two overloads with the same single number parameter would be ambiguous.
select reg_util_pkg.letter_grade(87.3) as grade,
       reg_util_pkg.round_score(87.3) as rounded,
       reg_util_pkg.format_rwf(1500000) as formatted from dual;
select student_id, reg_util_pkg.student_name(student_id) as name from students where rownum <= 5;
select reg_util_pkg.student_name('jack', 'anderson') as name from dual;
select course_id, course_code, reg_util_pkg.seats_left(course_id) as available from courses where rownum <= 5;
select reg_util_pkg.seats_left('CS202') as available_by_code from dual;
