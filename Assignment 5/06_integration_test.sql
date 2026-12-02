
-- ===========================================
-- file    : 06_integration_test.sql
-- phase   : 5 - integration test
-- purpose : run p1..p14 in one transaction, print the session ,summary, then rollback and prove nothing was kept
-- author  : Umulisa Rugira Cynthia | id:29581
-- ===========================================

set serveroutput on;

update students
set status = 'Suspended'
where student_id = 1049;

update courses
set max_students = 3
where course_id = 115;
declare
    v_message varchar2(400);
begin
    -- p1: student enrolled
    registrar_pkg.enroll_student(1010, 103, v_message);
    dbms_output.put_line('p1: ' || v_message);

    -- p2: already enrolled
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    dbms_output.put_line('p2: ' || v_message);

    -- p3: GPA TOO LOW
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    dbms_output.put_line('p3: ' || v_message);

    -- p4: student not ACTIVE
    registrar_pkg.enroll_student(1049, 104, v_message);
    dbms_output.put_line('p4: ' || v_message);

    -- p5: course is full
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    dbms_output.put_line('p5: ' || v_message);

    -- p6: course NOT FOUND
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    dbms_output.put_line('p6: ' || v_message);

end;
/
-----P7------
select
    reg_util_pkg.seats_left(103) as seats_by_id,
    reg_util_pkg.seats_left('CS202') as seats_by_code
from dual;

-- TESTING RECORDING SCORES
select enrollment_id
from enrollments
where student_id = 1010
and course_id = 103;

declare
    v_enrollment_id number;
    v_message varchar2(400);
begin
    select enrollment_id
    into v_enrollment_id
    from enrollments
    where student_id = 1010
    and course_id = 103;

    -- p8: valid score
    registrar_pkg.record_score(
    v_enrollment_id, 87.3, v_message);
    dbms_output.put_line('p8: ' || v_message);

    -- p9: invalid score
    registrar_pkg.record_score(5,105,v_message);
    dbms_output.put_line('p9: ' || v_message);
end;
/
-----P10------
declare
    v_old_gpa number;
    v_new_gpa number;
begin
    registrar_pkg.recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    dbms_output.put_line('old gpa: ' || v_old_gpa);
    dbms_output.put_line('new gpa: ' || v_new_gpa);
end;
/

-----P11------
select
    report_pkg.tuition_for_student(1001) as student_1001_tuition,
    report_pkg.tuition_for_student(1010) as student_1010_tuition
from dual;

-----P12------
begin
    registrar_pkg.print_session_summary;
end;
/

-----P13------
begin
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
end;
/
-----P14------
begin
    dbms_output.put_line(registrar_pkg.can_enroll(1010, 103));
end;
/
-----P15------
rollback;

select count(*) as total_enrollments
from enrollments;

-- Checking log table
select * from registrar_log
where details like '%student enrolled%'
or details like '%invalid score%';