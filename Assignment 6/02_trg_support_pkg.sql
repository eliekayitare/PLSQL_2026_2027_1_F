
-- ===============================================
-- PHASE 1: Create trg_support_pkg
-- ===============================================

------------Package specification-----------------
create or replace package trg_support_pkg as
    -- error codes
    c_err_invalid_student constant pls_integer := -20101;
    c_err_student_not_active constant pls_integer := -20102;
    c_err_course_full constant pls_integer := -20103;
    c_err_invalid_score constant pls_integer := -20104;
    c_err_grade_change constant pls_integer := -20105;
    c_err_course_in_use constant pls_integer := -20106;
    c_err_capacity_too_low constant pls_integer := -20107;
    c_err_maintenance_mode constant pls_integer := -20108;
    c_err_gpa_too_low constant pls_integer := -20109;

    -- display error messages
    procedure raise_error(
        p_code in pls_integer,
        p_detail in varchar2 default null
    );
    -- turn maintenance mode on or off
    procedure set_maintenance_mode(
        p_on in boolean
    );
    -- check whether maintenance mode is on
    function is_maintenance_mode
    return boolean;

end trg_support_pkg;
/

------------Package body-------------
create or replace package body trg_support_pkg as

    -- maintenance mode is off by default
    v_maintenance_mode boolean := false;

    -- return a message for each error code
    function get_error_message(
        p_code in pls_integer
    )
    return varchar2 is
    begin
        case p_code
            when -20101 then
                return 'Invalid student information';
            when -20102 then
                return 'Student is not active';
            when -20103 then
                return 'Course is full';
            when -20104 then
                return 'Invalid score';
            when -20105 then
                return 'Grade cannot be changed directly';
            when -20106 then
                return 'Course is in use';
            when -20107 then
                return 'Course capacity is too low';
            when -20108 then
                return 'Maintenance mode is ON';
            when -20109 then
                return 'Student GPA is too low';
            else
                return 'Unknown error';
        end case;
    end get_error_message;
    -- raise an application error
    procedure raise_error(
        p_code in pls_integer,
        p_detail in varchar2 default null
    ) is
        v_message varchar2(1000);
    begin
        v_message := get_error_message(p_code);

        if p_detail is not null then
            v_message := v_message || ': ' || p_detail;
        end if;

        raise_application_error(p_code, v_message);
    end raise_error;

    -- switch maintenance mode on or off
    procedure set_maintenance_mode(
        p_on in boolean
    ) is
    begin
        v_maintenance_mode := p_on;
    end set_maintenance_mode;


    -- return maintenance mode status
    function is_maintenance_mode
    return boolean is
    begin
        return v_maintenance_mode;
    end is_maintenance_mode;

end trg_support_pkg;
/

-----------Test the package-------------
set serveroutput on;

begin
    -- test first error
    begin
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student
        );
    exception
        when others then
            dbms_output.put_line('sqlcode: ' || sqlcode);
            dbms_output.put_line('sqlerrm: ' || sqlerrm);

            if sqlcode =
               trg_support_pkg.c_err_invalid_student then
                dbms_output.put_line('pass');
            end if;
    end;

    -- test second error
    begin
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full
        );
    exception
        when others then
            dbms_output.put_line('sqlcode: ' || sqlcode);
            dbms_output.put_line('sqlerrm: ' || sqlerrm);

            if sqlcode =
               trg_support_pkg.c_err_course_full then
                dbms_output.put_line('pass');
            end if;
    end;
end;
/

set serveroutput on;

declare
    v_score number;
    v_grade varchar2(2);
begin
    v_score := reg_util_pkg.round_score(87.3);
    v_grade := reg_util_pkg.letter_grade(v_score);

    dbms_output.put_line('Rounded score: ' || v_score);
    dbms_output.put_line('Letter grade: ' || v_grade);
end;
/