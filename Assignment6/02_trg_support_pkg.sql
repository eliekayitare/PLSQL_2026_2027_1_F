-- =====================================================================
-- assignment 6 - triggers
-- script  : 02_trg_support_pkg.sql               (phase 1)
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- =====================================================================

-- ===========================================
-- package : trg_support_pkg
-- purpose : shared logic for the triggers: error codes, one standard
-- error format, maintenance mode and the status values
-- public  : c_err_* error-code constants, status constants,
-- raise_error, set_maintenance_mode, is_maintenance_mode
-- private : error_text (standard message per code),
-- g_maintenance (the maintenance flag)
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace package trg_support_pkg is

-- error codes (one per error in the rules table)
c_err_invalid_student    constant pls_integer := -20101;
c_err_student_not_active constant pls_integer := -20102;
c_err_course_full        constant pls_integer := -20103;
c_err_invalid_score      constant pls_integer := -20104;
c_err_grade_change       constant pls_integer := -20105;
c_err_course_in_use      constant pls_integer := -20106;
c_err_capacity_too_low   constant pls_integer := -20107;
c_err_maintenance_mode   constant pls_integer := -20108;
c_err_gpa_too_low        constant pls_integer := -20109;

-- status values (r1, r2, r8)
c_status_active    constant varchar2(20) := reg_constants_pkg.c_status_active;
c_status_inactive  constant varchar2(20) := 'Inactive';
c_status_suspended constant varchar2(20) := 'Suspended';
c_status_graduated constant varchar2(20) := 'Graduated';
c_status_dropped   constant varchar2(20) := 'Dropped';

-- audit action codes (r7)
c_audit_insert constant char(1) := 'I';
c_audit_update constant char(1) := 'U';
c_audit_delete constant char(1) := 'D';

-- raises the error p_code with the standard text followed by p_detail
procedure raise_error (p_code in pls_integer, p_detail in varchar2 default null);

-- maintenance mode (r10)
procedure set_maintenance_mode (p_on in boolean);
function is_maintenance_mode return boolean;

end trg_support_pkg;
/

create or replace package body trg_support_pkg is

-- private flag: can only be changed through set_maintenance_mode
g_maintenance boolean := false;

-- -------------------------------------------
-- private: error_text
-- purpose : the standard text for each error code
-- -------------------------------------------
function error_text (p_code in pls_integer) return varchar2 is
begin
return case p_code
when c_err_invalid_student    then 'Invalid student data'
when c_err_student_not_active then 'Student is not active'
when c_err_course_full        then 'Course is full'
when c_err_invalid_score      then 'Invalid score'
when c_err_grade_change       then 'A grade can only be changed through the score'
when c_err_course_in_use      then 'Course still has enrollments'
when c_err_capacity_too_low   then 'Capacity is lower than the active enrollments'
when c_err_maintenance_mode   then 'Enrollments are in maintenance mode'
when c_err_gpa_too_low        then 'GPA too low for a 500-level course'
else 'Registrar error'
end;
end error_text;

-- -------------------------------------------
-- raise_error
-- purpose : one format for every trigger error, e.g.
-- ORA-20103: Course is full: CS202 has 25 of 25 seats taken
-- params  : p_code in pls_integer, p_detail in varchar2 default null
-- -------------------------------------------
procedure raise_error (p_code in pls_integer, p_detail in varchar2 default null) is
begin
raise_application_error(p_code,
error_text(p_code) || case when p_detail is not null then ': ' || p_detail end);
end raise_error;

-- -------------------------------------------
-- set_maintenance_mode / is_maintenance_mode (r10)
-- -------------------------------------------
procedure set_maintenance_mode (p_on in boolean) is
begin
g_maintenance := nvl(p_on, false);
end set_maintenance_mode;

function is_maintenance_mode return boolean is
begin
return g_maintenance;
end is_maintenance_mode;

end trg_support_pkg;
/

-- ---------------------------------------------------------------------
-- test of the package (before any trigger exists)
-- ---------------------------------------------------------------------
set serveroutput on
begin
-- raise_error with two different codes, each in its own inner block
begin
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
exception
when others then
dbms_output.put_line('SQLCODE = ' || sqlcode || ' | ' || sqlerrm);
dbms_output.put_line(case when sqlcode = trg_support_pkg.c_err_course_full
then 'PASS: sqlcode equals c_err_course_full'
else 'FAIL' end);
end;

begin
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score, 'score 105 is outside 0 to 100');
exception
when others then
dbms_output.put_line('SQLCODE = ' || sqlcode || ' | ' || sqlerrm);
dbms_output.put_line(case when sqlcode = trg_support_pkg.c_err_invalid_score
then 'PASS: sqlcode equals c_err_invalid_score'
else 'FAIL' end);
end;

-- maintenance mode
dbms_output.put_line('maintenance at start : '
|| case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
trg_support_pkg.set_maintenance_mode(true);
dbms_output.put_line('after set to true    : '
|| case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);
trg_support_pkg.set_maintenance_mode(false);
dbms_output.put_line('after set to false   : '
|| case when trg_support_pkg.is_maintenance_mode then 'ON' else 'OFF' end);

-- the assignment 5 functions still work
dbms_output.put_line('letter_grade(87.5) = ' || reg_util_pkg.letter_grade(87.5) || ' (expected B)');
dbms_output.put_line('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5) || ' (expected F)');
dbms_output.put_line('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3) || ' (expected 87.5)');
dbms_output.put_line('round_score(91.2)  = ' || reg_util_pkg.round_score(91.2) || ' (expected 91)');
end;
/