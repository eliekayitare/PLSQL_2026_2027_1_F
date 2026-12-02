-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 5.1: Go-Live test
-- Lorie Altessa UGANJE - 28820
--
-- only plain sql (insert / update / delete) is used, never registrar_pkg, to
-- prove the rules hold even when someone bypasses the module. every test is
-- its own inner block. g1-g17 run in one transaction (no ddl, no commit, and
-- the triggers never commit); the rollback at the end undoes all of it.
-- run with f5 (script mode): the bind variable needs it.

set serveroutput on size unlimited

----------- start marker ---------------------------
-- the last audit_id before the test, so the rows of this run can be counted
variable g_start_audit_id number
begin
    select nvl(max(audit_id), 0) into :g_start_audit_id from enrollment_audit;
end;
/

-- the state before the test (compared with g18 after the rollback)
select (select count(*) from enrollments)                                   as enrollments_before,
       (select count(*) from students)                                      as students_before,
       (select max_students from courses where course_id = 115)             as course_115_seats,
       (select count(*) from enrollment_audit where audit_id > :g_start_audit_id) as audit_rows
from   dual;

----------- g1 to g17 ---------------------------
declare
    v_start      timestamp := systimestamp;
    v_count      number;
    v_student_id students.student_id%type;
    v_enr_id     enrollments.enrollment_id%type;
    v_first      students.first_name%type;
    v_last       students.last_name%type;
    v_email      students.email%type;
    v_status     students.status%type;
    v_date       enrollments.enrollment_date%type;
    v_score      enrollments.score%type;
    v_grade      enrollments.grade%type;

    -- prints pass when the error code is the expected one, otherwise fail with the message
    procedure expect_error(p_test in varchar2, p_expected in pls_integer,
                           p_code in pls_integer, p_msg in varchar2) is
    begin
        if p_code = p_expected then
            dbms_output.put_line(p_test || ' PASS | ' || p_msg);
        else
            dbms_output.put_line(p_test || ' FAIL | ' || p_msg);
        end if;
    end expect_error;

    procedure result(p_test in varchar2, p_ok in boolean, p_text in varchar2) is
    begin
        dbms_output.put_line(p_test || ' ' || case when p_ok then 'PASS' else 'FAIL' end || ' | ' || p_text);
    end result;

    -- the phase 0 grade-mismatch query, as a count
    function grade_mismatches return number is
        v_n number;
    begin
        select count(*) into v_n
        from   enrollments e
        where  e.score is not null
        and    nvl(e.grade, '-') <> case
                                        when e.score >= 90 then 'A'
                                        when e.score >= 80 then 'B'
                                        when e.score >= 70 then 'C'
                                        when e.score >= 60 then 'D'
                                        else 'F'
                                    end;
        return v_n;
    end grade_mismatches;
