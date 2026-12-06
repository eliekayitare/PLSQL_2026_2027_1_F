   SET SERVEROUTPUT ON
SET LINESIZE 180
COLUMN student_name FORMAT A28
COLUMN course_code FORMAT A12
COLUMN email FORMAT A35
-- Phase 0: create audit storage if it does not exist.
declare
   v_count number;
begin
   select count(*)
     into v_count
     from user_tables
    where table_name = 'ENROLLMENT_AUDIT';
   if v_count = 0 then
      execute immediate q'[CREATE TABLE enrollment_audit (
      audit_id NUMBER PRIMARY KEY,
      enrollment_id NUMBER,
      student_id NUMBER,
      course_id NUMBER,
      action CHAR(1) CONSTRAINT chk_enrollment_audit_action CHECK (action IN ('I','U','D')),
      old_status VARCHAR2(20), new_status VARCHAR2(20),
      old_score NUMBER(5,2), new_score NUMBER(5,2),
      old_grade VARCHAR2(2), new_grade VARCHAR2(2),
      changed_by VARCHAR2(30) DEFAULT USER,
      changed_at TIMESTAMP DEFAULT SYSTIMESTAMP)]';
   end if;
   select count(*)
     into v_count
     from user_sequences
    where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
   if v_count = 0 then
      execute immediate 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
   end if;
end;
/
pro    === Phase 0: grade mismatches ===
select e.enrollment_id,
       s.first_name
       || ' '
       || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade as stored_grade,
       case
          when e.score >= 90 then
             'A'
          when e.score >= 80 then
             'B'
          when e.score >= 70 then
             'C'
          when e.score >= 60 then
             'D'
          else
             'F'
       end as correct_grade
  from enrollments e
  join students s
on s.student_id = e.student_id
  join courses c
on c.course_id = e.course_id
 where e.score is not null
   and ( e.grade is null
    or e.grade <> case
   when e.score >= 90 then
      'A'
   when e.score >= 80 then
      'B'
   when e.score >= 70 then
      'C'
   when e.score >= 60 then
      'D'
   else
      'F'
                  end )
 order by e.enrollment_id;
pro    === Phase 0: over-capacity courses ===
select c.course_id,
       c.course_code,
       c.max_students,
       count(e.enrollment_id) as active_enrollments
  from courses c
  left join enrollments e
on e.course_id = c.course_id
   and e.status = 'Active'
 group by c.course_id,
          c.course_code,
          c.max_students
having count(e.enrollment_id) > c.max_students
 order by c.course_id;
pro    === Phase 0: student formatting ===
select student_id,
       first_name,
       last_name,
       email
  from students
 where email <> lower(email)
    or first_name <> initcap(trim(first_name))
    or last_name <> initcap(trim(last_name))
 order by student_id;
pro    === Phase 0: counts ===
select (
   select count(*)
     from enrollments
) as enrollments,
       (
          select count(*)
            from students
       ) as students,
       (
          select count(*)
            from enrollment_audit
       ) as audit_rows
  from dual;



   SET SERVEROUTPUT ON
-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : standard trigger errors and session maintenance mode
-- Author  : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace package trg_support_pkg is
   c_err_invalid_student constant pls_integer := -20101;
   c_err_student_not_active constant pls_integer := -20102;
   c_err_course_full constant pls_integer := -20103;
   c_err_invalid_score constant pls_integer := -20104;
   c_err_grade_change constant pls_integer := -20105;
   c_err_course_in_use constant pls_integer := -20106;
   c_err_capacity_too_low constant pls_integer := -20107;
   c_err_maintenance_mode constant pls_integer := -20108;
   c_err_gpa_too_low constant pls_integer := -20109;
   procedure raise_error (
      p_code   in pls_integer,
      p_detail in varchar2 default null
   );
   procedure set_maintenance_mode (
      p_on in boolean
   );
   function is_maintenance_mode return boolean;
end trg_support_pkg;
/
create or replace package body trg_support_pkg is
   g_maintenance_mode boolean := false;
   function error_text (
      p_code pls_integer
   ) return varchar2 is
   begin
      return
         case p_code
            when c_err_invalid_student    then
               'Invalid student data'
            when c_err_student_not_active then
               'Student is not Active'
            when c_err_course_full        then
               'Course is full'
            when c_err_invalid_score      then
               'Invalid score'
            when c_err_grade_change       then
               'Grade cannot change without score'
            when c_err_course_in_use      then
               'Course has enrollments'
            when c_err_capacity_too_low   then
               'Capacity is below Active enrollment count'
            when c_err_maintenance_mode   then
               'Registrar maintenance mode is on'
            when c_err_gpa_too_low        then
               'GPA is too low for a 500-level course'
            else
               'Unknown registrar error'
         end;
   end;
   procedure raise_error (
      p_code   in pls_integer,
      p_detail in varchar2 default null
   ) is
   begin
      raise_application_error(
         p_code,
         error_text(p_code)
         ||
            case
               when p_detail is not null then
                  ': ' || p_detail
               else
                  null
            end
      );
   end;
   procedure set_maintenance_mode (
      p_on in boolean
   ) is
   begin
      if p_on then
         g_maintenance_mode := true;
      else
         g_maintenance_mode := false;
      end if;
   end;
   function is_maintenance_mode return boolean is
   begin
      return g_maintenance_mode;
   end;
