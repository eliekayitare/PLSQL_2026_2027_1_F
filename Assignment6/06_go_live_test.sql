-- =====================================================================
-- 06_go_live_test.sql  --  PHASE 5.1: Go-Live test G1-G18
-- Run order: after 05. Plain SQL only (no registrar_pkg), ONE
--            transaction, ends with ROLLBACK.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on size unlimited;
rollback;   -- start from a clean transaction

-- ---------------------------------------------------------------------
-- State before the test, kept in bind variables so it can be compared
-- after the ROLLBACK (nothing typed: 70 enrollments on my copy)
-- ---------------------------------------------------------------------
variable v_enr_before    number
variable v_stu_before    number
variable v_max115_before number
variable v_audit_max     number

begin
    select count(*)            into :v_enr_before    from enrollments;
    select count(*)            into :v_stu_before    from students;
    select max_students        into :v_max115_before from courses where course_id = 115;
    select nvl(max(audit_id), 0) into :v_audit_max   from enrollment_audit;
end;
/

print v_enr_before
print v_stu_before
print v_max115_before
print v_audit_max

-- ===========================================
-- GO-LIVE TEST G1-G17 (one anonymous block, one inner block per test)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
declare
    v_rows       number;
    v_count      number;
    v_g1_rows    number := 0;
    v_new_stu    students.student_id%type;
    v_g5_id      enrollments.enrollment_id%type;
    v_first      students.first_name%type;
    v_last       students.last_name%type;
    v_email      students.email%type;
    v_status     students.status%type;
    v_date       enrollments.enrollment_date%type;
    v_score      enrollments.score%type;
    v_grade      enrollments.grade%type;

    procedure pass(p_test in varchar2, p_text in varchar2) is
    begin
        dbms_output.put_line(rpad(p_test, 4) || 'PASS  ' || p_text);
    end pass;

    procedure fail(p_test in varchar2, p_text in varchar2) is
    begin
        dbms_output.put_line(rpad(p_test, 4) || 'FAIL  ' || p_text);
    end fail;