begin
    ------------------------------------------------------------- g1
    begin
        dbms_output.put_line('grade mismatches before g1: ' || grade_mismatches);
        update enrollments set score = score where score is not null;
        v_count := sql%rowcount;
        result('G1 ', grade_mismatches = 0,
               v_count || ' rows updated, grade mismatches now ' || grade_mismatches);
    exception
        when others then
            dbms_output.put_line('G1  FAIL | ' || sqlerrm);
    end;

    ------------------------------------------------------------- g2
    begin
        select max(student_id) + 1 into v_student_id from students;

        insert into students (student_id, first_name, last_name, email)
        values (v_student_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        select first_name, last_name, email, status
        into   v_first, v_last, v_email, v_status
        from   students
        where  student_id = v_student_id;

        result('G2 ', v_first = 'Jane' and v_last = 'Doe'
                      and v_email = 'jane.doe@email.com' and v_status = 'Active',
               'student ' || v_student_id || ' stored as ' || v_first || ' / ' || v_last
               || ' / ' || v_email || ' / ' || v_status);
    exception
        when others then
            dbms_output.put_line('G2  FAIL | ' || sqlerrm);
    end;

    ------------------------------------------------------------- g3
    begin
        select max(student_id) + 1 into v_count from students;

        insert into students (student_id, first_name, last_name, email)
        values (v_count, 'Jane', 'Doe', 'jane.doe-at-email');

        dbms_output.put_line('G3  FAIL | the student was inserted');
    exception
        when others then
            expect_error('G3 ', trg_support_pkg.c_err_invalid_student, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g4
    begin
        update students set status = 'Expelled' where student_id = 1001;
        dbms_output.put_line('G4  FAIL | the status was changed');
    exception
        when others then
            expect_error('G4 ', trg_support_pkg.c_err_invalid_student, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g5
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1010, 103);

        -- the new enrollment, found with sql instead of typed
        select enrollment_id, enrollment_date, status
        into   v_enr_id, v_date, v_status
        from   enrollments
        where  student_id = 1010 and course_id = 103;

        result('G5 ', trunc(v_date) = trunc(sysdate) and v_status = 'Active',
               'enrollment ' || v_enr_id || ' inserted with date '
               || to_char(v_date, 'dd-mon-yyyy') || ' and status ' || v_status);
    exception
        when others then
            dbms_output.put_line('G5  FAIL | ' || sqlerrm);
    end;

    ------------------------------------------------------------- g6
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1016, 110);
        dbms_output.put_line('G6  FAIL | the enrollment was inserted');
    exception
        when others then
            expect_error('G6 ', trg_support_pkg.c_err_gpa_too_low, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g7
    begin
        update students set status = 'Suspended' where student_id = 1049;

        select count(*) into v_count
        from   enrollments
        where  student_id = 1049 and status = 'Dropped';

        result('G7 ', v_count = 1, v_count || ' enrollment(s) of student 1049 set to Dropped');
    exception
        when others then
            dbms_output.put_line('G7  FAIL | ' || sqlerrm);
    end;

    ------------------------------------------------------------- g8
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1049, 105);
        dbms_output.put_line('G8  FAIL | the enrollment was inserted');
    exception
        when others then
            expect_error('G8 ', trg_support_pkg.c_err_student_not_active, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g9
    begin
        select count(*) into v_count
        from   enrollments
        where  course_id = 115 and status = 'Active';

        update courses set max_students = 3 where course_id = 115;
        result('G9 ', sql%rowcount = 1,
               'course 115 max_students = 3 allowed (' || v_count || ' active enrollments)');
    exception
        when others then
            dbms_output.put_line('G9  FAIL | ' || sqlerrm);
    end;

    ------------------------------------------------------------- g10
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1020, 115);
        dbms_output.put_line('G10 FAIL | the enrollment was inserted');
    exception
        when others then
            expect_error('G10', trg_support_pkg.c_err_course_full, sqlcode, sqlerrm);

            select count(*) into v_count
            from   enrollments
            where  student_id = 1020 and course_id = 115;
            result('G10', v_count = 0, 'insert undone: ' || v_count || ' row(s) for 1020 in 115');
    end;

    ------------------------------------------------------------- g11
    begin
        update courses set max_students = 2 where course_id = 115;
        dbms_output.put_line('G11 FAIL | max_students was changed');
    exception
        when others then
            expect_error('G11', trg_support_pkg.c_err_capacity_too_low, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g12
    begin
        update enrollments set score = 87.3 where enrollment_id = v_enr_id;

        select score, grade into v_score, v_grade
        from   enrollments
        where  enrollment_id = v_enr_id;

        result('G12', v_score = 87.5 and v_grade = 'B',
               'enrollment ' || v_enr_id || ' stored as ' || v_score || ', grade ' || v_grade);
    exception
        when others then
            dbms_output.put_line('G12 FAIL | ' || sqlerrm);
    end;

    ------------------------------------------------------------- g13
    begin
        update enrollments set score = 105 where enrollment_id = 5;
        dbms_output.put_line('G13 FAIL | the score was changed');
    exception
        when others then
            expect_error('G13', trg_support_pkg.c_err_invalid_score, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g14
    begin
        update enrollments set grade = 'A' where enrollment_id = 5;
        dbms_output.put_line('G14 FAIL | the grade was changed');
    exception
        when others then
            expect_error('G14', trg_support_pkg.c_err_grade_change, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g15
    begin
        delete from courses where course_id = 101;
        dbms_output.put_line('G15 FAIL | the course was deleted');
    exception
        when others then
            expect_error('G15', trg_support_pkg.c_err_course_in_use, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g16
    begin
        trg_support_pkg.set_maintenance_mode(true);
        delete from enrollments where enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(false);
        dbms_output.put_line('G16 FAIL | the enrollment was deleted');
    exception
        when others then
            trg_support_pkg.set_maintenance_mode(false);   -- always switch it off again
            expect_error('G16', trg_support_pkg.c_err_maintenance_mode, sqlcode, sqlerrm);
    end;

    ------------------------------------------------------------- g17
    begin
        dbms_output.put_line('G17 audit rows of this run:');
        for r in (select action, count(*) as n
                  from   enrollment_audit
                  where  audit_id > :g_start_audit_id
                  group by action
                  order by action) loop
            dbms_output.put_line('    ' || r.action || ' = ' || r.n);
        end loop;
    end;

    ------------------------------------------------------------- audit report
    report_pkg.audit_report(v_start);
end;
/

----------- clean up ---------------------------
rollback;

----------- g18: after rollback ---------------------------
select (select count(*) from enrollments)                                   as enrollments_after,
       (select count(*) from students)                                      as students_after,
       (select max_students from courses where course_id = 115)             as course_115_seats,
       (select count(*) from enrollment_audit where audit_id > :g_start_audit_id) as audit_rows_left
from   dual;

-- the test changes themselves are gone
select student_id, status from students where student_id in (1001, 1049) order by student_id;

select count(*) as jane_doe_rows from students where email = 'jane.doe@email.com';

select count(*) as enrollment_1010_in_103 from enrollments where student_id = 1010 and course_id = 103;
