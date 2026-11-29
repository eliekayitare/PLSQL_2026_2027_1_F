-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- Integration test: P1-P15
-- Author: Muyango Hirwa Herve | ID: 29276
-- Purpose: test package functionality and session state
-- Rules: R1-R10
-- =====================================================

set serveroutput on;

savepoint integration_test;

-- test data

update students set status = 'Suspended'
where student_id = 1049;

update courses set max_students = 3
where course_id = 115;

begin
registrar_pkg.reset_session;
end;
/

declare
v_message varchar2(200);
v_enrollment_id number;
v_old_gpa number;
v_new_gpa number;

begin

-- P1: Successful enrollment using course id

dbms_output.put_line('===== P1 =====');
registrar_pkg.enroll_student(1010, 103, v_message);
dbms_output.put_line(v_message);

-- P2: Duplicate enrollment using course code

dbms_output.put_line('===== P2 =====');
registrar_pkg.enroll_student(1001, 'CS101', v_message);
dbms_output.put_line(v_message);

-- P3: Low GPA for 500-level course

dbms_output.put_line('===== P3 =====');
registrar_pkg.enroll_student(1016, 'CS501', v_message);
dbms_output.put_line(v_message);

-- P4: Suspended student

dbms_output.put_line('===== P4 =====');
registrar_pkg.enroll_student(1049, 104, v_message);
dbms_output.put_line(v_message);

-- P5: Course full

dbms_output.put_line('===== P5 =====');
registrar_pkg.enroll_student(1020, 'ENG101', v_message);
dbms_output.put_line(v_message);

-- P6: Course not found

dbms_output.put_line('===== P6 =====');
registrar_pkg.enroll_student(1030, 'XX999', v_message);
dbms_output.put_line(v_message);

-- P7: Test overloaded seats_left functions

dbms_output.put_line('===== P7 =====');

dbms_output.put_line('Seats by id: ' ||
reg_util_pkg.seats_left(103));

dbms_output.put_line('Seats by code: ' ||
reg_util_pkg.seats_left('CS202'));

-- P8: Record score for new enrollment

dbms_output.put_line('===== P8 =====');

select max(enrollment_id) into v_enrollment_id
from enrollments
where student_id = 1010 and course_id = 103;

registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
dbms_output.put_line(v_message);

-- P9: Invalid score

dbms_output.put_line('===== P9 =====');

registrar_pkg.record_score(5, 105, v_message);
dbms_output.put_line(v_message);

-- P10: Recalculate student GPA

dbms_output.put_line('===== P10 =====');

registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);

dbms_output.put_line('Old GPA: ' || v_old_gpa);
dbms_output.put_line('New GPA: ' || v_new_gpa);

-- P11: Tuition calculation

dbms_output.put_line('===== P11 =====');

dbms_output.put_line('Student 1001: ' ||
reg_util_pkg.format_rwf(
report_pkg.tuition_for_student(1001)));

dbms_output.put_line('Student 1010: ' ||
reg_util_pkg.format_rwf(
report_pkg.tuition_for_student(1010)));

-- P12: Session summary

dbms_output.put_line('===== P12 =====');

registrar_pkg.print_session_summary;

end;
/
-- Rollback database changes

rollback to integration_test;

-- Verifing that rollback does not reset package variables

begin
dbms_output.put_line('===== POST-ROLLBACK SUMMARY =====');

registrar_pkg.print_session_summary;
end;
/

-- P13: Reset session counters

begin
dbms_output.put_line('===== P13 =====');

registrar_pkg.reset_session;
registrar_pkg.print_session_summary;
end;
/

-- P14: Attempt to access a private function
-- Expected error: PLS-00302
-- Tested separately and commented to allow
-- the full script to execute without errors.

/*
begin
dbms_output.put_line(
registrar_pkg.can_enroll(1010, 103)
);
end;
/
*/

-- P15: Verify rollback

prompt ===== P15 =====

select count(*) as total_enrollments
from enrollments;

select count(*) as total_logs
from registrar_log;

select student_id, gpa
from students
where student_id = 1010;

select student_id, status
from students
where student_id = 1049;

select course_id, max_students
from courses
where course_id = 115;