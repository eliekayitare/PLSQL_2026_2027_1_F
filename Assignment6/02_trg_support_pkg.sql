-- =====================================================
-- assignment 6: guarding the registrar data
-- phase 1: trigger support package
-- author: Muyango Hirwa Herve | id: 29276
-- =====================================================

set serveroutput on;
-- package specification
create or replace package trg_support_pkg as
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
-- package body
create or replace package body trg_support_pkg as
v_maintenance_mode boolean := false;

-- private function for standard error messages
function error_message(p_code in pls_integer) return varchar2 is
begin
case p_code
when c_err_invalid_student then return 'Invalid student data';
when c_err_student_not_active then return 'Student is not Active';
when c_err_course_full then return 'Course is full';
when c_err_invalid_score then return 'Invalid score';
when c_err_grade_change then return 'Grade cannot be changed alone';
when c_err_course_in_use then return 'Course has enrollments';
when c_err_capacity_too_low then return 'Capacity is too low';
when c_err_maintenance_mode then return 'Enrollment maintenance mode is ON';
when c_err_gpa_too_low then return 'GPA is too low';
else return 'Unknown registrar error';
end case;
end error_message;

-- public procedure to raise errors
procedure raise_error(p_code in pls_integer, p_detail in varchar2 default null) is
v_message varchar2(400);
begin
v_message := error_message(p_code);
if p_detail is not null then
v_message := v_message || ': ' || p_detail;
end if;
raise_application_error(p_code, v_message);
end raise_error;

-- public procedure to change maintenance mode
procedure set_maintenance_mode(p_on in boolean) is
begin
v_maintenance_mode := p_on;
end set_maintenance_mode;

-- public function to check maintenance mode
function is_maintenance_mode return boolean is
begin
return v_maintenance_mode;
end is_maintenance_mode;
end trg_support_pkg;
/

-- verify package compilation
select object_name, object_type, status 
from user_objects 
where object_name = 'TRG_SUPPORT_PKG' 
order by object_type;

-- test two different error codes
declare
begin
begin
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has no available seats');
exception
when others then
dbms_output.put_line('test 1: ' || sqlcode || ' - ' || sqlerrm);
if sqlcode = trg_support_pkg.c_err_course_full then
dbms_output.put_line('test 1 passed');
else
dbms_output.put_line('test 1 failed');
end if;
end;
begin
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score, 'score must be between 0 and 100');
exception
when others then
dbms_output.put_line('test 2: ' || sqlcode || ' - ' || sqlerrm);
if sqlcode = trg_support_pkg.c_err_invalid_score then
dbms_output.put_line('test 2 passed');
else
dbms_output.put_line('test 2 failed');
end if;
end;
end;
/

-- test assignment 5 utility functions
select reg_util_pkg.letter_grade(87.3) as grade, reg_util_pkg.round_score(87.3) as rounded_score 
from dual;

-- test maintenance mode
begin
trg_support_pkg.set_maintenance_mode(true);
if trg_support_pkg.is_maintenance_mode then
dbms_output.put_line('maintenance mode is on');
end if;
trg_support_pkg.set_maintenance_mode(false);
if not trg_support_pkg.is_maintenance_mode then
dbms_output.put_line('maintenance mode is off');
end if;
end;
/