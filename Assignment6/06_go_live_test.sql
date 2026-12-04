-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 5.1: go-live test (G1-G18)
-- Student: Nyange Arnold | ID: 23094
-- File   : 06_go_live_test.sql
-- NOTE   : the whole scenario runs without COMMIT and ends with ROLLBACK,
--          so the lab DB returns to its pre-test state.
-- =====================================================================

set serveroutput on size unlimited
set define off
set linesize 220
set pagesize 1000
set feedback on

column full_name     format a25
column course_code   format a10
column status        format a15
column grade         format a5

prompt ====================================================================
prompt ===== PHASE 5.1: GO-LIVE TEST G1-G18 =====
prompt ====================================================================

-- ====================================================================
-- G1: correct every stored grade through the score trigger
-- ====================================================================
prompt ===== G1: UPDATE score = score (grade must follow score) =====
update enrollments
   set score = score
 where score is not null;

select count(*) as grade_mismatches_after_g1
from enrollments e
where e.score is not null
  and e.grade <> case
                    when e.score >= 90 then 'A'
                    when e.score >= 80 then 'B'
                    when e.score >= 70 then 'C'
                    when e.score >= 60 then 'D'
                    else 'F'
                 end;

-- ====================================================================
-- G2: new student, no status, mixed-case names and email
-- ====================================================================
prompt ===== G2: INSERT student without status =====
declare
   v_id students.student_id%type;
begin
   insert into students (student_id, first_name, last_name, email)
   values (student_seq.nextval, '  jane ', ' DOE ', 'Jane.Doe@Email.com')
   returning student_id into v_id;

   dbms_output.put_line('G2 PASS: inserted student ' || v_id);
end;
/

select student_id, first_name, last_name, email, status,
       to_char(enrollment_date, 'DD-MON-YYYY') as enrolled_on
from students
where email = 'jane.doe@email.com';