end trg_support_pkg;
/
SHOW ERRORS PACKAGE trg_support_pkg
SHOW ERRORS PACKAGE BODY trg_support_pkg
pro    === Phase 1: standard errors and Assignment 5 utilities ===
declare
   procedure check_error (
      p_code pls_integer
   ) is
   begin
      begin
         trg_support_pkg.raise_error(
            p_code,
            'test'
         );
         dbms_output.put_line('FAIL: no error for ' || p_code);
      exception
         when others then
            dbms_output.put_line(
               case
                  when sqlcode = p_code then
                     'PASS'
                  else
                     'FAIL'
               end
               || ' code='
               || sqlcode
               || ' message=' || sqlerrm);
      end;
   end;
begin
   check_error(trg_support_pkg.c_err_course_full);
   check_error(trg_support_pkg.c_err_invalid_student);
   dbms_output.put_line('letter_grade(87.5)=' || reg_util_pkg.letter_grade(87.5));
   dbms_output.put_line('round_score(87.3)=' || reg_util_pkg.round_score(87.3));
end;
/



   SET SERVEROUTPUT ON
-- ===========================================
-- TRIGGER : trg_students_validate
-- Table : STUDENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT OR UPDATE
-- Rules : R1
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_students_validate before
   insert or update on students
   for each row
begin
   :new.first_name := initcap(trim(:new.first_name));
   :new.last_name := initcap(trim(:new.last_name));
   :new.email := lower(trim(:new.email));
   if :new.status is null then
      :new.status := 'Active';
   end if;
   if :new.email is null
   or not regexp_like(
      :new.email,
      '^[^@ ]+@[^@ .]+(\.[^@ .]+)+$'
   )
   or :new.status not in ( 'Active',
                           'Inactive',
                           'Suspended',
                           'Graduated' ) then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_invalid_student,
         'E-mail must be valid and status must be Active, Inactive, Suspended or Graduated'
      );
   end if;
end;
/
SHOW ERRORS TRIGGER trg_students_validate
-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT
-- Rules : R2, R3, R11
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_enrollments_before_insert before
   insert on enrollments
   for each row
declare
   v_status students.status%type;
   v_gpa    students.gpa%type;
   v_code   courses.course_code%type;
begin
   if :new.enrollment_date is null then
      :new.enrollment_date := sysdate;
   end if;
   if :new.status is null then
      :new.status := 'Active';
   end if;
   select status,
          gpa
     into
      v_status,
      v_gpa
     from students
    where student_id = :new.student_id;
   select course_code
     into v_code
     from courses
    where course_id = :new.course_id;
   if v_status is null
   or v_status <> 'Active' then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_student_not_active,
         'Student '
         || :new.student_id
         || ' has status '
         || nvl(
            v_status,
            'NULL'
         )
      );
   end if;
   if
      regexp_substr(
         v_code,
         '[[:digit:]]'
      ) = reg_constants_pkg.c_advanced_level
      and nvl(
         v_gpa,
         0
      ) < reg_constants_pkg.c_advanced_gpa_min
   then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_gpa_too_low,
         'Student '
         || :new.student_id
         || ' GPA '
         || nvl(
            to_char(v_gpa),
            'NULL'
         )
         || ' for '
         || v_code
      );
   end if;
exception
   when no_data_found then
      null; -- Existing foreign keys reject unknown IDs.
end;
/
SHOW ERRORS TRIGGER trg_enrollments_before_insert
-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT OR UPDATE OF score, grade
-- Rules : R5, R6
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_enrollments_score before
   insert or update of score,grade on enrollments
   for each row
begin
   if
      updating('GRADE')
      and not updating('SCORE')
      and nvl(
         :new.grade,
         '~'
      ) <> nvl(
         :old.grade,
         '~'
      )
   then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_grade_change,
         'Enrollment ' || :old.enrollment_id
      );
   end if;
   if
      :new.score is not null
      and ( :new.score < reg_constants_pkg.c_score_min
      or :new.score > reg_constants_pkg.c_score_max )
   then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_invalid_score,
         'Enrollment '
         || :new.enrollment_id
         || ' score '
         || :new.score
      );
   end if;
   :new.score := reg_util_pkg.round_score(:new.score);
   :new.grade := reg_util_pkg.letter_grade(:new.score);
