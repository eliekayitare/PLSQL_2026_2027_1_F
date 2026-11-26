-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 5.1: integration test
-- Lorie Altessa UGANJE - 28820
--
-- everything from the test conditions to the summary is one transaction
-- (no ddl, no commit, and the packages never commit - r9). the rollback at
-- the end undoes all of it, so the script gives the same results every run.
-- run with f5 (script mode): the bind variable needs it.

set serveroutput on

----------- start marker ---------------------------
-- the last log_id before the test, so the rows of this run can be found later
variable g_start_log_id number
begin
    select nvl(max(log_id), 0) into :g_start_log_id from registrar_log;
end;
/

-- enrollments before the test (expected 75)
select count(*) as enrollments_before from enrollments;

----------- test conditions + p1 to p13 ---------------------------
declare
    v_message   varchar2(200);
    v_enr_id    enrollments.enrollment_id%type;
    v_old_gpa   number;
    v_new_gpa   number;
    v_seats_id  number;
    v_seats_cd  number;
begin
    dbms_output.put_line('===== test conditions =====');
    update students set status = 'Suspended' where student_id = 1049;
    dbms_output.put_line('student 1049 suspended (' || sql%rowcount || ' row)');
    update courses set max_students = 3 where course_id = 115;
    dbms_output.put_line('course 115 max_students = 3 (' || sql%rowcount || ' row)');

    -- start counting from zero, whatever ran earlier in this session
    registrar_pkg.reset_session;

    dbms_output.put_line('===== enrollments =====');
    registrar_pkg.enroll_student(1010, 103, v_message);
    dbms_output.put_line('P1  enroll_student(1010, 103)      -> ' || v_message);

    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    dbms_output.put_line('P2  enroll_student(1001, ''CS101'')  -> ' || v_message);

    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    dbms_output.put_line('P3  enroll_student(1016, ''CS501'')  -> ' || v_message);

    registrar_pkg.enroll_student(1049, 104, v_message);
    dbms_output.put_line('P4  enroll_student(1049, 104)      -> ' || v_message);

    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    dbms_output.put_line('P5  enroll_student(1020, ''ENG101'') -> ' || v_message);

    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    dbms_output.put_line('P6  enroll_student(1030, ''XX999'')  -> ' || v_message);

    dbms_output.put_line('===== seats (overloading) =====');
    v_seats_id := reg_util_pkg.seats_left(103);
    v_seats_cd := reg_util_pkg.seats_left('CS202');
    dbms_output.put_line('P7  seats_left(103) = ' || v_seats_id
                         || ', seats_left(''CS202'') = ' || v_seats_cd);

    dbms_output.put_line('===== scores =====');
    -- the enrollment created in p1, found with sql instead of typed
    select enrollment_id into v_enr_id
    from   enrollments
    where  student_id = 1010 and course_id = 103;

    registrar_pkg.record_score(v_enr_id, 87.3, v_message);
    dbms_output.put_line('P8  record_score(' || v_enr_id || ', 87.3) -> ' || v_message);

    registrar_pkg.record_score(5, 105, v_message);
    dbms_output.put_line('P9  record_score(5, 105)    -> ' || v_message);

    dbms_output.put_line('===== gpa =====');
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    dbms_output.put_line('P10 recalculate_gpa(1010) -> ' || to_char(v_old_gpa, 'fm0.00')
                         || ' -> ' || to_char(v_new_gpa, 'fm0.00'));

    dbms_output.put_line('===== tuition =====');
    dbms_output.put_line('P11 tuition 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                         || ', tuition 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    dbms_output.put_line('===== P12 session summary =====');
    registrar_pkg.print_session_summary;

    dbms_output.put_line('===== P13 reset_session, then summary =====');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
end;
/

-- p7 again from sql (both overloads in one query)
select reg_util_pkg.seats_left(103)     as seats_by_id,
       reg_util_pkg.seats_left('CS202') as seats_by_code
from   dual;

-- p9 proof: enrollment 5's score is unchanged
select enrollment_id, score, grade from enrollments where enrollment_id = 5;

-- still inside the transaction: the log rows written by this test
select log_id, action, student_id, course_id, details
from   registrar_log
where  log_id > :g_start_log_id
order by log_id;

----------- p14: private routine called from outside ---------------------------
-- can_enroll is declared only in the package body, so it is not visible here.
-- uncommenting this block fails to compile with:
--   PLS-00302: component 'CAN_ENROLL' must be declared
-- (screenshot taken, then commented out again so the script runs without error)
--
-- declare
--     v_answer varchar2(30);
-- begin
--     v_answer := registrar_pkg.can_enroll(1010, 103);
--     dbms_output.put_line(v_answer);
-- end;
-- /

----------- clean up ---------------------------
rollback;

----------- p15: after rollback ---------------------------
-- back to 75 enrollments
select count(*) as enrollments_after from enrollments;

-- no rows from this test left in registrar_log (expected 0)
select count(*) as test_rows_in_log
from   registrar_log
where  log_id > :g_start_log_id;

-- the test conditions are undone too
select student_id, status from students where student_id = 1049;
select course_id, max_students from courses where course_id = 115;

----------- readme question 3 ---------------------------
-- summary again after the rollback (reset_session was the last call in the test block)
begin
    registrar_pkg.print_session_summary;
end;
/