-- ====================================================================
-- G3: invalid email must fail with -20101
-- ====================================================================
prompt ===== G3: INSERT student with invalid email =====
declare
begin
   insert into students (student_id, first_name, last_name, email)
   values (student_seq.nextval, 'Jane', 'Doe', 'jane.doe-at-email');

   dbms_output.put_line('G3 FAIL: invalid email was accepted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_invalid_student then
         dbms_output.put_line('G3 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G3 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G4: invalid status must fail with -20101
-- ====================================================================
prompt ===== G4: UPDATE student status to Expelled =====
declare
begin
   update students
      set status = 'Expelled'
    where student_id = 1001;

   dbms_output.put_line('G4 FAIL: invalid status was accepted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_invalid_student then
         dbms_output.put_line('G4 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G4 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G5: enrollment with no date/status gets today/Active
-- ====================================================================
prompt ===== G5: INSERT enrollment without date or status =====
declare
   v_id enrollments.enrollment_id%type;
begin
   insert into enrollments (enrollment_id, student_id, course_id)
   values (enrollment_seq.nextval, 1010, 103)
   returning enrollment_id into v_id;

   dbms_output.put_line('G5 PASS: inserted enrollment ' || v_id);
end;
/

select enrollment_id, student_id, course_id,
       to_char(enrollment_date, 'DD-MON-YYYY') as enrolled_on,
       status
from enrollments
where student_id = 1010
  and course_id = 103;

-- ====================================================================
-- G6: 500-level course with GPA below 3.0 must fail with -20109
-- ====================================================================
prompt ===== G6: INSERT enrollment in CS501 for student with GPA 2.7 =====
declare
begin
   insert into enrollments (enrollment_id, student_id, course_id)
   values (enrollment_seq.nextval, 1016, 110);

   dbms_output.put_line('G6 FAIL: low GPA enrollment was accepted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_gpa_too_low then
         dbms_output.put_line('G6 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G6 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G7: student stops being Active -> one enrollment becomes Dropped
-- ====================================================================
prompt ===== G7: UPDATE student 1049 status to Suspended =====
declare
   v_dropped number;
begin
   update students
      set status = 'Suspended'
    where student_id = 1049;

   select count(*)
     into v_dropped
     from enrollments
    where student_id = 1049
      and status = 'Dropped';

   if v_dropped = 1 then
      dbms_output.put_line('G7 PASS: 1 enrollment set to Dropped');
   else
      dbms_output.put_line('G7 FAIL: dropped count is ' || v_dropped);
   end if;
end;
/

select enrollment_id, student_id, course_id, status
from enrollments
where student_id = 1049;

-- ====================================================================
-- G8: suspended student cannot enroll (-20102)
-- ====================================================================
prompt ===== G8: INSERT enrollment for suspended student 1049 =====
declare
begin
   insert into enrollments (enrollment_id, student_id, course_id)
   values (enrollment_seq.nextval, 1049, 105);

   dbms_output.put_line('G8 FAIL: suspended student was enrolled');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_student_not_active then
         dbms_output.put_line('G8 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G8 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G9: lowering ENG101 to its current active count is allowed
-- ====================================================================
prompt ===== G9: UPDATE ENG101 max_students to 3 (current active count) =====
declare
   v_max number;
begin
   update courses
      set max_students = 3
    where course_id = 115;

   select max_students
     into v_max
     from courses
    where course_id = 115;

   if v_max = 3 then
      dbms_output.put_line('G9 PASS: ENG101 max_students = 3');
   else
      dbms_output.put_line('G9 FAIL: ENG101 max_students = ' || v_max);
   end if;
end;
/

-- ====================================================================
-- G10: inserting into a full course must fail with -20103
-- ====================================================================
prompt ===== G10: INSERT enrollment in full ENG101 =====
declare
begin
   insert into enrollments (enrollment_id, student_id, course_id)
   values (enrollment_seq.nextval, 1020, 115);

   dbms_output.put_line('G10 FAIL: full course accepted the enrollment');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_course_full then
         dbms_output.put_line('G10 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G10 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G11: max_students below active count must fail with -20107
-- ====================================================================
prompt ===== G11: UPDATE ENG101 max_students to 2 =====
declare
begin
   update courses
      set max_students = 2
    where course_id = 115;

   dbms_output.put_line('G11 FAIL: capacity below active count was accepted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_capacity_too_low then
         dbms_output.put_line('G11 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G11 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G12: score 87.3 is stored as 87.5 with grade B
-- ====================================================================
prompt ===== G12: UPDATE the G5 enrollment score to 87.3 =====
declare
   v_id    enrollments.enrollment_id%type;
   v_score enrollments.score%type;
   v_grade enrollments.grade%type;
begin
   select enrollment_id
     into v_id
     from enrollments
    where student_id = 1010
      and course_id = 103;

   update enrollments
      set score = 87.3
    where enrollment_id = v_id;

   select score, grade
     into v_score, v_grade
     from enrollments
    where enrollment_id = v_id;

   if v_score = 87.5 and v_grade = 'B' then
      dbms_output.put_line('G12 PASS: score = ' || v_score
                           || ', grade = ' || v_grade);
   else
      dbms_output.put_line('G12 FAIL: score = ' || v_score
                           || ', grade = ' || v_grade);
   end if;
end;
/

-- ====================================================================
-- G13: score outside 0-100 must fail with -20104
-- ====================================================================
prompt ===== G13: UPDATE enrollment 5 score to 105 =====
declare
begin
   update enrollments
      set score = 105
    where enrollment_id = 5;

   dbms_output.put_line('G13 FAIL: invalid score was accepted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_invalid_score then
         dbms_output.put_line('G13 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G13 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G14: grade change without score change must fail with -20105
-- ====================================================================
prompt ===== G14: UPDATE enrollment 5 grade to A only =====
declare
begin
   update enrollments
      set grade = 'A'
    where enrollment_id = 5;

   dbms_output.put_line('G14 FAIL: grade-only change was accepted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_grade_change then
         dbms_output.put_line('G14 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G14 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G15: deleting a course with enrollments must fail with -20106
-- ====================================================================
prompt ===== G15: DELETE course 101 =====
declare
begin
   delete from courses
    where course_id = 101;

   dbms_output.put_line('G15 FAIL: course with enrollments was deleted');
exception
   when others then
      if sqlcode = trg_support_pkg.c_err_course_in_use then
         dbms_output.put_line('G15 PASS: SQLCODE ' || sqlcode || ' | '
                              || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      else
         dbms_output.put_line('G15 FAIL: unexpected SQLCODE ' || sqlcode
                              || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
      end if;
end;
/

-- ====================================================================
-- G16: maintenance mode blocks all ENROLLMENTS DML (-20108)
-- ====================================================================
prompt ===== G16: maintenance mode ON, DELETE enrollment 75 =====
declare
begin
   trg_support_pkg.set_maintenance_mode(true);

   begin
      delete from enrollments
       where enrollment_id = 75;

      dbms_output.put_line('G16 FAIL: delete was allowed in maintenance mode');
   exception
      when others then
         if sqlcode = trg_support_pkg.c_err_maintenance_mode then
            dbms_output.put_line('G16 PASS: SQLCODE ' || sqlcode || ' | '
                                 || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
         else
            dbms_output.put_line('G16 FAIL: unexpected SQLCODE ' || sqlcode
                                 || ' | ' || regexp_substr(sqlerrm, '^[^' || chr(10) || ']*'));
         end if;
   end;

   trg_support_pkg.set_maintenance_mode(false);
end;
/

-- ====================================================================
-- G17: audit counts, then the audit report, before the rollback
-- ====================================================================
prompt ===== G17: AUDIT COUNTS =====
select sum(case when action = 'I' then 1 else 0 end) as inserts,
       sum(case when action = 'U' then 1 else 0 end) as updates,
       sum(case when action = 'D' then 1 else 0 end) as deletes
from enrollment_audit;

prompt ===== G17: report_pkg.audit_report (before ROLLBACK) =====
begin
   report_pkg.audit_report;
end;
/

-- ====================================================================
-- G18: rollback and prove the database is back to its original state
-- ====================================================================
prompt ===== G18: ROLLBACK AND VERIFY RESET =====
rollback;

select (select count(*) from students) as students,
       (select count(*) from courses) as courses,
       (select count(*) from enrollments) as enrollments,
       (select count(*) from enrollment_audit) as audit_rows
from dual;

select status as student_1049_status
from students
where student_id = 1049;

select max_students as eng101_max_students
from courses
where course_id = 115;

select count(*) as jane_rows_after_rollback
from students
where email = 'jane.doe@email.com';

select count(*) as g5_rows_after_rollback
from enrollments
where student_id = 1010
  and course_id = 103;