end;
/
SHOW ERRORS TRIGGER trg_enrollments_score
-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table : COURSES
-- Timing : BEFORE | Level: ROW
-- Events : DELETE OR UPDATE OF max_students
-- Rules : R9
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_courses_protect before
   delete or update of max_students on courses
   for each row
declare
   v_count number;
begin
   if deleting then
      select count(*)
        into v_count
        from enrollments
       where course_id = :old.course_id;
      if v_count > 0 then
         trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_in_use,
            :old.course_code
            || ' has '
            || v_count
            || ' enrollment(s)'
         );
      end if;
   elsif updating then
      select count(*)
        into v_count
        from enrollments
       where course_id = :old.course_id
         and status = 'Active';
      if :new.max_students < v_count then
         trg_support_pkg.raise_error(
            trg_support_pkg.c_err_capacity_too_low,
            :old.course_code
            || ' has '
            || v_count
            || ' Active enrollment(s)'
         );
      end if;
   end if;
end;
/
SHOW ERRORS TRIGGER trg_courses_protect



SET SERVEROUTPUT ON
-- Mutating-table demonstration. This temporary trigger is dropped before
-- installing the production capacity check. Its test catches the expected error.
-- ===========================================
-- TRIGGER : trg_capacity_mutating_demo
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT
-- Rules : R4 (deliberately incorrect demonstration)
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_capacity_mutating_demo before
   insert on enrollments
   for each row
declare
   v_count number;
begin
   select count(*)
     into v_count
     from enrollments
    where course_id = :new.course_id;
end;
/
pro    === Expected mutating-table error (the INSERT is undone) ===
begin
   begin
      insert into enrollments (
         enrollment_id,
         student_id,
         course_id,
         enrollment_date,
         status,
         grade,
         score
      )
         select enrollment_seq.nextval,
                1010,
                103,
                sysdate,
                'Active',
                null,
                null
           from dual;
      dbms_output.put_line('FAIL: mutating-table demo did not fail');
   exception
      when others then
         dbms_output.put_line(
            case
               when sqlcode = - 4091 then
                  'PASS'
               else
                  'FAIL'
            end
            || ' expected ORA-04091; actual '
            || sqlcode
            || ' ' || sqlerrm);
   end;
end;
/
drop trigger trg_capacity_mutating_demo;
-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table : ENROLLMENTS
-- Timing : AFTER | Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules : R7
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_enrollments_audit after
   insert or update or delete on enrollments
   for each row
declare
   v_action        char(1);
   v_enrollment_id enrollments.enrollment_id%type;
   v_student_id    enrollments.student_id%type;
   v_course_id     enrollments.course_id%type;
   v_old_status    enrollments.status%type;
   v_new_status    enrollments.status%type;
   v_old_score     enrollments.score%type;
   v_new_score     enrollments.score%type;
   v_old_grade     enrollments.grade%type;
   v_new_grade     enrollments.grade%type;
begin
   if inserting then
      v_action := 'I';
      v_enrollment_id := :new.enrollment_id;
      v_student_id := :new.student_id;
      v_course_id := :new.course_id;
   elsif updating then
      v_action := 'U';
      v_enrollment_id := :new.enrollment_id;
      v_student_id := :new.student_id;
      v_course_id := :new.course_id;
   else
      v_action := 'D';
      v_enrollment_id := :old.enrollment_id;
      v_student_id := :old.student_id;
      v_course_id := :old.course_id;
   end if;
   if not inserting then
      v_old_status := :old.status;
      v_old_score := :old.score;
      v_old_grade := :old.grade;
   end if;
   if not deleting then
      v_new_status := :new.status;
      v_new_score := :new.score;
      v_new_grade := :new.grade;
   end if;
   insert into enrollment_audit (
      audit_id,
      enrollment_id,
      student_id,
      course_id,
      action,
      old_status,
      new_status,
      old_score,
      new_score,
      old_grade,
      new_grade
   ) values
      ( enrollment_audit_seq.nextval,
        v_enrollment_id,
        v_student_id,
        v_course_id,
        v_action,
        v_old_status,
        v_new_status,
        v_old_score,
        v_new_score,
        v_old_grade,
        v_new_grade );
end;
/
SHOW ERRORS TRIGGER trg_enrollments_audit
-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table : STUDENTS
-- Timing : AFTER | Level: ROW
-- Events : UPDATE OF status
-- Rules : R8
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_students_status_cascade after
   update of status on students
   for each row
   when ( old.status = 'Active'
      and new.status <> 'Active' )
