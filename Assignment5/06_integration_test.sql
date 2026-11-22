-- ===========================================
-- file    : 06_integration_test.sql
-- phase   : 5 - integration test
-- purpose : run p1..p14 in one transaction, print the session ,summary, then rollback and prove nothing was kept
-- author  : HIRWA KAYIHURA kevin | id: 29019
-- ===========================================

set serveroutput on 

update students set status = 'Suspended' where student_id = 1049;
update courses set max_students = 3 where course_id = 115;

-- =========================P1===================================================

declare 
    v_message varchar2(200);
begin 
    registrar_pkg.enroll_student(1010,103,v_message);
    dbms_output.put_line('P1: ' || v_message);
end;
/

-- =========================P2===================================================

declare 
    v_message varchar2(200);
begin
    registrar_pkg.enroll_student(1001, 'CS101',v_message);
    dbms_output.put_line('P2: ' || v_message);
end;
/

-- =========================P3===================================================

declare
    v_message varchar2(200);
begin
    registrar_pkg.enroll_student(1016, 'CS501',v_message);
    dbms_output.put_line('P3: ' || v_message);
    
end;
/

-- =========================P4===================================================

declare
    v_message varchar2(200);
begin
    registrar_pkg.enroll_student(1049, 104,v_message);
    dbms_output.put_line('P4: ' || v_message);
    
end;
/

-- =========================P5===================================================

declare
    v_message varchar2(200);
begin
    registrar_pkg.enroll_student(1020, 'ENG101',v_message);
    dbms_output.put_line('P5: ' || v_message);
    
end;
/


-- =========================P6===================================================

declare
  v_msg varchar2(200);
begin
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  dbms_output.put_line('P6: ' || v_msg);
end;
/

-- =========================P7===================================================

-- select reg_util_pkg.seats_left(103)as seats_id, reg_util_pkg.seats_left('CS202') as seats_code from dual;

-- =========================P8===================================================

declare
  v_message varchar2(200);
  emp_id number;
begin
  select enrollment_id into emp_id from enrollments where student_id = 1010 and course_id = 103;

  registrar_pkg.record_score(emp_id, 87.3, v_message);
  dbms_output.put_line('P8: ' || v_message);
end;
/
-- =========================P9===================================================

declare
  v_message varchar2(200);
begin
  registrar_pkg.record_score(5, 105, v_message);
  dbms_output.put_line('P9: ' || v_message);
end;
/

-- =========================P10===================================================

declare
  v_old number;
  v_new number;
begin
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  dbms_output.put_line('p10: ' || v_old || ' -> ' || v_new);
end;
/

-- =========================P11===================================================

-- select reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) as t_1001,
--     reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)) as t_1010
-- from dual;
-- =========================P12===================================================

begin
  dbms_output.put_line('--- P12 session summary ---');
  registrar_pkg.print_session_summary;
end;
/
-- =========================P13===================================================

begin
  registrar_pkg.reset_session;
  dbms_output.put_line('--- P13 after reset ---');
  registrar_pkg.print_session_summary;
end;
/
-- =========================P14===================================================

-- p14: can_enroll is private, calling it from outside fails to compile with pls-00302. 
-- declare
--   v_r varchar2(30);
-- begin
--   v_r := registrar_pkg.can_enroll(1010, 103);
-- end;
-- /

-- =========================P15===================================================
rollback;

-- select count(*) as enrollment_count from enrollments;
select count(*) as log_rows        from registrar_log;

