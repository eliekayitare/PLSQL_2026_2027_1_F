-- =====================================================================
-- 02_trg_support_pkg.sql  --  PHASE 1: error codes and maintenance mode
-- Run order: after 01. Uses reg_constants_pkg and reg_util_pkg (A5).
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : shared logic for the triggers: the error codes of the rules
--           table, one standard format for every error message, the
--           maintenance-mode switch (R10), and the student status and
--           e-mail checks used by trg_students_validate (R1)
-- Public  : c_err_invalid_student .. c_err_gpa_too_low (9 error codes),
--           c_status_inactive, c_status_suspended, c_status_graduated,
--           c_status_dropped,
--           raise_error, set_maintenance_mode, is_maintenance_mode,
--           is_valid_status, is_valid_email
-- Private : g_maintenance_mode (flag), error_text (message per code)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace package trg_support_pkg is

    -- ---------- error codes (one per error in the rules table) ----------
    c_err_invalid_student    constant pls_integer := -20101;  -- R1
    c_err_student_not_active constant pls_integer := -20102;  -- R3
    c_err_course_full        constant pls_integer := -20103;  -- R4
    c_err_invalid_score      constant pls_integer := -20104;  -- R5
    c_err_grade_change       constant pls_integer := -20105;  -- R6
    c_err_course_in_use      constant pls_integer := -20106;  -- R9
    c_err_capacity_too_low   constant pls_integer := -20107;  -- R9
    c_err_maintenance_mode   constant pls_integer := -20108;  -- R10
    c_err_gpa_too_low        constant pls_integer := -20109;  -- R11

    -- ---------- status values used by the triggers ----------
    -- ('Active' is already defined in reg_constants_pkg from A5)
    c_status_inactive  constant varchar2(20) := 'Inactive';
    c_status_suspended constant varchar2(20) := 'Suspended';
    c_status_graduated constant varchar2(20) := 'Graduated';
    c_status_dropped   constant varchar2(20) := 'Dropped';   -- R8

    -- raises the error p_code with its standard text and the detail
    procedure raise_error(p_code   in pls_integer,
                          p_detail in varchar2 default null);

    -- R10: switch maintenance mode on/off and read it
    procedure set_maintenance_mode(p_on in boolean);
    function  is_maintenance_mode return boolean;

    -- R1: helpers for trg_students_validate
    function is_valid_status(p_status in varchar2) return boolean;
    function is_valid_email (p_email  in varchar2) return boolean;

end trg_support_pkg;
/

create or replace package body trg_support_pkg is

    -- PRIVATE: the maintenance-mode flag. Only set_maintenance_mode can
    -- change it; it starts as FALSE in every session.
    g_maintenance_mode boolean := false;

    -- ===========================================
    -- PRIVATE FUNCTION: error_text
    -- Purpose : the standard text of each error code
    -- Params  : p_code IN PLS_INTEGER (one of the c_err_* constants)
    -- Returns : the message text
    -- ===========================================
    function error_text(p_code in pls_integer) return varchar2 is
    begin
        return case p_code
                   when c_err_invalid_student    then 'Invalid student data'
                   when c_err_student_not_active then 'Student is not active'
                   when c_err_course_full        then 'Course is full'
                   when c_err_invalid_score      then 'Invalid score'
                   when c_err_grade_change       then 'Grade cannot be changed without the score'
                   when c_err_course_in_use      then 'Course is still in use'
                   when c_err_capacity_too_low   then 'Capacity is too low'
                   when c_err_maintenance_mode   then 'Enrollments are in maintenance mode'
                   when c_err_gpa_too_low        then 'GPA too low for a 500-level course'
                   else 'Registrar rule violated'
               end;
    end error_text;

    -- ===========================================
    -- PROCEDURE: raise_error
    -- Purpose : raises p_code with the message 'standard text: detail',
    --           e.g. ORA-20103: Course is full: CS202 has 25 of 25 seats taken
    -- Params  : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
    -- ===========================================
    procedure raise_error(p_code   in pls_integer,
                          p_detail in varchar2 default null) is
    begin
        raise_application_error(p_code,
            error_text(p_code)
            || case when p_detail is not null then ': ' || p_detail end);
    end raise_error;

    -- ===========================================
    -- PROCEDURE: set_maintenance_mode
    -- Purpose : switches maintenance mode on (TRUE) or off (FALSE)
    -- Params  : p_on IN BOOLEAN
    -- Rules   : R10
    -- ===========================================
    procedure set_maintenance_mode(p_on in boolean) is
    begin
        g_maintenance_mode := nvl(p_on, false);
        dbms_output.put_line('Maintenance mode: '
            || case when g_maintenance_mode then 'ON' else 'OFF' end);
    end set_maintenance_mode;

    -- ===========================================
    -- FUNCTION: is_maintenance_mode
    -- Purpose : TRUE while maintenance mode is on
    -- Rules   : R10
    -- ===========================================
    function is_maintenance_mode return boolean is
    begin
        return g_maintenance_mode;
    end is_maintenance_mode;

    -- ===========================================
    -- FUNCTION: is_valid_status
    -- Purpose : TRUE when the student status is one of the four allowed
    -- Params  : p_status IN VARCHAR2
    -- Rules   : R1
    -- ===========================================
    function is_valid_status(p_status in varchar2) return boolean is
    begin
        return p_status is not null
           and p_status in (reg_constants_pkg.c_student_active, c_status_inactive,
                            c_status_suspended, c_status_graduated);
    end is_valid_status;

    -- ===========================================
    -- FUNCTION: is_valid_email
    -- Purpose : TRUE when the e-mail has text, one '@', more text, and a
    --           '.' after the '@' with text on both sides (x@y.z).
    --           A NULL e-mail is allowed: the column is optional.
    -- Params  : p_email IN VARCHAR2
    -- Rules   : R1
    -- ===========================================
    function is_valid_email(p_email in varchar2) return boolean is
    begin
        return p_email is null
            or regexp_like(p_email, '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$');
    end is_valid_email;

