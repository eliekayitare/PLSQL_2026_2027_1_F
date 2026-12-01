set serveroutput on;

-- Run this entire file using F5. All data edits in the block are rolled back.
declare
    v_message varchar2(250);
    v_new_enrollment enrollments.enrollment_id%type;
    v_old number;
    v_new number;
    v_rows number;
    v_logs number;
begin
    registrar_pkg.reset_session;
    update students set status = 'Suspended' where student_id = 1049;
    update courses set max_students = 3 where course_id = 115;

    registrar_pkg.enroll_student(1010, 103, v_message);
    dbms_output.put_line('P1: ' || v_message);
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    dbms_output.put_line('P2: ' || v_message);
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    dbms_output.put_line('P3: ' || v_message);
    registrar_pkg.enroll_student(1049, 104, v_message);
    dbms_output.put_line('P4: ' || v_message);
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    dbms_output.put_line('P5: ' || v_message);
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    dbms_output.put_line('P6: ' || v_message);

    dbms_output.put_line('P7 ID: ' || reg_util_pkg.seats_left(103));
    dbms_output.put_line('P7 code: ' || reg_util_pkg.seats_left('CS202'));

    select max(enrollment_id) into v_new_enrollment
    from enrollments where student_id = 1010 and course_id = 103;
    registrar_pkg.record_score(v_new_enrollment, 87.3, v_message);
    dbms_output.put_line('P8: ' || v_message);
    registrar_pkg.record_score(5, 105, v_message);
    dbms_output.put_line('P9: ' || v_message);

    registrar_pkg.recalculate_gpa(1010, v_old, v_new);
    dbms_output.put_line('P10: ' || v_old || ' -> ' || v_new);

    dbms_output.put_line('P11 1001: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)));
    dbms_output.put_line('P11 1010: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    dbms_output.put_line('P12: Session summary');
    registrar_pkg.print_session_summary;
    registrar_pkg.reset_session;
    dbms_output.put_line('P13: After reset');
    registrar_pkg.print_session_summary;

    rollback;
    select count(*) into v_rows from enrollments;
    select count(*) into v_logs from registrar_log;
    dbms_output.put_line('P15: Enrollments after rollback: ' || v_rows);
    dbms_output.put_line('P15: Log rows after rollback: ' || v_logs);
exception
    when others then
        dbms_output.put_line('Test error: ' || sqlerrm);
        rollback;
end;
/

-- P14: run this statement separately, capture PLS-00302, then comment it out.
-- begin
--     dbms_output.put_line(registrar_pkg.can_enroll(1010, 103));
-- end;
-- /

select count(*) as enrollments_after_rollback from enrollments;
select count(*) as log_rows_after_rollback from registrar_log;
