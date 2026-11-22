-- ===========================================
-- package : reg_util_pkg
-- purpose : shared read-only helpers usable inside sql
-- public  : letter_grade, round_score, student_name ,seats_left , format_rwf
-- author  : HIRWA KAYIHURA  kevin | id: 29019
-- ===========================================

create or replace package reg_util_pkg as

    function letter_grade(p_score in number) return varchar2;
    
    function round_score(p_score in number) return number;

    function student_name(p_student_id in number) return varchar2;

    function student_name(p_first_name in varchar2, p_last_name in varchar2) return varchar2;

    function seats_left(p_course_id number) return number;

    function seats_left(p_course_code varchar2) return number;

    function format_rwf(p_amount in number ) return varchar2;

    -- both student_name and seats_left are overloaded,usually oracle picks the version by the number and type of arguments, 
    -- meaning they all differ with their definitions of number and type of parameters, so if you call any function while passing a number as an argumnt it calls the one with the number data type as argument
    -- two versions that can have number as argument would kinda be identical even though their definitions/body would be different, oracle wouldn't tell them apart thus would throw an error
end;
/


create or replace package body reg_util_pkg as
    
    function letter_grade(p_score in number) return varchar2 is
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
    end;



    function round_score(p_score in number) return number is 
    begin
        if p_score is null then
            return null;
        end if;

        return round(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    end;


    -- ======================================version1=============================================

    function student_name(p_student_id in number) return varchar2 is    
        v_name varchar2(120);
    begin
        select first_name || ' ' || last_name into v_name from students where student_id = p_student_id;
        return v_name;

        exception
            when no_data_found then 
                return 'Unknown student';
    end student_name;

    -- ======================================version2=============================================

    function student_name(p_first_name in varchar2, p_last_name in varchar2) return varchar2 is 
    begin
        return initcap(trim(p_first_name)) || ' ' || initcap(trim(p_last_name));
    end  student_name;

    -- ======================================version1=============================================

    function seats_left(p_course_id in number ) return number is 
        v_max number;
        v_used number;
    begin   
        select max_students into v_max from courses where course_id = p_course_id;

        select count(*) into v_used from enrollments where course_id = p_course_id and status = reg_constants_pkg.c_enroll_active;

        return v_max - v_used ;

        exception
        when no_data_found then 
                return null;
    end;

    -- ======================================version2=============================================

    function seats_left(p_course_code in varchar2) return number is 
        v_course_id number;
    begin   
        select course_id into v_course_id from courses where course_code = p_course_code;

        return seats_left(v_course_id);

        exception
        when no_data_found then
            return null;
    end;


    function format_rwf(p_amount in number) return varchar2 is 
    begin
        return 'RWF ' || trim(to_char(p_amount, 'fm999,999,999,990'));
    end;
end;
/

-- some queries to call some of the functions

select e.enrollment_id, reg_util_pkg.student_name(e.student_id) as student, reg_util_pkg.letter_grade(e.score) as grade, reg_util_pkg.round_score(e.score) as rounded,
    reg_util_pkg.seats_left(e.course_id) as seats_by_id, reg_util_pkg.format_rwf(150000) as sample_amount from enrollments e where e.enrollment_id <= 5 order by e.enrollment_id;

select reg_util_pkg.seats_left(103) as seats_id_103, reg_util_pkg.seats_left('CS202') as seats_code_cs202, reg_util_pkg.student_name(' bob ', 'smith') as name_from_parts
        from dual;