end trg_support_pkg;
/

-- ===========================================
-- TEST 1: package compiled
-- ===========================================
column object_name format a20
column object_type format a14
select object_name, object_type, status
from user_objects
where object_name = 'TRG_SUPPORT_PKG'
order by object_type;
clear columns

-- ===========================================
-- TEST 2: raise_error with two different codes (each in its own inner
-- block), maintenance mode, and the reused A5 functions
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
begin
    -- 1. course full
    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    'CS202 has 25 of 25 seats taken');
        dbms_output.put_line('FAIL: no error raised');
    exception
        when others then
            dbms_output.put_line('SQLCODE = ' || sqlcode || ' | SQLERRM = ' || sqlerrm);
            if sqlcode = trg_support_pkg.c_err_course_full then
                dbms_output.put_line('PASS: SQLCODE equals c_err_course_full');
            else
                dbms_output.put_line('FAIL: unexpected SQLCODE');
            end if;
    end;

    -- 2. GPA too low
    begin
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'student 1016 has GPA 2.70, CS501 needs 3.00');
        dbms_output.put_line('FAIL: no error raised');
    exception
        when others then
            dbms_output.put_line('SQLCODE = ' || sqlcode || ' | SQLERRM = ' || sqlerrm);
            if sqlcode = trg_support_pkg.c_err_gpa_too_low then
                dbms_output.put_line('PASS: SQLCODE equals c_err_gpa_too_low');
            else
                dbms_output.put_line('FAIL: unexpected SQLCODE');
            end if;
    end;

    -- 3. maintenance mode starts OFF, can be switched on and off again
    dbms_output.put_line('Maintenance mode at start: '
        || case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
    trg_support_pkg.set_maintenance_mode(true);
    trg_support_pkg.set_maintenance_mode(false);

    -- 4. the A5 functions the triggers reuse still work
    dbms_output.put_line('reg_util_pkg.letter_grade(87.5) = ' || reg_util_pkg.letter_grade(87.5)
        || ' | letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5)
        || ' | letter_grade(NULL) = ' || nvl(reg_util_pkg.letter_grade(null), 'NULL'));
    dbms_output.put_line('reg_util_pkg.round_score(87.3) = ' || reg_util_pkg.round_score(87.3)
        || ' | round_score(87.2) = ' || reg_util_pkg.round_score(87.2)
        || ' | round_score(99.8) = ' || reg_util_pkg.round_score(99.8));

    -- 5. the R1 helpers
    dbms_output.put_line('is_valid_email(''jane.doe@email.com'') = '
        || case when trg_support_pkg.is_valid_email('jane.doe@email.com') then 'TRUE' else 'FALSE' end
        || ' | is_valid_email(''jane.doe-at-email'') = '
        || case when trg_support_pkg.is_valid_email('jane.doe-at-email') then 'TRUE' else 'FALSE' end);
    dbms_output.put_line('is_valid_status(''Graduated'') = '
        || case when trg_support_pkg.is_valid_status('Graduated') then 'TRUE' else 'FALSE' end
        || ' | is_valid_status(''Expelled'') = '
        || case when trg_support_pkg.is_valid_status('Expelled') then 'TRUE' else 'FALSE' end);
end;
/
