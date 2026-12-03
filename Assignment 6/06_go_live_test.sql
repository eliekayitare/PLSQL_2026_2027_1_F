set serveroutput on size unlimited;

declare
    -- state before the test (used to prove the rollback in g18)
    v_start          timestamp;
    v_last_audit_id  number;
    v_enr_before     number;
    v_stu_before     number;
    v_max115_before  number;
    v_graded         number;

    -- working variables
    v_count          number;
    v_new_student    number;
    v_g5_id          number;
    v_first          students.first_name%type;
    v_last           students.last_name%type;
    v_email          students.email%type;
    v_status         students.status%type;
    v_date           date;
    v_score          number;
    v_grade          varchar2(2);
    v_score_before   number;
    v_i              number;
    v_u              number;
    v_d              number;

    -- sqlerrm of a trigger error also contains the ora-06512 / ora-04088
    -- stack lines; for a pass i only print the first line (my message)
    function first_line(p_text in varchar2) return varchar2 is
    begin
        return substr(p_text, 1, instr(p_text || chr(10), chr(10)) - 1);
    end first_line;

begin
    v_start := systimestamp;
    select nvl(max(audit_id), 0) into v_last_audit_id from enrollment_audit;
    select count(*) into v_enr_before from enrollments;
    select count(*) into v_stu_before from students;
    select max_students into v_max115_before from courses where course_id = 115;
    select count(*) into v_graded from enrollments where score is not null;

    trg_support_pkg.set_maintenance_mode(false);

    dbms_output.put_line('==================== GO-LIVE TEST ====================');
    dbms_output.put_line('Before: ' || v_enr_before || ' enrollments, ' || v_stu_before
                         || ' students, course 115 has ' || v_max115_before || ' seats');

    -- g1: re-save every score, the trigger fixes every grade
    begin
        update enrollments set score = score where score is not null;
        v_count := sql%rowcount;

        select count(*)
          into v_i
          from enrollments
         where score is not null
           and nvl(grade, '-') <> case
                                      when score >= 90 then 'A'
                                      when score >= 80 then 'B'
                                      when score >= 70 then 'C'
                                      when score >= 60 then 'D'
                                      else 'F'
                                  end;

        if v_count = v_graded and v_i = 0 then
            dbms_output.put_line('G1  PASS: ' || v_count || ' rows updated, grade mismatches now ' || v_i);
        else
            dbms_output.put_line('G1  FAIL: ' || v_count || ' rows updated, grade mismatches now ' || v_i);
        end if;
    exception
        when others then
            dbms_output.put_line('G1  FAIL: ' || sqlerrm);
    end;

    -- g2: messy student data is cleaned
    begin
        insert into students (student_id, first_name, last_name, email)
        values (student_seq.nextval, ' jane ', ' DOE', 'Jane.Doe@Email.com')
        returning student_id into v_new_student;

        select first_name, last_name, email, status
          into v_first, v_last, v_email, v_status
          from students
         where student_id = v_new_student;

        if v_first = 'Jane' and v_last = 'Doe'
           and v_email = 'jane.doe@email.com' and v_status = 'Active' then
            dbms_output.put_line('G2  PASS: stored as ' || v_first || ' / ' || v_last || ' / '
                                 || v_email || ' / ' || v_status);
        else
            dbms_output.put_line('G2  FAIL: stored as ' || v_first || ' / ' || v_last || ' / '
                                 || v_email || ' / ' || v_status);
        end if;
    exception
        when others then
            dbms_output.put_line('G2  FAIL: ' || sqlerrm);
    end;

    -- g3: invalid e-mail
    begin
        insert into students (student_id, first_name, last_name, email)
        values (student_seq.nextval, 'Jane', 'Doe', 'jane.doe-at-email');
        dbms_output.put_line('G3  FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_invalid_student then
                dbms_output.put_line('G3  PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G3  FAIL: ' || sqlerrm);
            end if;
    end;

    -- g4: invalid status
    begin
        update students set status = 'Expelled' where student_id = 1001;
        dbms_output.put_line('G4  FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_invalid_student then
                dbms_output.put_line('G4  PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G4  FAIL: ' || sqlerrm);
            end if;
    end;

    -- g5: enrollment without date and status
    begin
        insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
        values (enrollment_seq.nextval, 1010, 103, null, null)
        returning enrollment_id into v_g5_id;

        select enrollment_date, status
          into v_date, v_status
          from enrollments
         where enrollment_id = v_g5_id;

        if v_date = trunc(sysdate) and v_status = 'Active' then
            dbms_output.put_line('G5  PASS: enrollment ' || v_g5_id || ' inserted on '
                                 || to_char(v_date, 'DD-MON-YYYY') || ' with status ' || v_status);
        else
            dbms_output.put_line('G5  FAIL: date ' || v_date || ', status ' || v_status);
        end if;
    exception
        when others then
            dbms_output.put_line('G5  FAIL: ' || sqlerrm);
    end;

    -- g6: 500-level course with a low gpa
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1016, 110);
        dbms_output.put_line('G6  FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_gpa_too_low then
                dbms_output.put_line('G6  PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G6  FAIL: ' || sqlerrm);
            end if;
    end;

    -- g7: suspending a student drops the active enrollments
    begin
        update students set status = 'Suspended' where student_id = 1049;

        select count(*)
          into v_count
          from enrollments
         where student_id = 1049
           and status = 'Dropped';

        if v_count = 1 then
            dbms_output.put_line('G7  PASS: ' || v_count || ' enrollment set to Dropped');
        else
            dbms_output.put_line('G7  FAIL: ' || v_count || ' enrollment(s) set to Dropped');
        end if;
    exception
        when others then
            dbms_output.put_line('G7  FAIL: ' || sqlerrm);
    end;

    -- g8: student who is not active
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1049, 105);
        dbms_output.put_line('G8  FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_student_not_active then
                dbms_output.put_line('G8  PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G8  FAIL: ' || sqlerrm);
            end if;
    end;

    -- g9: max_students equal to the active enrollments is allowed
    begin
        update courses set max_students = 3 where course_id = 115;
        select count(*) into v_count from enrollments where course_id = 115 and status = 'Active';
        dbms_output.put_line('G9  PASS: allowed, course 115 has ' || v_count || ' Active enrollments');
    exception
        when others then
            dbms_output.put_line('G9  FAIL: ' || sqlerrm);
    end;

    -- g10: course is full, the insert is undone
    begin
        insert into enrollments (enrollment_id, student_id, course_id)
        values (enrollment_seq.nextval, 1020, 115);
        dbms_output.put_line('G10 FAIL: no error raised');
    exception
        when others then
            select count(*) into v_count from enrollments where student_id = 1020 and course_id = 115;
            if sqlcode = trg_support_pkg.c_err_course_full and v_count = 0 then
                dbms_output.put_line('G10 PASS: ' || first_line(sqlerrm) || ' (rows left: ' || v_count || ')');
            else
                dbms_output.put_line('G10 FAIL: ' || sqlerrm || ' (rows left: ' || v_count || ')');
            end if;
    end;

    -- g11: max_students below the active enrollments
    begin
        update courses set max_students = 2 where course_id = 115;
        dbms_output.put_line('G11 FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_capacity_too_low then
                dbms_output.put_line('G11 PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G11 FAIL: ' || sqlerrm);
            end if;
    end;

    -- g12: score on the g5 enrollment is rounded and graded
    begin
        update enrollments set score = 87.3 where enrollment_id = v_g5_id;

        select score, grade into v_score, v_grade from enrollments where enrollment_id = v_g5_id;

        if v_score = 87.5 and v_grade = 'B' then
            dbms_output.put_line('G12 PASS: stored as ' || v_score || ', grade ' || v_grade);
        else
            dbms_output.put_line('G12 FAIL: stored as ' || v_score || ', grade ' || v_grade);
        end if;
    exception
        when others then
            dbms_output.put_line('G12 FAIL: ' || sqlerrm);
    end;

    -- g13: score out of range
    select score into v_score_before from enrollments where enrollment_id = 5;
    begin
        update enrollments set score = 105 where enrollment_id = 5;
        dbms_output.put_line('G13 FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_invalid_score then
                dbms_output.put_line('G13 PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G13 FAIL: ' || sqlerrm);
            end if;
    end;

    -- g14: grade changed on its own
    begin
        update enrollments set grade = 'A' where enrollment_id = 5;
        dbms_output.put_line('G14 FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_grade_change then
                dbms_output.put_line('G14 PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G14 FAIL: ' || sqlerrm);
            end if;
    end;

    select score, grade into v_score, v_grade from enrollments where enrollment_id = 5;
    dbms_output.put_line('    Enrollment 5 after G13/G14: score ' || v_score
                         || ' (before ' || v_score_before || '), grade ' || v_grade);

    -- g15: delete a course that has enrollments
    begin
        delete from courses where course_id = 101;
        dbms_output.put_line('G15 FAIL: no error raised');
    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_course_in_use then
                dbms_output.put_line('G15 PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G15 FAIL: ' || sqlerrm);
            end if;
    end;

    -- g16: maintenance mode blocks changes
    begin
        trg_support_pkg.set_maintenance_mode(true);
        delete from enrollments where enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(false);
        dbms_output.put_line('G16 FAIL: no error raised');
    exception
        when others then
            trg_support_pkg.set_maintenance_mode(false);
            if sqlcode = trg_support_pkg.c_err_maintenance_mode then
                dbms_output.put_line('G16 PASS: ' || first_line(sqlerrm));
            else
                dbms_output.put_line('G16 FAIL: ' || sqlerrm);
            end if;
    end;

    -- g17: audit rows written by this run
    select nvl(sum(case when action = 'I' then 1 else 0 end), 0),
           nvl(sum(case when action = 'U' then 1 else 0 end), 0),
           nvl(sum(case when action = 'D' then 1 else 0 end), 0)
      into v_i, v_u, v_d
      from enrollment_audit
     where audit_id > v_last_audit_id;

    -- expected: 1 insert (g5), all graded rows (g1) + g7 + g12 updates, 0 deletes
    if v_i = 1 and v_u = v_graded + 2 and v_d = 0 then
        dbms_output.put_line('G17 PASS: I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    else
        dbms_output.put_line('G17 FAIL: I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    end if;

    -- audit report of this run
    report_pkg.audit_report(v_start);

    -- undo the whole test
    rollback;

    -- g18: data is back to its original state
    select count(*) into v_enr_before from enrollments;
    select count(*) into v_count from students;
    select max_students into v_score from courses where course_id = 115;
    select count(*) into v_i from enrollment_audit where audit_id > v_last_audit_id;

    if v_count = v_stu_before and v_score = v_max115_before and v_i = 0 then
        dbms_output.put_line('G18 PASS: ' || v_enr_before || ' enrollments, ' || v_count
                             || ' students, course 115 has ' || v_score || ' seats, '
                             || v_i || ' audit rows from the test');
    else
        dbms_output.put_line('G18 FAIL: ' || v_enr_before || ' enrollments, ' || v_count
                             || ' students, course 115 has ' || v_score || ' seats, '
                             || v_i || ' audit rows from the test');
    end if;
    dbms_output.put_line('======================================================');
end;
/

-- ============================================================================
-- g18 again with plain sql
-- ============================================================================
select count(*) as enrollments from enrollments;
select count(*) as students from students;
select course_id, max_students from courses where course_id = 115;
select count(*) as audit_rows from enrollment_audit;
select student_id, status from students where student_id = 1049;