begin
    -- ---------- G1: re-save every score, the grades are corrected ----------
    begin
        update enrollments set score = score where score is not null;
        v_g1_rows := sql%rowcount;

        select count(*) into v_count
        from enrollments
        where score is not null
          and nvl(grade, '-') <> case
                                     when score >= 90 then 'A'
                                     when score >= 80 then 'B'
                                     when score >= 70 then 'C'
                                     when score >= 60 then 'D'
                                     else 'F'
                                 end;
        if v_count = 0 then
            pass('G1', v_g1_rows || ' rows updated; grade mismatches now ' || v_count);
        else
            fail('G1', v_g1_rows || ' rows updated; grade mismatches now ' || v_count);
        end if;
    exception
        when others then fail('G1', sqlerrm);
    end;

    -- ---------- G2: new student, values cleaned, status defaulted ----------
    begin
        select max(student_id) + 1 into v_new_stu from students;

        insert into students (student_id, first_name, last_name, email)
        values (v_new_stu, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        select first_name, last_name, email, status
        into   v_first, v_last, v_email, v_status
        from   students
        where  student_id = v_new_stu;

        if v_first = 'Jane' and v_last = 'Doe'
           and v_email = 'jane.doe@email.com' and v_status = 'Active' then
            pass('G2', 'student ' || v_new_stu || ' stored as ' || v_first || ' / ' || v_last
                 || ' / ' || v_email || ' / ' || v_status);
        else
            fail('G2', 'stored as ' || v_first || ' / ' || v_last || ' / ' || v_email || ' / ' || v_status);
        end if;
    exception
        when others then fail('G2', sqlerrm);
    end;

    -- ---------- G3: invalid e-mail ----------
    begin
        insert into students (student_id, first_name, last_name, email)
        values (v_new_stu + 1, 'Jane', 'Doe', 'jane.doe-at-email');
        fail('G3', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_invalid_student then
                pass('G3', sqlerrm);
            else
                fail('G3', sqlerrm);
            end if;
    end;

    -- ---------- G4: invalid status ----------
    begin
        update students set status = 'Expelled' where student_id = 1001;
        fail('G4', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_invalid_student then
                pass('G4', sqlerrm);
            else
                fail('G4', sqlerrm);
            end if;
    end;

    -- ---------- G5: enrollment without date or status ----------
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1010, 103)
        returning enrollment_id into v_g5_id;

        select enrollment_date, status into v_date, v_status
        from enrollments
        where enrollment_id = v_g5_id;

        if trunc(v_date) = trunc(sysdate) and v_status = 'Active' then
            pass('G5', 'enrollment ' || v_g5_id || ' inserted on '
                 || to_char(v_date, 'YYYY-MM-DD') || ' with status ' || v_status);
        else
            fail('G5', 'date ' || to_char(v_date, 'YYYY-MM-DD') || ', status ' || v_status);
        end if;
    exception
        when others then fail('G5', sqlerrm);
    end;

    -- ---------- G6: GPA too low for CS501 ----------
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1016, 110);
        fail('G6', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_gpa_too_low then
                pass('G6', sqlerrm);
            else
                fail('G6', sqlerrm);
            end if;
    end;

    -- ---------- G7: suspension drops the student's Active enrollments ----------
    begin
        update students set status = 'Suspended' where student_id = 1049;

        select count(*) into v_count
        from enrollments
        where student_id = 1049
          and status = trg_support_pkg.c_status_dropped;

        if v_count >= 1 then
            pass('G7', 'student 1049 Suspended; ' || v_count || ' enrollment(s) now Dropped');
        else
            fail('G7', v_count || ' enrollment(s) Dropped');
        end if;
    exception
        when others then fail('G7', sqlerrm);
    end;

    -- ---------- G8: student not active ----------
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1049, 105);
        fail('G8', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_student_not_active then
                pass('G8', sqlerrm);
            else
                fail('G8', sqlerrm);
            end if;
    end;

    -- ---------- G9: capacity of course 115 lowered to 3 ----------
    begin
        update courses set max_students = 3 where course_id = 115;
        v_rows := sql%rowcount;

        select count(*) into v_count
        from enrollments
        where course_id = 115 and status = 'Active';

        pass('G9', v_rows || ' row updated; course 115 now 3 seats for '
             || v_count || ' Active enrollments');
    exception
        when others then fail('G9', sqlerrm);
    end;

    -- ---------- G10: course full, the insert is undone ----------
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1020, 115);
        fail('G10', 'no error raised');
    exception
        when others then
            select count(*) into v_count
            from enrollments
            where student_id = 1020 and course_id = 115;

            if sqlcode = trg_support_pkg.c_err_course_full and v_count = 0 then
                pass('G10', sqlerrm || ' (row undone: ' || v_count || ' found)');
            else
                fail('G10', sqlerrm || ' (rows found: ' || v_count || ')');
            end if;
    end;

    -- ---------- G11: capacity below the Active enrollments ----------
    begin
        update courses set max_students = 2 where course_id = 115;
        fail('G11', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_capacity_too_low then
                pass('G11', sqlerrm);
            else
                fail('G11', sqlerrm);
            end if;
    end;

    -- ---------- G12: score of the G5 enrollment ----------
    begin
        update enrollments set score = 87.3 where enrollment_id = v_g5_id;

        select score, grade into v_score, v_grade
        from enrollments
        where enrollment_id = v_g5_id;

        if v_score = 87.5 and v_grade = 'B' then
            pass('G12', 'enrollment ' || v_g5_id || ' stored as ' || v_score || ', grade ' || v_grade);
        else
            fail('G12', 'stored as ' || v_score || ', grade ' || v_grade);
        end if;
    exception
        when others then fail('G12', sqlerrm);
    end;

    -- ---------- G13: invalid score ----------
    begin
        update enrollments set score = 105 where enrollment_id = 5;
        fail('G13', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_invalid_score then
                pass('G13', sqlerrm);
            else
                fail('G13', sqlerrm);
            end if;
    end;

    -- ---------- G14: grade changed on its own ----------
    begin
        update enrollments set grade = 'A' where enrollment_id = 5;
        fail('G14', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_grade_change then
                pass('G14', sqlerrm);
            else
                fail('G14', sqlerrm);
            end if;
    end;

    -- ---------- G15: course still in use ----------
    begin
        delete from courses where course_id = 101;
        fail('G15', 'no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_course_in_use then
                pass('G15', sqlerrm);
            else
                fail('G15', sqlerrm);
            end if;
    end;

    -- ---------- G16: maintenance mode ----------
    begin
        trg_support_pkg.set_maintenance_mode(true);
        delete from enrollments where enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(false);
        fail('G16', 'no error raised');
    exception
        when others then
            trg_support_pkg.set_maintenance_mode(false);   -- always switch it off again
            if sqlcode = trg_support_pkg.c_err_maintenance_mode then
                pass('G16', sqlerrm);
            else
                fail('G16', sqlerrm);
            end if;
    end;

    -- ---------- G17: audit rows written by this run ----------
    -- Expected U = G1 rows + 1 (G7 cascade) + 1 (G12); I = 1 (G5); D = 0
    dbms_output.put_line('');
    dbms_output.put_line('G17 audit rows of this run (expected I = 1, U = '
        || (v_g1_rows + 2) || ', D = 0):');
    for r in (select x.action,
                     (select count(*) from enrollment_audit a
                      where a.audit_id > :v_audit_max and a.action = x.action) as n
              from (select 'I' as action, 1 as ord from dual
                    union all select 'U', 2 from dual
                    union all select 'D', 3 from dual) x
              order by x.ord)
    loop
        dbms_output.put_line('    ' || r.action || ' = ' || r.n);
    end loop;

    -- ---------- audit report of this run (before the end) ----------
    dbms_output.put_line('');
    report_pkg.audit_report;
end;
/

-- ===========================================
-- END OF TRANSACTION: undo everything
-- ===========================================
rollback;

-- ===========================================
-- G18: proof that the data is back to its original state
-- ===========================================
select (select count(*) from enrollments)                     as enrollments_now,
       :v_enr_before                                          as enrollments_before,
       (select count(*) from students)                        as students_now,
       :v_stu_before                                          as students_before,
       (select max_students from courses where course_id = 115) as course_115_max,
       :v_max115_before                                       as course_115_before,
       (select count(*) from enrollment_audit
        where audit_id > :v_audit_max)                        as test_audit_rows_left,
       (select status from students where student_id = 1049)  as student_1049_status
from dual;
