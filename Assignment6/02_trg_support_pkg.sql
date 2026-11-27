
create or replace package trg_support_pkg as 
    c_err_invalid_student constant pls_integer := -20101;
    c_err_student_not_active constant pls_integer := -20102;
    c_err_course_full constant pls_integer := -20103;
    c_err_invalid_score constant pls_integer := -20104;
    c_err_grade_change constant pls_integer := -20105;
    c_err_course_in_use constant pls_integer := -20106;
    c_err_capacity_too_low constant pls_integer := -20107;
    c_err_maintenance_mode constant pls_integer := -20108;
    c_err_gpa_too_low  constant pls_integer := -20109; 

    procedure raise_error(p_code in pls_integer, p_detail in varchar2 default null);

    procedure set_maintenance_mode(p_on in boolean);

    function is_maintenance_mode return boolean;

end;
/


create or replace package body trg_support_pkg as 

    g_maintenance boolean := false;

    function error_text(p_code in pls_integer) return varchar2 is
    begin
        case p_code
            when c_err_invalid_student then return 'Invalid student data';
            when c_err_student_not_active then return 'Student is not active';
            when c_err_course_full then return 'Course is full';
            when c_err_invalid_score then return 'Invalid score';
            when c_err_grade_change  then return 'Grade cannot be changed directly';
            when c_err_course_in_use then return 'Course is in use';
            when c_err_capacity_too_low then return 'Capacity below current enrollments';
            when c_err_maintenance_mode then return 'Maintenance mode is on';
            when c_err_gpa_too_low then return 'GPA too low for 500-level course';
            else return 'Registrar rule violation';
        end case;
    end;
    

    procedure raise_error(p_code in pls_integer, p_detail in varchar2 default null) is
        v_msg varchar2(400);
    begin
        v_msg:= error_text(p_code);
        if p_detail is not null then
            v_msg:= v_msg || ': '|| p_detail;
        end if;
        raise_application_error(p_code, v_msg);
    end;

    procedure set_maintenance_mode(p_on in boolean) is
    begin
        g_maintenance:= p_on;
    end;

    function is_maintenance_mode return boolean is 
    begin
        return g_maintenance;
    end;

end;
/


declare
begin
    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
    exception 
        when others then    
            dbms_output.put_line('test 1 sqlcode=' || sqlcode || ' sqlerrm= ' || sqlerrm);
            if sqlcode = trg_support_pkg.c_err_course_full then
                dbms_output.put_line('test 1 code matches c_errr_course_full');
            end if;
    end;         

    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'CS501 needs gpa 3.0');
    exception
        when others then 
            dbms_output.put_line('test 2 sqlcode=' || sqlcode || ' sqlerrm=' || sqlerrm);
            if sqlcode = TRG_SUPPORT_PKG.c_err_gpa_too_low then
                dbms_output.put_line('test 2 code matches c_err_gpa_too_low');
            end if;
    end;
end;
/



select REG_UTIL_PKG.letter_grade(87.5) as grade, reg_util_pkg.round_score(87.3) as rounded from dual;