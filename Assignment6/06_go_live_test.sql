set serveroutput on;

declare
    v_new_student number;
    v_bad_student number;
    v_new_enrollment number;
    v_n number;
    v_bad number;
    v_first students.first_name%type;
    v_last students.last_name%type;
    v_email students.email%type;
    v_status students.status%type;
    v_date date;
    v_score enrollments.score%type;
    v_grade enrollments.grade%type;
    v_max number;
    v_audit_before number;
    v_i number;
    v_u number;
    v_d number;
begin
    select nvl(max(student_id),0) + 1 into v_new_student from students;
    v_bad_student := v_new_student + 1;
    select nvl(max(audit_id),0) into v_audit_before from enrollment_audit;

    begin
        update enrollments set score = score where score is not null;
        v_n := sql%rowcount;
        select count(*) into v_bad from enrollments
        where score is not null and (grade is null or grade <>
              case when score >= 90 then 'A' when score >= 80 then 'B'
                   when score >= 70 then 'C' when score >= 60 then 'D' else 'F' end);
        if v_n = 71 and v_bad = 0 then
            dbms_output.put_line('G1 PASS: 71 rows updated, 0 grade mismatches');
        else dbms_output.put_line('G1 FAIL: updated=' || v_n || ', mismatches=' || v_bad); end if;
    exception when others then dbms_output.put_line('G1 FAIL: ' || sqlerrm); end;

    begin
        insert into students(student_id, first_name, last_name, email)
        values(v_new_student, ' jane ', ' DOE', 'Jane.Doe@Email.com');
        select first_name, last_name, email, status into v_first, v_last, v_email, v_status
        from students where student_id = v_new_student;
        if v_first='Jane' and v_last='Doe'
           and v_email='jane.doe@email.com' and v_status='Active' then
            dbms_output.put_line('G2 PASS: Jane / Doe / jane.doe@email.com / Active');
        else dbms_output.put_line('G2 FAIL: formatting values differ'); end if;
    exception when others then dbms_output.put_line('G2 FAIL: ' || sqlerrm); end;

    begin
        insert into students(student_id, first_name, last_name, email)
        values(v_bad_student, 'Jane', 'Doe', 'jane.doe-at-email');
        dbms_output.put_line('G3 FAIL: invalid email accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('G3 PASS: ' || sqlcode);
        else dbms_output.put_line('G3 FAIL: ' || sqlerrm); end if;
    end;

    begin
        update students set status = 'Expelled' where student_id = 1001;
        dbms_output.put_line('G4 FAIL: invalid status accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('G4 PASS: ' || sqlcode);
        else dbms_output.put_line('G4 FAIL: ' || sqlerrm); end if;
    end;

    begin
        insert into enrollments(enrollment_id, student_id, course_id)
        values(enrollment_seq.nextval, 1010, 103)
        returning enrollment_id into v_new_enrollment;
        select enrollment_date, status into v_date, v_status
        from enrollments where enrollment_id = v_new_enrollment;
        if trunc(v_date) = trunc(sysdate) and v_status='Active' then
            dbms_output.put_line('G5 PASS: inserted ' || v_new_enrollment || ' with Active and today');
        else dbms_output.put_line('G5 FAIL: wrong date or status'); end if;
    exception when others then dbms_output.put_line('G5 FAIL: ' || sqlerrm); end;

    begin
        insert into enrollments(enrollment_id, student_id, course_id)
        values(enrollment_seq.nextval, 1016, 110);
        dbms_output.put_line('G6 FAIL: low GPA accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_gpa_too_low then
            dbms_output.put_line('G6 PASS: ' || sqlcode);
        else dbms_output.put_line('G6 FAIL: ' || sqlerrm); end if;
    end;

    begin
        update students set status = 'Suspended' where student_id = 1049;
        select count(*) into v_n from enrollments
        where student_id = 1049 and status = 'Dropped';
        if v_n = 1 then dbms_output.put_line('G7 PASS: 1 enrollment dropped');
        else dbms_output.put_line('G7 FAIL: dropped=' || v_n); end if;
    exception when others then dbms_output.put_line('G7 FAIL: ' || sqlerrm); end;

    begin
        insert into enrollments(enrollment_id, student_id, course_id)
        values(enrollment_seq.nextval, 1049, 105);
        dbms_output.put_line('G8 FAIL: inactive student accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_student_not_active then
            dbms_output.put_line('G8 PASS: ' || sqlcode);
        else dbms_output.put_line('G8 FAIL: ' || sqlerrm); end if;
    end;

    begin
        update courses set max_students = 3 where course_id = 115;
        select max_students into v_max from courses where course_id = 115;
        if v_max = 3 then dbms_output.put_line('G9 PASS: max_students = 3');
        else dbms_output.put_line('G9 FAIL: max_students=' || v_max); end if;
    exception when others then dbms_output.put_line('G9 FAIL: ' || sqlerrm); end;

    begin
        insert into enrollments(enrollment_id, student_id, course_id)
        values(enrollment_seq.nextval, 1020, 115);
        dbms_output.put_line('G10 FAIL: full course accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_course_full then
            dbms_output.put_line('G10 PASS: ' || sqlcode);
        else dbms_output.put_line('G10 FAIL: ' || sqlerrm); end if;
    end;

    begin
        update courses set max_students = 2 where course_id = 115;
        dbms_output.put_line('G11 FAIL: capacity lowered below enrollments');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_capacity_too_low then
            dbms_output.put_line('G11 PASS: ' || sqlcode);
        else dbms_output.put_line('G11 FAIL: ' || sqlerrm); end if;
    end;

    begin
        update enrollments set score = 87.3 where enrollment_id = v_new_enrollment;
        select score, grade into v_score, v_grade
        from enrollments where enrollment_id = v_new_enrollment;
        if v_score = 87.5 and v_grade = 'B' then
            dbms_output.put_line('G12 PASS: 87.5 (B)');
        else dbms_output.put_line('G12 FAIL: ' || v_score || ' ' || v_grade); end if;
    exception when others then dbms_output.put_line('G12 FAIL: ' || sqlerrm); end;

    begin
        update enrollments set score = 105 where enrollment_id = 5;
        dbms_output.put_line('G13 FAIL: invalid score accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_invalid_score then
            dbms_output.put_line('G13 PASS: ' || sqlcode);
        else dbms_output.put_line('G13 FAIL: ' || sqlerrm); end if;
    end;

    begin
        update enrollments set grade = 'A' where enrollment_id = 5;
        dbms_output.put_line('G14 FAIL: grade-only update accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_grade_change then
            dbms_output.put_line('G14 PASS: ' || sqlcode);
        else dbms_output.put_line('G14 FAIL: ' || sqlerrm); end if;
    end;

    begin
        delete from courses where course_id = 101;
        dbms_output.put_line('G15 FAIL: course deletion accepted');
    exception when others then
        if sqlcode = trg_support_pkg.c_err_course_in_use then
            dbms_output.put_line('G15 PASS: ' || sqlcode);
        else dbms_output.put_line('G15 FAIL: ' || sqlerrm); end if;
    end;

    begin
        trg_support_pkg.set_maintenance_mode(true);
        begin
            delete from enrollments where enrollment_id = 75;
            dbms_output.put_line('G16 FAIL: deletion allowed in maintenance mode');
        exception when others then
            if sqlcode = trg_support_pkg.c_err_maintenance_mode then
                dbms_output.put_line('G16 PASS: ' || sqlcode);
            else dbms_output.put_line('G16 FAIL: ' || sqlerrm); end if;
        end;
        trg_support_pkg.set_maintenance_mode(false);
    exception when others then
        trg_support_pkg.set_maintenance_mode(false);
        dbms_output.put_line('G16 FAIL: ' || sqlerrm);
    end;

    begin
        select sum(case when action='I' then 1 else 0 end),
               sum(case when action='U' then 1 else 0 end),
               sum(case when action='D' then 1 else 0 end)
        into v_i, v_u, v_d
        from enrollment_audit where audit_id > v_audit_before;
        if v_i=1 and v_u=73 and v_d=0 then
            dbms_output.put_line('G17 PASS: I=1 U=73 D=0');
        else dbms_output.put_line('G17 FAIL: I=' || nvl(v_i,0) ||
                 ' U=' || nvl(v_u,0) || ' D=' || nvl(v_d,0)); end if;
    exception when others then dbms_output.put_line('G17 FAIL: ' || sqlerrm); end;

    begin
        report_pkg.audit_report(cast(trunc(systimestamp) as timestamp));
    exception when others then dbms_output.put_line('Audit report FAIL: ' || sqlerrm); end;

    rollback;
    begin
        select count(*) into v_n from enrollments;
        select count(*) into v_bad from students;
        select max_students into v_max from courses where course_id = 115;
        select count(*) into v_i from enrollment_audit where audit_id > v_audit_before;
        if v_n=75 and v_bad=50 and v_max=35 and v_i=0 then
            dbms_output.put_line('G18 PASS: 75 enrollments, 50 students, 35 seats, 0 new audit rows');
        else dbms_output.put_line('G18 FAIL: enrollments=' || v_n ||
             ', students=' || v_bad || ', capacity=' || v_max || ', audit=' || v_i); end if;
    exception when others then dbms_output.put_line('G18 FAIL: ' || sqlerrm); end;
exception
    when others then
        trg_support_pkg.set_maintenance_mode(false);
        rollback;
        dbms_output.put_line('Go-live test stopped: ' || sqlerrm);
end;
/

select count(*) as enrollments_after_rollback from enrollments;
select count(*) as students_after_rollback from students;
select max_students as capacity_after_rollback from courses where course_id=115;
select count(*) as audit_rows_after_rollback from enrollment_audit;