begin
   update enrollments
      set
      status = 'Dropped'
    where student_id = :new.student_id
      and status = 'Active';
   dbms_output.put_line('Student '
                        || :new.student_id
                        || ': '
                        || sql%rowcount || ' Active enrollment(s) set to Dropped');
end;
/
SHOW ERRORS TRIGGER trg_students_status_cascade
-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table : ENROLLMENTS
-- Timing : AFTER | Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules : R4
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_enrollments_capacity after
   insert or update of status on enrollments
declare
   v_code courses.course_code%type;
   v_used number;
   v_max  courses.max_students%type;
begin
   select course_code,
          active_count,
          max_students
     into
      v_code,
      v_used,
      v_max
     from (
      select c.course_code,
             c.max_students,
             count(e.enrollment_id) as active_count
        from courses c
        left join enrollments e
      on e.course_id = c.course_id
         and e.status = 'Active'
       group by c.course_id,
                c.course_code,
                c.max_students
      having count(e.enrollment_id) > c.max_students
       order by c.course_code
   )
    where rownum = 1;
   trg_support_pkg.raise_error(
      trg_support_pkg.c_err_course_full,
      v_code
      || ' has '
      || v_used
      || ' of '
      || v_max
      || ' seats taken'
   );
exception
   when no_data_found then
      null;
end;
/
SHOW ERRORS TRIGGER trg_enrollments_capacity
-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules : R10
-- Author : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace trigger trg_enrollments_maintenance before
   insert or update or delete on enrollments
begin
  -- One test per statement stops all rows before any row trigger or DML work.
   if trg_support_pkg.is_maintenance_mode then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
   end if;
end;
/
SHOW ERRORS TRIGGER trg_enrollments_maintenance


SET SERVEROUTPUT ON
-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition, course and enrollment audit reports
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Kenny Niyonshuti | ID: 29367
-- ===========================================
create or replace package report_pkg is
   function tuition_for_student (
      p_student_id number
   ) return number;
   function tuition_for_credits (
      p_credits number
   ) return number;
   procedure student_transcript (
      p_student_id in number
   );
   procedure course_report (
      p_department in varchar2 default null
   );
   procedure audit_report (
      p_since in timestamp default trunc(systimestamp)
   );
