-- =====================================================================
-- 06_integration_test.sql  --  PHASE 5.1: integration test P1-P15
-- Run order: after 05. ONE transaction, ends with ROLLBACK.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;
rollback;   -- start from a clean transaction

-- ---------------------------------------------------------------------
-- State before the test, kept in bind variables so it can be compared
-- after the ROLLBACK (nothing is typed: 70 on my copy, 75 on standard)
-- ---------------------------------------------------------------------
variable v_enr_before number
variable v_log_max    number

begin
    select count(*)            into :v_enr_before from enrollments;
    select nvl(max(log_id), 0) into :v_log_max    from registrar_log;
end;
/

print v_enr_before
print v_log_max

-- ===========================================
-- TESTS P1-P13 (one anonymous block, same transaction)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
declare
    v_msg      varchar2(400);
    v_enr_id   number;
    v_before   number;
    v_after    number;
    v_old      number;
    v_new      number;
begin
    -- counters must count this test only (state may remain from earlier runs)
    registrar_pkg.reset_session;

    -- ----- test conditions -----
    update students set status = 'Suspended' where student_id = 1049;
    dbms_output.put_line('Setup: student 1049 Suspended (' || sql%rowcount || ' row)');
    update courses set max_students = 3 where course_id = 115;
    dbms_output.put_line('Setup: course 115 max_students = 3 (' || sql%rowcount || ' row)');
    dbms_output.put_line('');

    -- ----- P1-P6: enrollment by ID and by code -----
    registrar_pkg.enroll_student(1010, 103, v_msg);
    dbms_output.put_line('P1  enroll_student(1010, 103)      -> ' || v_msg);

    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    dbms_output.put_line('P2  enroll_student(1001, ''CS101'')  -> ' || v_msg);

    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    dbms_output.put_line('P3  enroll_student(1016, ''CS501'')  -> ' || v_msg);

    registrar_pkg.enroll_student(1049, 104, v_msg);
    dbms_output.put_line('P4  enroll_student(1049, 104)      -> ' || v_msg);

    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    dbms_output.put_line('P5  enroll_student(1020, ''ENG101'') -> ' || v_msg);

    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    dbms_output.put_line('P6  enroll_student(1030, ''XX999'')  -> ' || v_msg);

    -- ----- P7: both versions of seats_left must agree -----
    dbms_output.put_line('P7  seats_left(103) = ' || reg_util_pkg.seats_left(103)
                         || ', seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

    -- ----- P8: score for the enrollment created in P1 (ID found with SQL) -----
    select enrollment_id into v_enr_id
    from enrollments
    where student_id = 1010 and course_id = 103;

    registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
    dbms_output.put_line('P8  record_score(' || v_enr_id || ', 87.3)       -> ' || v_msg);

    -- ----- P9: invalid score, stored score must not change -----
    select score into v_before from enrollments where enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_msg);
    select score into v_after  from enrollments where enrollment_id = 5;
    dbms_output.put_line('P9  record_score(5, 105)           -> ' || v_msg
                         || ' | score before ' || v_before || ', after ' || v_after);

    -- ----- P10: GPA -----
    registrar_pkg.recalculate_gpa(1010, v_old, v_new);
    dbms_output.put_line('P10 recalculate_gpa(1010)          -> '
                         || to_char(v_old, 'FM0.00') || ' -> ' || to_char(v_new, 'FM0.00'));

    -- ----- P11: tuition -----
    dbms_output.put_line('P11 tuition 1001 = '
        || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
        || ', tuition 1010 = '
        || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    -- ----- P12: session summary -----
    dbms_output.put_line('');
    dbms_output.put_line('P12');
    registrar_pkg.print_session_summary;

    -- ----- P13: reset, then summary -----
    dbms_output.put_line('');
    dbms_output.put_line('P13');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
end;
/

-- ===========================================
-- P14: a private routine cannot be called from outside the package.
-- Expected: PLS-00302: component 'CAN_ENROLL' must be declared.
-- Run once for the screenshot, then this block is commented out so
-- the script runs without errors.
-- ===========================================
/*
declare
    v_result varchar2(30);
begin
    v_result := registrar_pkg.can_enroll(1010, 103);
end;
/
*/

-- Log rows written by the test, still inside the transaction
select action, count(*) as log_rows
from registrar_log
where log_id > :v_log_max
group by action
order by action;

-- ===========================================
-- END OF TRANSACTION: undo everything
-- ===========================================
rollback;

-- ===========================================
-- P15: proof that the database is back to its state before the test
-- ===========================================
select count(*)                                      as enrollments_now,
       :v_enr_before                                 as enrollments_before,
       case when count(*) = :v_enr_before
            then 'BACK TO ORIGINAL' else 'DIFFERENT' end as p15_enrollments
from enrollments;

select count(*) as test_rows_left_in_log     -- must be 0
from registrar_log
where log_id > :v_log_max;

select status       as student_1049_status   from students where student_id = 1049;
select max_students as course_115_max        from courses  where course_id  = 115;

-- ===========================================
-- README question 3: package state vs ROLLBACK.
-- One enrollment, ROLLBACK, then the summary BEFORE reset_session.
-- ===========================================
declare
    v_msg varchar2(400);
begin
    registrar_pkg.enroll_student(1010, 103, v_msg);
    dbms_output.put_line('Q3 demo: ' || v_msg);
end;
/

rollback;

begin
    registrar_pkg.print_session_summary;   -- observe: is "Enrolled" 0 or 1?
    registrar_pkg.reset_session;
end;
/

select count(*) as enrollments_after_q3_demo from enrollments;