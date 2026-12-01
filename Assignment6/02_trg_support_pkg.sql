-- package: trg_support_pkg
-- purpose: central error codes, messages and session maintenance mode
-- public: error constants, raise_error, set_maintenance_mode, is_maintenance_mode
-- author: davy karl karuranga | id: 29197
create or replace package trg_support_pkg is
    c_err_invalid_student constant pls_integer := -20101;
    c_err_student_not_active constant pls_integer := -20102;
    c_err_course_full constant pls_integer := -20103;
    c_err_invalid_score constant pls_integer := -20104;
    c_err_grade_change constant pls_integer := -20105;
    c_err_course_in_use constant pls_integer := -20106;
    c_err_capacity_too_low constant pls_integer := -20107;
    c_err_maintenance_mode constant pls_integer := -20108;
    c_err_gpa_too_low constant pls_integer := -20109;
    procedure raise_error(p_code in pls_integer, p_detail in varchar2 default null);
    procedure set_maintenance_mode(p_on in boolean);
    function is_maintenance_mode return boolean;
end trg_support_pkg;
/

create or replace package body trg_support_pkg is
    v_maintenance boolean := false;

    -- function: message_for_code (private)
    -- purpose: return the standard error description
    -- params: p_code in pls_integer | rules: r1, r3-r6, r9-r11
    function message_for_code(p_code in pls_integer) return varchar2 is
    begin
        case p_code
            when c_err_invalid_student then return 'Invalid student information';
            when c_err_student_not_active then return 'Student is not active';
            when c_err_course_full then return 'Course is full';
            when c_err_invalid_score then return 'Invalid score';
            when c_err_grade_change then return 'Grade cannot change without a score change';
            when c_err_course_in_use then return 'Course has enrollments';
            when c_err_capacity_too_low then return 'Capacity below active enrollment count';
            when c_err_maintenance_mode then return 'Registrar maintenance mode';
            when c_err_gpa_too_low then return 'GPA too low for 500-level course';
            else return 'Registrar rule failed';
        end case;
    end;

    -- procedure: raise_error
    -- purpose: raise the appropriate Oracle error code and message
    -- params: p_code in pls_integer, p_detail in varchar2 | rules: r1-r11
    procedure raise_error(p_code in pls_integer, p_detail in varchar2 default null) is
        v_message varchar2(2000);
    begin
        v_message := message_for_code(p_code);
        if p_detail is not null then v_message := v_message || ': ' || p_detail; end if;
        raise_application_error(p_code, v_message);
    end;

    -- procedure: set_maintenance_mode
    -- purpose: change this session's maintenance flag
    -- params: p_on in boolean | rules: r10
    procedure set_maintenance_mode(p_on in boolean) is
    begin
        if p_on then v_maintenance := true;
        else v_maintenance := false; end if;
    end;

    -- function: is_maintenance_mode
    -- purpose: tell triggers whether changes are blocked in this session
    -- params: none | rules: r10
    function is_maintenance_mode return boolean is
    begin
        return v_maintenance;
    end;
end trg_support_pkg;
/

set serveroutput on;
begin
    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'test one');
    exception when others then
        dbms_output.put_line('error 1: ' || sqlcode || ' ' || sqlerrm);
        if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('PASS: error 1');
        else dbms_output.put_line('FAIL: error 1'); end if;
    end;
    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'test two');
    exception when others then
        dbms_output.put_line('error 2: ' || sqlcode || ' ' || sqlerrm);
        if sqlcode = trg_support_pkg.c_err_course_full then
            dbms_output.put_line('PASS: error 2');
        else dbms_output.put_line('FAIL: error 2'); end if;
    end;
    dbms_output.put_line('letter grade 87.3 = ' || reg_util_pkg.letter_grade(87.3));
    dbms_output.put_line('rounded 87.3 = ' || reg_util_pkg.round_score(87.3));
end;
/
