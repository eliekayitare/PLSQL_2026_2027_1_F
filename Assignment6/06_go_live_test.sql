-- =====================================================
-- ADVENTIST UNIVERSITY OF CENTRAL AFRICA (AUCA)
-- Course: INSY 8311 - Database Development with PL/SQL
-- Assignment 6: Guarding the Registrar Data - Triggers
-- File: 06_go_live_test.sql
-- Phase 5: Go-Live Integration Test
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- =====================================================
set serveroutput on size unlimited;
set autocommit off;
whenever sqlerror exit failure rollback

-- Run once on the clean lab database.
declare
    v_count number;
begin
    select count(*) into v_count from enrollment_audit;
    if v_count <> 0 then
        raise_application_error(-20990, 'Audit table must be empty before testing');
    end if;
    trg_support_pkg.set_maintenance_mode(false);
end;
/
savepoint go_live_test;

prompt G1 - Normalize existing grades
update enrollments set score = score where score is not null;
select count(*) as grade_mismatches from enrollments where score is not null and nvl(grade, '?') <> reg_util_pkg.letter_grade(score);
select action, count(*) as total from enrollment_audit group by action;

prompt G2 - Student formatting and defaults
insert into students (student_id, first_name, last_name, email) values (9991, '  jane  ', 'DOE', 'Jane.DOE@Example.COM');
select student_id, first_name, last_name, email, status from students where student_id = 9991;

prompt G3 - Invalid email
begin
    insert into students (student_id, first_name, last_name, email) values (9992, 'John', 'Test', 'invalid-email');
    raise_application_error(-20991, 'FAIL G3: Expected rejection');
exception
    when others then
        if sqlcode = -20101 then
            dbms_output.put_line('PASS G3: ' || sqlerrm);
        else
            raise;
        end if;
end;
/

prompt G4 - Invalid student status
begin
    update students set status = 'Expelled' where student_id = 1001;
    raise_application_error(-20991, 'FAIL G4: Expected rejection');
exception
    when others then
        if sqlcode = -20101 then
            dbms_output.put_line('PASS G4: ' || sqlerrm);
        else
            raise;
        end if;
end;
/

prompt G5 - Enrollment defaults
variable new_id number
begin
    select nvl(max(enrollment_id), 0) + 1 into :new_id from enrollments;
    insert into enrollments (enrollment_id, student_id, course_id) values (:new_id, 1010, 103);
end;
/
select enrollment_id, student_id, course_id, enrollment_date, status from enrollments where enrollment_id = :new_id;
select enrollment_id, action, new_status from enrollment_audit where enrollment_id = :new_id;

prompt G6 - GPA restriction
begin
    insert into enrollments (enrollment_id, student_id, course_id) select nvl(max(enrollment_id), 0) + 1, 1016, 110 from enrollments;
    raise_application_error(-20991, 'FAIL G6: Expected rejection');
exception
    when others then
        if sqlcode = -20109 then
            dbms_output.put_line('PASS G6: ' || sqlerrm);
        else
            raise;
        end if;
end;
/

prompt G7 - Student status cascade
update students set status = 'Suspended' where student_id = 1049;
select student_id, status from students where student_id = 1049;
select enrollment_id, student_id, course_id, status from enrollments where student_id = 1049;
select enrollment_id, action, old_status, new_status from enrollment_audit where student_id = 1049 order by audit_id;

prompt G8 - Suspended student
begin
    insert into enrollments (enrollment_id, student_id, course_id) select nvl(max(enrollment_id), 0) + 1, 1049, 105 from enrollments;
    raise_application_error(-20991, 'FAIL G8: Expected rejection');
exception
    when others then
        if sqlcode = -20102 then
            dbms_output.put_line('PASS G8: ' || sqlerrm);
        else
            raise;
        end if;
end;
/

prompt G9 - Reduce course capacity
update courses set max_students = 3 where course_id = 115;
select course_id, course_code, max_students from courses where course_id = 115;
select count(*) as active_enrollments from enrollments where course_id = 115 and status = 'Active';

prompt G10 - Full course
begin
    insert into enrollments (enrollment_id, student_id, course_id) select nvl(max(enrollment_id), 0) + 1, 1020, 115 from enrollments;
    raise_application_error(-20991, 'FAIL G10: Expected rejection');
