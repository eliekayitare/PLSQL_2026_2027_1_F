set serveroutput on
begin
  update enrollments set score = score where score is not null;
  dbms_output.put_line('g1: ' || sql%rowcount || ' rows updated');
end;
/

-- ==============================================================


begin 
    insert into students (student_id, first_name, last_name, email) values(student_seq.nextval, ' jane ', ' DOE', 'Jane.Doe@Email.com');
    dbms_output.put_line('g2: inserted');
end;
/

-- ==============================================================

select first_name, last_name, email, status from students where email = 'jane.doe@email.com';

-- ==============================================================

begin
    insert into students(student_id, first_name, last_name, email)values (student_seq.nextval, 'Test', 'User', 'jane.doe-at-email');
    dbms_output.put_line('g3: FAIL (no error)');

exception
    when others then 
        if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('g3: PASS');
        else
            dbms_output.put_line('g3: FAIL ' || sqlerrm);
        end if;
end;
/

-- ==============================================================


begin
  update students set status = 'Expelled' where student_id = 1001;
  dbms_output.put_line('g4: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_invalid_student then
      dbms_output.put_line('g4: PASS');
    else
      dbms_output.put_line('g4: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

begin
  insert into enrollments(enrollment_id, student_id, course_id)values (enrollment_seq.nextval, 1010, 103);
  dbms_output.put_line('g5: inserted');
end;
/
-- ==============================================================


begin
  insert into enrollments(enrollment_id, student_id, course_id)values (enrollment_seq.nextval, 1016, 110);
  dbms_output.put_line('g6: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_gpa_too_low then
      dbms_output.put_line('g6: PASS');
    else
      dbms_output.put_line('g6: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

begin
  update students set status = 'Suspended' where student_id = 1049;
  dbms_output.put_line('g7: done (watch the cascade line above)');
end;
/

-- ==============================================================

begin
  insert into enrollments(enrollment_id, student_id, course_id)values (enrollment_seq.nextval, 1049, 105);
  dbms_output.put_line('g8: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_student_not_active then
      dbms_output.put_line('g8: PASS');
    else
      dbms_output.put_line('g8: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

begin
  update courses set max_students = 3 where course_id = 115;
  dbms_output.put_line('g9: allowed');
exception
  when others then
    dbms_output.put_line('g9: FAIL ' || sqlerrm);
end;
/

-- ==============================================================

begin
  insert into enrollments(enrollment_id, student_id, course_id)values (enrollment_seq.nextval, 1020, 115);
  dbms_output.put_line('g10: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_course_full then
      dbms_output.put_line('g10: PASS');
    else
      dbms_output.put_line('g10: FAIL ' || sqlerrm);
    end if;
end;
/
-- ==============================================================

begin
  update courses set max_students = 2 where course_id = 115;
  dbms_output.put_line('g11: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_capacity_too_low then
      dbms_output.put_line('g11: PASS');
    else
      dbms_output.put_line('g11: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

declare
  v_eid number;
begin
  select enrollment_id into v_eid
  from enrollments where student_id = 1010 and course_id = 103;

  update enrollments set score = 87.3 where enrollment_id = v_eid;

  for r in (select score, grade from enrollments where enrollment_id = v_eid) loop
    dbms_output.put_line('g12: score=' || r.score || ' grade=' || r.grade);
  end loop;
end;
/

-- ==============================================================

begin
  update enrollments set score = 105 where enrollment_id = 5;
  dbms_output.put_line('g13: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_invalid_score then
      dbms_output.put_line('g13: PASS');
    else
      dbms_output.put_line('g13: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

begin
  update enrollments set grade = 'A' where enrollment_id = 5;
  dbms_output.put_line('g14: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_grade_change then
      dbms_output.put_line('g14: PASS');
    else
      dbms_output.put_line('g14: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

begin
  delete from courses where course_id = 101;
  dbms_output.put_line('g15: FAIL (no error)');
exception
  when others then
    if sqlcode = trg_support_pkg.c_err_course_in_use then
      dbms_output.put_line('g15: PASS');
    else
      dbms_output.put_line('g15: FAIL ' || sqlerrm);
    end if;
end;
/

-- ==============================================================

begin
  trg_support_pkg.set_maintenance_mode(true);
  begin
    delete from enrollments where enrollment_id = 75;
    dbms_output.put_line('g16: FAIL (no error)');
  exception
    when others then
      if sqlcode = trg_support_pkg.c_err_maintenance_mode then
        dbms_output.put_line('g16: PASS');
      else
        dbms_output.put_line('g16: FAIL ' || sqlerrm);
      end if;
  end;
  trg_support_pkg.set_maintenance_mode(false);
end;
/

-- ==============================================================

begin
  for r in (select action, count(*) as c_count from enrollment_audit group by action order by action) loop
    dbms_output.put_line('g17: ' || r.action || ' = ' || r.c_count);
  end loop;
end;
/

-- ==============================================================


begin
  dbms_output.put_line('--- audit report ---');
  report_pkg.audit_report;
end;
/


-- ==============================================================
rollback;



-- ==============================================================

select count(*) as enrollments from enrollments;            
select count(*) as students from students;               
select max_students as course_seats from courses where course_id = 115;
select count(*) as audit_rows from enrollment_audit;       