-- ==========================================
-- package:trg_support_pkg
-- purpose:shared logic of the triggers: one constant for every error code,
-- one procedure that raises every error with the same message
-- format, and the maintenance mode switch (rule r10)
-- Name:Musabwa Kagisha Jemuel
-- Id:20251SEN172
-- ==========================================
create or replace package trg_support_pkg as

  -- error codes: one constant for every error of the rules table
  c_err_invalid_student    constant pls_integer := -20101;
  c_err_student_not_active constant pls_integer := -20102;
  c_err_course_full        constant pls_integer := -20103;
  c_err_invalid_score      constant pls_integer := -20104;
  c_err_grade_change       constant pls_integer := -20105;
  c_err_course_in_use      constant pls_integer := -20106;
  c_err_capacity_too_low   constant pls_integer := -20107;
  c_err_maintenance_mode   constant pls_integer := -20108;
  c_err_gpa_too_low        constant pls_integer := -20109;

  procedure raise_error(p_code   in pls_integer,
                        p_detail in varchar2 default null);

  procedure set_maintenance_mode(p_on in boolean);

  function is_maintenance_mode return boolean;

end trg_support_pkg;
/
show errors package trg_support_pkg

create or replace package body trg_support_pkg as

  g_maintenance_mode boolean := false;

  -- ------------------------------------------------------------
  -- function:error_text 
  -- purpose:returns the standard text of an error code
  -- params:p_code (in) - one of the c_err_ constants
  -- rules:r1 to r11 
  -- ------------------------------------------------------------
  function error_text(p_code in pls_integer) return varchar2 is
  begin
    return case p_code
             when c_err_invalid_student    then 'Invalid student data'
             when c_err_student_not_active then 'Student is not active'
             when c_err_course_full        then 'Course is full'
             when c_err_invalid_score      then 'Invalid score'
             when c_err_grade_change       then 'Grade cannot be changed on its own'
             when c_err_course_in_use      then 'Course is in use'
             when c_err_capacity_too_low   then 'Capacity is lower than the active enrollments'
             when c_err_maintenance_mode   then 'Maintenance mode is on'
             when c_err_gpa_too_low        then 'Gpa is too low for this course'
             else 'Unknown error'
           end;
  end error_text;

  -- ------------------------------------------------------------
  -- procedure:raise_error
  -- purpose:raises an application error with the standard text of the
  -- code followed by the detail, so that all messages have the
  -- format, for example
  -- 'ora-20103: course is full: cs202 has 25 of 25 seats taken'
  -- p_detail (in) - optional extra text
  -- rules:r1 to r11
  -- ------------------------------------------------------------
  procedure raise_error(p_code   in pls_integer,
                        p_detail in varchar2 default null) is
  begin
    raise_application_error(p_code,
                            error_text(p_code)
                            || case when p_detail is not null
                                    then ': ' || p_detail end);
  end raise_error;

  -- ------------------------------------------------------------
  -- procedure:set_maintenance_mode
  -- purpose:switches the maintenance mode on or off
  -- rules:r10
  -- ------------------------------------------------------------
  procedure set_maintenance_mode(p_on in boolean) is
  begin
    g_maintenance_mode := nvl(p_on, false);
  end set_maintenance_mode;

  -- ------------------------------------------------------------
  -- function:is_maintenance_mode
  -- purpose:tells whether the maintenance mode is on
  -- rules:r10
  -- ------------------------------------------------------------
  function is_maintenance_mode return boolean is
  begin
    return g_maintenance_mode;
  end is_maintenance_mode;

end trg_support_pkg;
/
show errors package body trg_support_pkg

set serveroutput on size unlimited
begin

  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'cs202 has 25 of 25 seats taken');
  exception
    when others then
      dbms_output.put_line('test 1 | sqlcode = ' || sqlcode);
      dbms_output.put_line('test 1 | sqlerrm = ' || sqlerrm);
      dbms_output.put_line('test 1 | '
        || case when sqlcode = trg_support_pkg.c_err_course_full
                then 'pass' else 'fail' end);
  end;

  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
  exception
    when others then
      dbms_output.put_line('test 2 | sqlcode = ' || sqlcode);
      dbms_output.put_line('test 2 | sqlerrm = ' || sqlerrm);
      dbms_output.put_line('test 2 | '
        || case when sqlcode = trg_support_pkg.c_err_invalid_score
                then 'pass' else 'fail' end);
  end;

  dbms_output.put_line('test 3 | at the start: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);
  trg_support_pkg.set_maintenance_mode(true);
  dbms_output.put_line('test 3 | after set true: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);
  trg_support_pkg.set_maintenance_mode(false);
  dbms_output.put_line('test 3 | after set false: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);

  dbms_output.put_line('test 4 | letter_grade(95) = ' || reg_util_pkg.letter_grade(95)
    || ' | letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5)
    || ' | letter_grade(null) is null: '
    || case when reg_util_pkg.letter_grade(null) is null then 'yes' else 'no' end);
  dbms_output.put_line('test 4 | round_score(87.3) = '
    || to_char(reg_util_pkg.round_score(87.3), 'fm990.0')
    || ' | round_score(87.2) = ' || to_char(reg_util_pkg.round_score(87.2), 'fm990.0'));
end;
/