exception
    when others then
        if sqlcode = -20103 then
            dbms_output.put_line('PASS G10: ' || sqlerrm);
        else
            raise;
        end if;
end;
/

prompt G11 - Invalid capacity reduction
begin
    update courses set max_students = 2 where course_id = 115;
    raise_application_error(-20991, 'FAIL G11: Expected rejection');
exception
    when others then
        if sqlcode = -20107 then
            dbms_output.put_line('PASS G11: ' || sqlerrm);
        else
            raise;
        end if;
end;
/
select course_id, max_students from courses where course_id = 115;

prompt G12 - Score rounding and grade calculation
update enrollments set score = 87.3 where enrollment_id = :new_id;
select enrollment_id, score, grade from enrollments where enrollment_id = :new_id;
select enrollment_id, action, old_score, new_score, old_grade, new_grade from enrollment_audit where enrollment_id = :new_id order by audit_id;

prompt G13 - Invalid score
begin
    update enrollments set score = 105 where enrollment_id = 5;
    raise_application_error(-20991, 'FAIL G13: Expected rejection');
exception
    when others then
        if sqlcode = -20104 then
            dbms_output.put_line('PASS G13: ' || sqlerrm);
        else
            raise;
        end if;
end;
/
select enrollment_id, score, grade from enrollments where enrollment_id = 5;

prompt G14 - Direct grade modification
begin
    update enrollments set grade = 'A' where enrollment_id = 5;
    raise_application_error(-20991, 'FAIL G14: Expected rejection');
exception
    when others then
        if sqlcode = -20105 then
            dbms_output.put_line('PASS G14: ' || sqlerrm);
        else
            raise;
        end if;
end;
/
select enrollment_id, score, grade from enrollments where enrollment_id = 5;

prompt G15 - Course deletion
begin
    delete from courses where course_id = 101;
    raise_application_error(-20991, 'FAIL G15: Expected rejection');
exception
    when others then
        if sqlcode = -20106 then
            dbms_output.put_line('PASS G15: ' || sqlerrm);
        else
            raise;
        end if;
end;
/
select course_id, course_code, course_name from courses where course_id = 101;

prompt G16 - Maintenance mode
begin
    trg_support_pkg.set_maintenance_mode(true);
    begin
        delete from enrollments where enrollment_id = 75;
        raise_application_error(-20991, 'FAIL G16: Deletion allowed');
    exception
        when others then
            if sqlcode = -20108 then
                dbms_output.put_line('PASS G16: ' || sqlerrm);
            else
                raise;
            end if;
    end;
    trg_support_pkg.set_maintenance_mode(false);
    dbms_output.put_line('PASS: Maintenance mode disabled');
exception
    when others then
        trg_support_pkg.set_maintenance_mode(false);
        raise;
end;
/
select enrollment_id, student_id, course_id from enrollments where enrollment_id = 75;

prompt G17 - Final audit verification (expected I=1 U=73 D=0)
select count(case when action = 'I' then 1 end) as inserts,
       count(case when action = 'U' then 1 end) as updates,
       count(case when action = 'D' then 1 end) as deletes,
       count(*) as total_audit_records
from enrollment_audit;
select enrollment_id, action, old_score, new_score, old_grade, new_grade from enrollment_audit where enrollment_id = :new_id order by audit_id;

declare
    v_i number;
    v_u number;
    v_d number;
begin
    select count(case when action = 'I' then 1 end), count(case when action = 'U' then 1 end), count(case when action = 'D' then 1 end) into v_i, v_u, v_d from enrollment_audit;
    if v_i = 1 and v_u = 73 and v_d = 0 then
        dbms_output.put_line('PASS G17: Audit counts correct');
    else
        dbms_output.put_line('FAIL G17: Unexpected audit counts');
    end if;
end;
/

prompt G18 - Final rollback and database restoration
rollback to go_live_test;
select count(*) as total_enrollments from enrollments;
select count(*) as total_students from students;
select course_id, max_students from courses where course_id = 115;
select count(*) as total_audit_records from enrollment_audit;
select student_id, status from students where student_id = 1049;
rollback;
whenever sqlerror continue none
