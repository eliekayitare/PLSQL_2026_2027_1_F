-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 1: trg_support_pkg - error codes and maintenance mode
-- Lorie Altessa UGANJE - 28820

set serveroutput on

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared trigger logic: one error code per rule, one place that
--           builds and raises every trigger error, the maintenance-mode
--           switch (R10) and the status / audit values the triggers use
-- Public  : c_err_invalid_student .. c_err_gpa_too_low (error codes),
--           c_status_inactive, c_status_suspended, c_status_graduated,
--           c_status_dropped, c_audit_insert, c_audit_update, c_audit_delete,
--           raise_error, set_maintenance_mode, is_maintenance_mode
-- Private : error_text (standard message per code), g_maintenance (the flag)
-- Uses    : nothing (the 'Active' status comes from reg_constants_pkg)
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
create or replace package trg_support_pkg is

    -- error codes, one per error in the rules table
    c_err_invalid_student     constant pls_integer := -20101;   -- r1
    c_err_student_not_active  constant pls_integer := -20102;   -- r3
    c_err_course_full         constant pls_integer := -20103;   -- r4
    c_err_invalid_score       constant pls_integer := -20104;   -- r5
    c_err_grade_change        constant pls_integer := -20105;   -- r6
    c_err_course_in_use       constant pls_integer := -20106;   -- r9 (delete)
    c_err_capacity_too_low    constant pls_integer := -20107;   -- r9 (max_students)
    c_err_maintenance_mode    constant pls_integer := -20108;   -- r10
    c_err_gpa_too_low         constant pls_integer := -20109;   -- r11

    -- r1 / r8: the other status values ('Active' is reg_constants_pkg.c_status_active)
    c_status_inactive         constant varchar2(20) := 'Inactive';
    c_status_suspended        constant varchar2(20) := 'Suspended';
    c_status_graduated        constant varchar2(20) := 'Graduated';
    c_status_dropped          constant varchar2(20) := 'Dropped';

    -- r7: enrollment_audit.action values
    c_audit_insert            constant char(1) := 'I';
    c_audit_update            constant char(1) := 'U';
    c_audit_delete            constant char(1) := 'D';

    procedure raise_error(p_code   in pls_integer,
                          p_detail in varchar2 default null);

    procedure set_maintenance_mode(p_on in boolean);

    function is_maintenance_mode return boolean;

end trg_support_pkg;
/

create or replace package body trg_support_pkg is

    -- private: the r10 flag. only set_maintenance_mode can change it.
    -- package state is per session, so maintenance mode only blocks the
    -- session that switched it on.
    g_maintenance boolean := false;

    -- ===========================================
    -- function: error_text (private)
    -- purpose  : the standard message of each error code
    -- params   : p_code in pls_integer
    -- returns  : the message text
    -- rules    : r1, r3-r6, r9-r11
    -- ===========================================
    function error_text(p_code in pls_integer) return varchar2 is
    begin
        return case p_code
                   when c_err_invalid_student    then 'Invalid student'
                   when c_err_student_not_active then 'Student is not active'
                   when c_err_course_full        then 'Course is full'
                   when c_err_invalid_score      then 'Invalid score'
                   when c_err_grade_change       then 'Grade cannot be changed without the score'
                   when c_err_course_in_use      then 'Course is in use'
                   when c_err_capacity_too_low   then 'Capacity too low'
                   when c_err_maintenance_mode   then 'Enrollments are in maintenance mode'
                   when c_err_gpa_too_low        then 'GPA too low'
                   else 'Registrar rule violated'
               end;
    end error_text;

    -- ===========================================
    -- procedure: raise_error
    -- purpose  : raises a trigger error with the standard text for the code,
    --            followed by the detail (e.g. 'Course is full: CS202 has 26 of 25 seats taken')
    -- params   : p_code   in pls_integer (one of the c_err_ constants)
    --            p_detail in varchar2 default null
    -- rules    : all rules that raise an error
    -- ===========================================
    procedure raise_error(p_code   in pls_integer,
                          p_detail in varchar2 default null) is
    begin
        if p_detail is null then
            raise_application_error(p_code, error_text(p_code));
        else
            raise_application_error(p_code, error_text(p_code) || ': ' || p_detail);
        end if;
    end raise_error;

    -- ===========================================
    -- procedure: set_maintenance_mode
    -- purpose  : switches maintenance mode on or off (null counts as off)
    -- params   : p_on in boolean
    -- rules    : r10
    -- ===========================================
    procedure set_maintenance_mode(p_on in boolean) is
    begin
        g_maintenance := nvl(p_on, false);
    end set_maintenance_mode;

    -- ===========================================
    -- function: is_maintenance_mode
    -- purpose  : tells whether maintenance mode is on
    -- params   : none
    -- returns  : true / false
    -- rules    : r10
    -- ===========================================
    function is_maintenance_mode return boolean is
    begin
        return g_maintenance;
    end is_maintenance_mode;

end trg_support_pkg;
/

-- check: specification and body valid
select object_name, object_type, status
from   user_objects
where  object_name = 'TRG_SUPPORT_PKG'
order by object_type;

-- ========================================= tests =====
-- raise_error with two different codes, each in its own inner block; sqlcode must
-- equal the constant that was passed. then the assignment 5 functions still work.
declare
    procedure show(p_test in varchar2, p_expected in pls_integer, p_code in pls_integer, p_msg in varchar2) is
    begin
        dbms_output.put_line(p_test || ': sqlcode = ' || p_code || ' | ' || p_msg);
        dbms_output.put_line(p_test || ': ' || case when p_code = p_expected then 'PASS' else 'FAIL' end);
    end show;
begin
    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
        dbms_output.put_line('test 1: FAIL - no error raised');
    exception
        when others then
            show('test 1', trg_support_pkg.c_err_course_full, sqlcode, sqlerrm);
    end;

    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
        dbms_output.put_line('test 2: FAIL - no error raised');
    exception
        when others then
            show('test 2', trg_support_pkg.c_err_gpa_too_low, sqlcode, sqlerrm);
    end;

    -- maintenance mode starts off and can only be changed through the procedure
    dbms_output.put_line('maintenance at start : '
        || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
    trg_support_pkg.set_maintenance_mode(true);
    dbms_output.put_line('after set(true)      : '
        || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
    trg_support_pkg.set_maintenance_mode(false);
    dbms_output.put_line('after set(false)     : '
        || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);

    -- assignment 5 functions reused by the triggers
    dbms_output.put_line('letter_grade(95) = ' || reg_util_pkg.letter_grade(95)
        || ', (85) = ' || reg_util_pkg.letter_grade(85)
        || ', (59.5) = ' || reg_util_pkg.letter_grade(59.5)
        || ', (null) = ' || nvl(reg_util_pkg.letter_grade(null), 'NULL'));
    dbms_output.put_line('round_score(87.3) = ' || reg_util_pkg.round_score(87.3)
        || ', (87.2) = ' || reg_util_pkg.round_score(87.2)
        || ', (89.75) = ' || reg_util_pkg.round_score(89.75));
end;
/
