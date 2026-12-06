-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes and maintenance mode for the triggers
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
set serveroutput on

create or replace package trg_support_pkg is

-- one constant for each error of the rules table
c_err_invalid_student constant pls_integer := -20101;
c_err_student_not_active constant pls_integer := -20102;
c_err_course_full constant pls_integer := -20103;
c_err_invalid_score constant pls_integer := -20104;
c_err_grade_change constant pls_integer := -20105;
c_err_course_in_use constant pls_integer := -20106;
c_err_capacity_too_low constant pls_integer := -20107;
c_err_maintenance_mode constant pls_integer := -20108;
c_err_gpa_too_low constant pls_integer := -20109;

-- raises the error with the standard text of the code, then the detail
procedure raise_error (p_code in pls_integer, p_detail in varchar2 default null);

-- rule R10: switch maintenance mode on or off, and ask if it is on
procedure set_maintenance_mode (p_on in boolean);
function is_maintenance_mode return boolean;

end trg_support_pkg;
/

create or replace package body trg_support_pkg is

-- private: the maintenance flag, it can only be changed through set_maintenance_mode
v_maintenance boolean := false;

-- private: the standard text of each error code
function error_text (p_code in pls_integer) return varchar2 is
begin
return case p_code
when c_err_invalid_student then 'Invalid student data'
when c_err_student_not_active then 'Student is not Active'
when c_err_course_full then 'Course is full'
when c_err_invalid_score then 'Invalid score'
when c_err_grade_change then 'Grade cannot be changed on its own'
when c_err_course_in_use then 'Course is in use'
when c_err_capacity_too_low then 'Capacity is lower than the Active enrollments'
when c_err_maintenance_mode then 'Maintenance mode is on'
when c_err_gpa_too_low then 'GPA is too low for a 500-level course'
else 'Unknown error'
end;
end error_text;

-- standard text first, then the detail when there is one
procedure raise_error (p_code in pls_integer, p_detail in varchar2 default null) is
begin
raise_application_error(p_code, error_text(p_code)
|| case when p_detail is not null then ': ' || p_detail end);
end raise_error;

procedure set_maintenance_mode (p_on in boolean) is
begin
v_maintenance := nvl(p_on, false);
end set_maintenance_mode;

function is_maintenance_mode return boolean is
begin
return v_maintenance;
end is_maintenance_mode;

end trg_support_pkg;
/

-- ===========================================
-- TEST: the package before any trigger exists
-- ===========================================
-- test 1: raise_error with two codes, each in its own inner block
begin
begin
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
exception
when others then
dbms_output.put_line('SQLCODE = ' || sqlcode || ' | ' || sqlerrm);
if sqlcode = trg_support_pkg.c_err_course_full then
dbms_output.put_line('PASS: the code is the constant c_err_course_full');
else
dbms_output.put_line('FAIL');
end if;
end;

begin
trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
exception
when others then
dbms_output.put_line('SQLCODE = ' || sqlcode || ' | ' || sqlerrm);
if sqlcode = trg_support_pkg.c_err_gpa_too_low then
dbms_output.put_line('PASS: the code is the constant c_err_gpa_too_low');
else
dbms_output.put_line('FAIL');
end if;
end;
end;
/

-- test 2: the assignment 5 functions still give the right values
begin
dbms_output.put_line('letter_grade: 95=' || reg_util_pkg.letter_grade(95)
|| ' 85=' || reg_util_pkg.letter_grade(85)
|| ' 75=' || reg_util_pkg.letter_grade(75)
|| ' 65=' || reg_util_pkg.letter_grade(65)
|| ' 50=' || reg_util_pkg.letter_grade(50)
|| ' null=' || nvl(reg_util_pkg.letter_grade(null), 'null'));
dbms_output.put_line('round_score: 87.3=' || reg_util_pkg.round_score(87.3)
|| ' 87.2=' || reg_util_pkg.round_score(87.2)
|| ' 87.75=' || reg_util_pkg.round_score(87.75));
end;
/

-- test 3: maintenance mode starts off, and only the procedure changes it
begin
dbms_output.put_line('at the start on? ' || case when trg_support_pkg.is_maintenance_mode then 'yes' else 'no' end);
trg_support_pkg.set_maintenance_mode(true);
dbms_output.put_line('after on, on? ' || case when trg_support_pkg.is_maintenance_mode then 'yes' else 'no' end);
trg_support_pkg.set_maintenance_mode(false);
dbms_output.put_line('after off, on? ' || case when trg_support_pkg.is_maintenance_mode then 'yes' else 'no' end);
end;