end report_pkg;
/
create or replace package body report_pkg is
  -- Purpose: price a credit total; p_credits IN; R10.
   function tuition_for_credits (
      p_credits number
   ) return number is
   begin
      return nvl(
         p_credits,
         0
      ) * reg_constants_pkg.c_tuition_per_credit;
   end;

  -- Purpose: active tuition per student; p_student_id IN; R10.
   function tuition_for_student (
      p_student_id number
   ) return number is
      v_credits number;
   begin
      select nvl(
         sum(c.credits),
         0
      )
        into v_credits
        from enrollments e
        join courses c
      on c.course_id = e.course_id
       where e.student_id = p_student_id
         and e.status = reg_constants_pkg.c_enrollment_active;
      return tuition_for_credits(v_credits);
   end;

  -- Purpose: print courses, GPA, credits and tuition; p_student_id IN; R6,R10.
   procedure student_transcript (
      p_student_id in number
   ) is
      v_gpa     students.gpa%type;
      v_credits number := 0;
   begin
      begin
         select gpa
           into v_gpa
           from students
          where student_id = p_student_id;
      exception
         when no_data_found then
            dbms_output.put_line('Unknown student');
            return;
      end;
      dbms_output.put_line('Transcript: ' || reg_util_pkg.student_name(p_student_id));
      for r in (
         select c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.grade,
                e.status
           from enrollments e
           join courses c
         on c.course_id = e.course_id
          where e.student_id = p_student_id
          order by c.course_code
      ) loop
         dbms_output.put_line(r.course_code
                              || ' | '
                              || r.course_name
                              || ' | '
                              || r.credits
                              || ' credits | '
                              || nvl(
            to_char(r.score),
            'Not graded'
         )
                              || ' | ' || nvl(
            reg_util_pkg.letter_grade(r.score),
            'Not graded'
         ));
         if r.status = reg_constants_pkg.c_enrollment_active then
            v_credits := v_credits + r.credits;
         end if;
      end loop;
      dbms_output.put_line('GPA: '
                           || nvl(
         to_char(v_gpa),
         'N/A'
      )
                           || ' | Active credits: '
                           || v_credits
                           || ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
   end;

  -- Purpose: report seats and grade distribution with nested cursors; department IN; R3,R6.
   procedure course_report (
      p_department in varchar2 default null
   ) is
      cursor c_courses is
      select course_id,
             course_code,
             course_name
        from courses
       where p_department is null
          or department = p_department
       order by course_code;
      cursor c_enrollments (
         p_id number
      ) is
      select score
        from enrollments
       where course_id = p_id;
      v_course   c_courses%rowtype;
      v_a        number;
      v_b        number;
      v_c        number;
      v_d        number;
      v_f        number;
      v_ungraded number;
      v_letter   varchar2(1);
   begin
      dbms_output.put_line('Course report: ' || nvl(
         p_department,
         'All departments'
      ));
      open c_courses;
      loop
         fetch c_courses into v_course;
         exit when c_courses%notfound;
         v_a := 0;
         v_b := 0;
         v_c := 0;
         v_d := 0;
         v_f := 0;
         v_ungraded := 0;
         for r in c_enrollments(v_course.course_id) loop
            v_letter := reg_util_pkg.letter_grade(r.score);
            if v_letter is null then
               v_ungraded := v_ungraded + 1;
            else
               case v_letter
                  when 'A' then
                     v_a := v_a + 1;
                  when 'B' then
                     v_b := v_b + 1;
                  when 'C' then
                     v_c := v_c + 1;
                  when 'D' then
                     v_d := v_d + 1;
                  else
                     v_f := v_f + 1;
               end case;
            end if;
         end loop;
         dbms_output.put_line(v_course.course_code
                              || ' '
                              || v_course.course_name
                              || ' | seats left '
                              || reg_util_pkg.seats_left(v_course.course_id)
                              || ' | A '
                              || v_a
                              || ' B '
                              || v_b
                              || ' C '
                              || v_c
                              || ' D '
                              || v_d
                              || ' F '
                              || v_f
                              || ' ungraded ' || v_ungraded);
      end loop;
      close c_courses;
   end;
  -- Purpose: print ordered audit history with nested explicit/parameter cursors; R7.
   procedure audit_report (
      p_since in timestamp default trunc(systimestamp)
   ) is
      cursor c_enrollments is
      select distinct a.enrollment_id,
                      nvl(
                         s.first_name
                         || ' '
                         || s.last_name,
                         'Unknown student'
                      ) as student_name,
                      nvl(
                         c.course_code,
                         'Unknown course'
                      ) as course_code
        from enrollment_audit a
        left join students s
      on s.student_id = a.student_id
        left join courses c
      on c.course_id = a.course_id
       where a.changed_at >= p_since
       order by a.enrollment_id;
      cursor c_changes (
         p_enrollment_id number
      ) is
      select action,
             old_status,
             new_status,
             old_score,
             new_score,
             old_grade,
             new_grade,
             changed_by,
             changed_at
        from enrollment_audit
       where enrollment_id = p_enrollment_id
         and changed_at >= p_since
       order by changed_at,
                audit_id;
      v_enrollment c_enrollments%rowtype;
      v_inserts    number := 0;
      v_updates    number := 0;
      v_deletes    number := 0;
   begin
      dbms_output.put_line('Audit since ' || to_char(
         p_since,
         'YYYY-MM-DD HH24:MI:SS'
      ));
      open c_enrollments;
      loop
         fetch c_enrollments into v_enrollment;
         exit when c_enrollments%notfound;
         dbms_output.put_line('Enrollment '
                              || v_enrollment.enrollment_id
                              || ' | '
                              || v_enrollment.student_name
                              || ' | ' || v_enrollment.course_code);
         for r in c_changes(v_enrollment.enrollment_id) loop
            case r.action
               when 'I' then
                  v_inserts := v_inserts + 1;
               when 'U' then
                  v_updates := v_updates + 1;
               when 'D' then
                  v_deletes := v_deletes + 1;
            end case;
            dbms_output.put_line(r.action
                                 || ' | status '
                                 || nvl(
               r.old_status,
               'NULL'
            )
                                 || ' -> '
                                 || nvl(
               r.new_status,
               'NULL'
            )
                                 || ' | score '
                                 || nvl(
               to_char(r.old_score),
               'NULL'
            )
                                 || ' -> '
                                 || nvl(
               to_char(r.new_score),
               'NULL'
            )
                                 || ' | grade '
                                 || nvl(
               r.old_grade,
               'NULL'
            )
                                 || ' -> '
                                 || nvl(
               r.new_grade,
               'NULL'
            )
                                 || ' | by '
                                 || r.changed_by
                                 || ' at ' || to_char(
               r.changed_at,
               'HH24:MI:SS'
            ));
         end loop;
      end loop;
      close c_enrollments;
      dbms_output.put_line('Totals: I='
                           || v_inserts
                           || ' U='
                           || v_updates
                           || ' D=' || v_deletes);
   end;
end report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg




SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 150
pro    === Go-Live tests G1-G17: one transaction, plain SQL DML ===
declare
   v_new_student_id     students.student_id%type;
   v_bad_student_id     students.student_id%type;
   v_new_enrollment_id  enrollments.enrollment_id%type;
   v_first              students.first_name%type;
   v_last               students.last_name%type;
   v_email              students.email%type;
   v_status             students.status%type;
   v_date               enrollments.enrollment_date%type;
   v_score              enrollments.score%type;
   v_grade              enrollments.grade%type;
   v_mismatches         number;
   v_count              number;
   v_i                  number;
   v_u                  number;
   v_d                  number;
   v_before_enrollments number;
   v_before_students    number;
   v_before_audit       number;
   v_before_max         courses.max_students%type;
   procedure verdict (
      p_test   varchar2,
      p_ok     boolean,
      p_detail varchar2
   ) is
   begin
      dbms_output.put_line(p_test
                           || ' '
                           ||
         case
            when p_ok then
               'PASS'
            else
               'FAIL'
         end
                           || ' | ' || p_detail);
   end;
begin
   select count(*)
     into v_before_enrollments
     from enrollments;
   select count(*)
     into v_before_students
     from students;
   select count(*)
     into v_before_audit
     from enrollment_audit;
   select max_students
     into v_before_max
     from courses
    where course_id = 115;
   dbms_output.put_line('Before: enrollments='
                        || v_before_enrollments
                        || ' students='
                        || v_before_students
                        || ' audit='
                        || v_before_audit
                        || ' course115 seats=' || v_before_max);
   begin
      update enrollments
         set
         score = score
       where score is not null;
      v_count := sql%rowcount;
      select count(*)
        into v_mismatches
        from enrollments e
       where e.score is not null
         and ( e.grade is null
          or e.grade <> case
         when e.score >= 90 then
            'A'
         when e.score >= 80 then
            'B'
         when e.score >= 70 then
            'C'
         when e.score >= 60 then
            'D'
         else
            'F'
                        end );
      verdict(
         'G1',
         v_count = 71
            and v_mismatches = 0,
         'updated='
         || v_count
         || ' remaining mismatches='
         || v_mismatches
      );
   exception
      when others then
         verdict(
            'G1',
            false,
            sqlerrm
         );
   end;
   select nvl(
      max(student_id),
      0
   ) + 1
     into v_new_student_id
     from students;
   v_bad_student_id := v_new_student_id + 1;
   begin
      insert into students (
         student_id,
         first_name,
         last_name,
         email,
         gpa,
         status
      ) values
         ( v_new_student_id,
           ' jane ',
           ' DOE',
           'Jane.Doe@Email.com',
           3.2,
           null );
      select first_name,
             last_name,
             email,
             status
        into
         v_first,
         v_last,
         v_email,
         v_status
        from students
       where student_id = v_new_student_id;
      verdict(
         'G2',
         v_first = 'Jane'
            and v_last = 'Doe'
            and v_email = 'jane.doe@email.com'
            and v_status = 'Active',
         v_first
         || ' / '
         || v_last
         || ' / '
         || v_email
         || ' / '
         || v_status
      );
   exception
      when others then
         verdict(
            'G2',
            false,
            sqlerrm
         );
   end;
   begin
      insert into students (
         student_id,
         first_name,
         last_name,
         email,
         gpa
      ) values
         ( v_bad_student_id,
           'Jane',
           'Doe',
           'jane.doe-at-email',
           3.2 );
      verdict(
         'G3',
         false,
         'invalid student inserted'
      );
   exception
      when others then
         verdict(
            'G3',
            sqlcode = trg_support_pkg.c_err_invalid_student,
            sqlerrm
         );
   end;
   begin
      update students
         set
         status = 'Expelled'
       where student_id = 1001;
      verdict(
         'G4',
         false,
         'invalid status accepted'
      );
   exception
      when others then
         verdict(
            'G4',
            sqlcode = trg_support_pkg.c_err_invalid_student,
            sqlerrm
         );
   end;
   begin
      select enrollment_seq.nextval
        into v_new_enrollment_id
        from dual;
      insert into enrollments (
         enrollment_id,
         student_id,
         course_id,
         score,
         grade
      ) values
         ( v_new_enrollment_id,
           1010,
           103,
           null,
           null );
      select enrollment_date,
             status
        into
         v_date,
         v_status
        from enrollments
       where enrollment_id = v_new_enrollment_id;
      verdict(
         'G5',
         trunc(v_date) = trunc(sysdate)
            and v_status = 'Active',
         'enrollment='
         || v_new_enrollment_id
         || ' date='
         || to_char(
            v_date,
            'YYYY-MM-DD'
         )
         || ' status='
         || v_status
      );
   exception
      when others then
         verdict(
            'G5',
            false,
            sqlerrm
         );
   end;
   begin
      insert into enrollments (
         enrollment_id,
         student_id,
         course_id
      ) values
         ( enrollment_seq.nextval,
           1016,
           110 );
      verdict(
         'G6',
         false,
         'low-GPA student enrolled'
      );
   exception
      when others then
         verdict(
            'G6',
            sqlcode = trg_support_pkg.c_err_gpa_too_low,
            sqlerrm
         );
   end;
   begin
      update students
         set
         status = 'Suspended'
       where student_id = 1049;
      select count(*)
        into v_count
        from enrollments
       where student_id = 1049
         and status = 'Dropped';
      verdict(
         'G7',
         v_count = 1,
         'Dropped enrollment count=' || v_count
      );
   exception
      when others then
         verdict(
            'G7',
            false,
            sqlerrm
         );
   end;
   begin
      insert into enrollments (
         enrollment_id,
         student_id,
         course_id
      ) values
         ( enrollment_seq.nextval,
           1049,
           105 );
      verdict(
         'G8',
         false,
         'Suspended student enrolled'
      );
   exception
      when others then
         verdict(
            'G8',
            sqlcode = trg_support_pkg.c_err_student_not_active,
            sqlerrm
         );
   end;
   begin
      update courses
         set
         max_students = 3
       where course_id = 115;
      select max_students
        into v_count
        from courses
       where course_id = 115;
      verdict(
         'G9',
         v_count = 3,
         'max_students=' || v_count
      );
   exception
      when others then
         verdict(
            'G9',
            false,
            sqlerrm
         );
   end;
   begin
      insert into enrollments (
         enrollment_id,
         student_id,
         course_id
      ) values
         ( enrollment_seq.nextval,
           1020,
           115 );
      verdict(
         'G10',
         false,
         'over-capacity enrollment inserted'
      );
   exception
      when others then
         verdict(
            'G10',
            sqlcode = trg_support_pkg.c_err_course_full,
            sqlerrm
         );
   end;
   begin
      update courses
         set
         max_students = 2
       where course_id = 115;
      verdict(
         'G11',
         false,
         'too-low capacity accepted'
      );
   exception
      when others then
         verdict(
            'G11',
            sqlcode = trg_support_pkg.c_err_capacity_too_low,
            sqlerrm
         );
   end;
   begin
      update enrollments
         set
         score = 87.3
       where enrollment_id = v_new_enrollment_id;
      select score,
             grade
        into
         v_score,
         v_grade
        from enrollments
       where enrollment_id = v_new_enrollment_id;
      verdict(
         'G12',
         v_score = 87.5
            and v_grade = 'B',
         'score='
         || v_score
         || ' grade='
         || v_grade
      );
   exception
      when others then
         verdict(
            'G12',
            false,
            sqlerrm
         );
   end;
   begin
      update enrollments
         set
         score = 105
       where enrollment_id = 5;
      verdict(
         'G13',
         false,
         'invalid score accepted'
      );
   exception
      when others then
         verdict(
            'G13',
            sqlcode = trg_support_pkg.c_err_invalid_score,
            sqlerrm
         );
   end;
   begin
      update enrollments
         set
         grade = 'A'
       where enrollment_id = 5;
      verdict(
         'G14',
         false,
         'grade-only change accepted'
      );
   exception
      when others then
         verdict(
            'G14',
            sqlcode = trg_support_pkg.c_err_grade_change,
            sqlerrm
         );
   end;
   begin
      delete from courses
       where course_id = 101;
      verdict(
         'G15',
         false,
         'course with enrollments deleted'
      );
   exception
      when others then
         verdict(
            'G15',
            sqlcode = trg_support_pkg.c_err_course_in_use,
            sqlerrm
         );
   end;
   begin
      trg_support_pkg.set_maintenance_mode(true);
      begin
         delete from enrollments
          where enrollment_id = 75;
         verdict(
            'G16',
            false,
            'DELETE allowed in maintenance mode'
         );
      exception
         when others then
            verdict(
               'G16',
               sqlcode = trg_support_pkg.c_err_maintenance_mode,
               sqlerrm
            );
      end;
      trg_support_pkg.set_maintenance_mode(false);
   exception
      when others then
         trg_support_pkg.set_maintenance_mode(false);
         verdict(
            'G16',
            false,
            sqlerrm
         );
   end;
   select count(
      case
         when action = 'I' then
            1
      end
   ),
          count(
             case
                when action = 'U' then
                   1
             end
          ),
          count(
             case
                when action = 'D' then
                   1
             end
          )
     into
      v_i,
      v_u,
      v_d
     from enrollment_audit;
   verdict(
      'G17',
      v_i = 1
         and v_u = 73
         and v_d = 0,
      'audit rows I='
      || v_i
      || ' U='
      || v_u
      || ' D='
      || v_d
   );
   report_pkg.audit_report;
   rollback;
   dbms_output.put_line('Transaction rolled back.');
exception
   when others then
      trg_support_pkg.set_maintenance_mode(false);
      dbms_output.put_line('Unexpected top-level failure: ' || sqlerrm);
      rollback;
end;
/
pro    === G18: final SQL proof after ROLLBACK ===
select (
   select count(*)
     from enrollments
) as enrollments,
       (
          select count(*)
            from students
       ) as students,
       (
          select max_students
            from courses
           where course_id = 115
       ) as course115_seats,
       (
          select count(*)
            from enrollment_audit
       ) as audit_rows
  from dual;


   SET SERVEROUTPUT ON
SET LINESIZE 180
COLUMN object_name FORMAT A35
COLUMN object_type FORMAT A18
COLUMN trigger_name FORMAT A35
COLUMN table_name FORMAT A15
COLUMN trigger_type FORMAT A20
COLUMN triggering_event FORMAT A30
COLUMN status FORMAT A10
pro    === Assignment 6 trigger inventory ===
select trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
  from user_triggers
 where trigger_name in ( 'TRG_STUDENTS_VALIDATE',
                         'TRG_ENROLLMENTS_BEFORE_INSERT',
                         'TRG_ENROLLMENTS_SCORE',
                         'TRG_COURSES_PROTECT',
                         'TRG_ENROLLMENTS_AUDIT',
                         'TRG_STUDENTS_STATUS_CASCADE',
                         'TRG_ENROLLMENTS_CAPACITY',
                         'TRG_ENROLLMENTS_MAINTENANCE' )
 order by trigger_name;
pro    === Disable audit only; other protections remain enabled ===
alter trigger trg_enrollments_audit disable;
select count(*) as audit_before
  from enrollment_audit;
update enrollments
   set
   score = score
 where enrollment_id = 1;
select count(*) as audit_during_disabled
  from enrollment_audit;
rollback;
alter trigger trg_enrollments_audit enable;
pro    === Object validity and trigger enabled status ===
select object_name,
       object_type,
       status
  from user_objects
 where ( object_type = 'TRIGGER'
   and object_name like 'TRG_%' )
    or ( object_name = 'TRG_SUPPORT_PKG'
   and object_type in ( 'PACKAGE',
                        'PACKAGE BODY' ) )
 order by object_type,
          object_name;
select trigger_name,
       status
  from user_triggers
 where trigger_name in ( 'TRG_STUDENTS_VALIDATE',
                         'TRG_ENROLLMENTS_BEFORE_INSERT',
                         'TRG_ENROLLMENTS_SCORE',
                         'TRG_COURSES_PROTECT',
                         'TRG_ENROLLMENTS_AUDIT',
                         'TRG_STUDENTS_STATUS_CASCADE',
                         'TRG_ENROLLMENTS_CAPACITY',
                         'TRG_ENROLLMENTS_MAINTENANCE' )
 order by trigger_name;
pro    === Final grade mismatches (G1 was rolled back) ===
select e.enrollment_id,
       s.first_name
       || ' '
       || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade as stored_grade,
       case
          when e.score >= 90 then
             'A'
          when e.score >= 80 then
             'B'
          when e.score >= 70 then
             'C'
          when e.score >= 60 then
             'D'
          else
             'F'
       end as correct_grade
  from enrollments e
  join students s
on s.student_id = e.student_id
  join courses c
on c.course_id = e.course_id
 where e.score is not null
   and ( e.grade is null
    or e.grade <> case
   when e.score >= 90 then
      'A'
   when e.score >= 80 then
      'B'
   when e.score >= 70 then
      'C'
   when e.score >= 60 then
      'D'
   else
      'F'
                  end )
 order by e.enrollment_id;
pro    === Final over-capacity courses ===
select c.course_id,
       c.course_code,
       c.max_students,
       count(e.enrollment_id) as active_enrollments
  from courses c
  left join enrollments e
on e.course_id = c.course_id
   and e.status = 'Active'
 group by c.course_id,
          c.course_code,
          c.max_students
having count(e.enrollment_id) > c.max_students
 order by c.course_id;
pro    === Final student formatting ===
select student_id,
       first_name,
       last_name,
       email
  from students
 where email <> lower(email)
    or first_name <> initcap(trim(first_name))
    or last_name <> initcap(trim(last_name))
 order by student_id;