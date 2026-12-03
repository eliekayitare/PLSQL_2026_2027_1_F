-- ======================================================================
-- phase 0 : setup and sql baseline (10 points)
-- script  : 01_setup_and_baseline.sql
-- Name: NKINGI Welldone
-- Id:20251IMA021
-- ======================================================================

set serveroutput on size unlimited
set linesize 200
set pagesize 100
set feedback on

-- ----------------------------------------------------------------------
-- 0.1 the audit table and its sequence
-- ----------------------------------------------------------------------
declare
  v_count pls_integer;

  function coltype(p_column in varchar2) return varchar2 is
    v_type varchar2(100);
  begin
    select case
             when data_type = 'NUMBER' then
               'number'
               || case when data_precision is not null
                       then '(' || data_precision
                            || case when nvl(data_scale, 0) > 0
                                    then ',' || data_scale end
                            || ')'
                  end
             when data_type in ('VARCHAR2', 'CHAR', 'NVARCHAR2', 'NCHAR') then
               lower(data_type) || '(' || char_length || ')'
             else lower(data_type)
           end
    into   v_type
    from   user_tab_columns
    where  table_name  = 'ENROLLMENTS'
    and    column_name = upper(p_column);
    return v_type;
  end coltype;
begin
  select count(*) into v_count from user_tables where table_name = 'ENROLLMENT_AUDIT';
  if v_count = 0 then
    execute immediate
      'create table enrollment_audit ('
      || 'audit_id number constraint pk_enrollment_audit primary key, '
      || 'enrollment_id ' || coltype('enrollment_id') || ', '
      || 'student_id '    || coltype('student_id')    || ', '
      || 'course_id '     || coltype('course_id')     || ', '
      || 'action char(1) not null constraint ck_enrollment_audit_action '
      ||   'check (action in (''I'', ''U'', ''D'')), '
      || 'old_status '    || coltype('status')        || ', '
      || 'new_status '    || coltype('status')        || ', '
      || 'old_score '     || coltype('score')         || ', '
      || 'new_score '     || coltype('score')         || ', '
      || 'old_grade '     || coltype('grade')         || ', '
      || 'new_grade '     || coltype('grade')         || ', '
      || 'changed_by varchar2(30) default user, '
      || 'changed_at timestamp default systimestamp)';
    dbms_output.put_line('enrollment_audit created');
  else
    dbms_output.put_line('enrollment_audit already exists - kept');
  end if;

  select count(*) into v_count from user_sequences where sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  if v_count = 0 then
    execute immediate 'create sequence enrollment_audit_seq start with 1 increment by 1 nocache';
    dbms_output.put_line('enrollment_audit_seq created');
  else
    dbms_output.put_line('enrollment_audit_seq already exists - kept');
  end if;
end;
/

-- ----------------------------------------------------------------------
-- 0.2 sql baseline: how clean is the data before any trigger exists?
-- ----------------------------------------------------------------------
column student_name format a25
select e.enrollment_id,
       s.first_name || ' ' || s.last_name as student_name,
       c.course_code,
       e.score,
       e.grade                            as stored_grade,
       case when e.score >= 90 then 'A'
            when e.score >= 80 then 'B'
            when e.score >= 70 then 'C'
            when e.score >= 60 then 'D'
            else 'F' end                  as correct_grade
from   enrollments e
       join students s on s.student_id = e.student_id
       join courses c  on c.course_id  = e.course_id
where  e.score is not null
and    nvl(e.grade, '-') <> case when e.score >= 90 then 'A'
                                 when e.score >= 80 then 'B'
                                 when e.score >= 70 then 'C'
                                 when e.score >= 60 then 'D'
                                 else 'F' end
order  by e.enrollment_id;

-- query 2: capacity check
select c.course_code,
       c.max_students,
       count(*) as active_enrollments
from   courses c
       join enrollments e on e.course_id = c.course_id
where  e.status = 'Active'
group  by c.course_id, c.course_code, c.max_students
having count(*) > c.max_students
order  by c.course_code;

-- query 3: formatting check
select student_id, first_name, last_name, email
from   students
where  email <> lower(email)
or     first_name <> initcap(first_name)
or     last_name  <> initcap(last_name)
order  by student_id;










-- ==========================================
-- package:trg_support_pkg
-- purpose:shared logic of the triggers: one constant for every error code,
-- one procedure that raises every error with the same message
-- format, and the maintenance mode switch (rule r10)
-- Name:NKINGI Welldone
-- Id:20251IMA021
-- ==========================================
create or replace package trg_support_pkg as

  -- error codes: one constant for every error of the rules table
  c_err_invalid_student    constant pls_integer := -20101;
  c_err_student_not_active constant pls_integer := -20102;
  c_err_course_full        constant pls_integer := -20103;
  c_err_invalid_score      constant pls_integer := -20104;
  c_err_grade_change       constant pls_integer := -20105;
  c_err_course_in_use      constant pls_integer := -20106;
  c_err_capacity_too_low   constant pls_integer := -20107;
  c_err_maintenance_mode   constant pls_integer := -20108;
  c_err_gpa_too_low        constant pls_integer := -20109;

  procedure raise_error(p_code   in pls_integer,
                        p_detail in varchar2 default null);

  procedure set_maintenance_mode(p_on in boolean);

  function is_maintenance_mode return boolean;

end trg_support_pkg;
/
show errors package trg_support_pkg

create or replace package body trg_support_pkg as

  g_maintenance_mode boolean := false;

  -- ------------------------------------------------------------
  -- function:error_text 
  -- purpose:returns the standard text of an error code
  -- params:p_code (in) - one of the c_err_ constants
  -- rules:r1 to r11 
  -- ------------------------------------------------------------
  function error_text(p_code in pls_integer) return varchar2 is
  begin
    return case p_code
             when c_err_invalid_student    then 'Invalid student data'
             when c_err_student_not_active then 'Student is not active'
             when c_err_course_full        then 'Course is full'
             when c_err_invalid_score      then 'Invalid score'
             when c_err_grade_change       then 'Grade cannot be changed on its own'
             when c_err_course_in_use      then 'Course is in use'
             when c_err_capacity_too_low   then 'Capacity is lower than the active enrollments'
             when c_err_maintenance_mode   then 'Maintenance mode is on'
             when c_err_gpa_too_low        then 'Gpa is too low for this course'
             else 'Unknown error'
           end;
  end error_text;

  -- ------------------------------------------------------------
  -- procedure:raise_error
  -- purpose:raises an application error with the standard text of the
  -- code followed by the detail, so that all messages have the
  -- format, for example
  -- 'ora-20103: course is full: cs202 has 25 of 25 seats taken'
  -- p_detail (in) - optional extra text
  -- rules:r1 to r11
  -- ------------------------------------------------------------
  procedure raise_error(p_code   in pls_integer,
                        p_detail in varchar2 default null) is
  begin
    raise_application_error(p_code,
                            error_text(p_code)
                            || case when p_detail is not null
                                    then ': ' || p_detail end);
  end raise_error;

  -- ------------------------------------------------------------
  -- procedure:set_maintenance_mode
  -- purpose:switches the maintenance mode on or off
  -- rules:r10
  -- ------------------------------------------------------------
  procedure set_maintenance_mode(p_on in boolean) is
  begin
    g_maintenance_mode := nvl(p_on, false);
  end set_maintenance_mode;

  -- ------------------------------------------------------------
  -- function:is_maintenance_mode
  -- purpose:tells whether the maintenance mode is on
  -- rules:r10
  -- ------------------------------------------------------------
  function is_maintenance_mode return boolean is
  begin
    return g_maintenance_mode;
  end is_maintenance_mode;

end trg_support_pkg;
/
show errors package body trg_support_pkg

set serveroutput on size unlimited
begin

  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'cs202 has 25 of 25 seats taken');
  exception
    when others then
      dbms_output.put_line('test 1 | sqlcode = ' || sqlcode);
      dbms_output.put_line('test 1 | sqlerrm = ' || sqlerrm);
      dbms_output.put_line('test 1 | '
        || case when sqlcode = trg_support_pkg.c_err_course_full
                then 'pass' else 'fail' end);
  end;

  begin
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
  exception
    when others then
      dbms_output.put_line('test 2 | sqlcode = ' || sqlcode);
      dbms_output.put_line('test 2 | sqlerrm = ' || sqlerrm);
      dbms_output.put_line('test 2 | '
        || case when sqlcode = trg_support_pkg.c_err_invalid_score
                then 'pass' else 'fail' end);
  end;

  dbms_output.put_line('test 3 | at the start: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);
  trg_support_pkg.set_maintenance_mode(true);
  dbms_output.put_line('test 3 | after set true: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);
  trg_support_pkg.set_maintenance_mode(false);
  dbms_output.put_line('test 3 | after set false: '
    || case when trg_support_pkg.is_maintenance_mode then 'on' else 'off' end);

  dbms_output.put_line('test 4 | letter_grade(95) = ' || reg_util_pkg.letter_grade(95)
    || ' | letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5)
    || ' | letter_grade(null) is null: '
    || case when reg_util_pkg.letter_grade(null) is null then 'yes' else 'no' end);
  dbms_output.put_line('test 4 | round_score(87.3) = '
    || to_char(reg_util_pkg.round_score(87.3), 'fm990.0')
    || ' | round_score(87.2) = ' || to_char(reg_util_pkg.round_score(87.2), 'fm990.0'));
end;
/




 ==========================================
-- trigger:trg_students_validate
-- table:students
-- timing: before | level: row
-- events:insert or update
-- rules:r1
-- Name:NKINGI Welldone
-- Id:20251IMA021
-- ==========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
declare
  v_at pls_integer; 
begin
  -- r1: names are stored trimmed and in proper case, the e-mail is stored in
  -- lower case. the new values are changed directly in :new.
  :new.first_name := initcap(trim(:new.first_name));
  :new.last_name  := initcap(trim(:new.last_name));
  :new.email      := lower(trim(:new.email));

  -- r1: a missing status becomes active
  if :new.status is null then
    :new.status := reg_constants_pkg.c_student_active;
  end if;

  -- r1: an e-mail must contain '@' and a '.' after it. a missing e-mail is
  -- not checked, so students without an e-mail can still be updated.
  if :new.email is not null then
    v_at := instr(:new.email, '@');
    if v_at = 0 or instr(:new.email, '.', v_at) = 0 then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                  'invalid e-mail ' || :new.email);
    end if;
  end if;

  -- r1: the status must be one of the four allowed values
  if :new.status not in (reg_constants_pkg.c_student_active,
                         'Inactive', 'Suspended', 'Graduated') then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                'invalid status ' || :new.status);
  end if;
end trg_students_validate;
/
show errors trigger trg_students_validate

-- ==========================================
-- trigger:trg_enrollments_before_insert
-- table:enrollments
-- timing:before | level: row
-- events:insert
-- rules:r2, r3, r11
-- Name:UMUTONIWASE Sonia
-- ==========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
  v_status students.status%type;
  v_gpa    students.gpa%type;
  v_code   courses.course_code%type;
  v_found  boolean := true;
  v_level  number;
begin
  -- r2: today's date and the status active when they are not supplied
  if :new.enrollment_date is null then
    :new.enrollment_date := trunc(sysdate);
  end if;
  if :new.status is null then
    :new.status := reg_constants_pkg.c_enroll_active;
  end if;

  begin
    select status, gpa
    into   v_status, v_gpa
    from   students
    where  student_id = :new.student_id;
  exception
    when no_data_found then
      v_found := false;
  end;

  if v_found then
    -- r3: only active students may be enrolled
    if v_status is null or v_status <> reg_constants_pkg.c_student_active then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                  'student ' || :new.student_id
                                  || ' has the status ' || nvl(v_status, 'null'));
    end if;

    begin
      select course_code into v_code from courses where course_id = :new.course_id;
      v_level := floor(to_number(regexp_substr(v_code, '[0-9]+')) / 100) * 100;
      if v_level = reg_constants_pkg.c_advanced_level
         and nvl(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    v_code || ' needs a gpa of at least '
                                    || reg_constants_pkg.c_gpa_min_500
                                    || ' but student ' || :new.student_id
                                    || ' has ' || nvl(to_char(v_gpa), 'no gpa'));
      end if;
    exception
      when no_data_found then
        null;
    end;
  end if;
end trg_enrollments_before_insert;
/
show errors trigger trg_enrollments_before_insert

-- ==========================================
-- trigger:trg_enrollments_score
-- table:enrollments
-- timing:before | level: row
-- events:insert or update of score, grade
-- rules:r5,r6
-- Name:UMUTONIWASE Sonia | Id:20251IMA013
-- ==========================================


CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
FOLLOWS trg_enrollments_before_insert
BEGIN
  -- R6: A grade cannot be changed directly
  IF UPDATING('grade')
     AND NOT UPDATING('score')
     AND NVL(:NEW.grade, '-') <> NVL(:OLD.grade, '-') THEN

    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_grade_change,
      'enrollment ' || :OLD.enrollment_id ||
      ': change the score, not the grade'
    );
  END IF;

  IF :NEW.score IS NOT NULL THEN
    -- R5: Check the allowed score range
    IF :NEW.score < reg_constants_pkg.c_score_min
       OR :NEW.score > reg_constants_pkg.c_score_max THEN

      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_invalid_score,
        'score ' || :NEW.score || ' is not between ' ||
        reg_constants_pkg.c_score_min || ' and ' ||
        reg_constants_pkg.c_score_max
      );
    END IF;

    -- Round score to the nearest 0.5
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
  END IF;

  -- R5: Calculate grade from score
  IF INSERTING OR UPDATING('score') OR UPDATING('grade') THEN
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  END IF;
END trg_enrollments_score;
/

SHOW ERRORS TRIGGER trg_enrollments_score;

-- ==========================================
-- trigger:trg_courses_protect
-- table:courses
-- timing:before | level: row
-- events:delete or update of max_students
-- rules:r9
-- Author :UMUTONIWASE Sonia| Id:20251IMA013
-- ==========================================

CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count PLS_INTEGER;
BEGIN
  IF DELETING THEN
    -- R9: Prevent deleting courses with enrollments
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE course_id = :OLD.course_id;

    IF v_count > 0 THEN
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_in_use,
        :OLD.course_code || ' still has ' ||
        v_count || ' enrollment(s)'
      );
    END IF;

  ELSIF UPDATING THEN
    -- R9: Capacity cannot be lower than active enrollments
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE course_id = :OLD.course_id
      AND status = reg_constants_pkg.c_enrollment_active;

    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(
        trg_support_pkg.c_err_capacity_too_low,
        :OLD.course_code || ' has ' ||
        v_count || ' active enrollment(s), new capacity is ' ||
        :NEW.max_students
      );
    END IF;
  END IF;
END trg_courses_protect;
/

SHOW ERRORS TRIGGER trg_courses_protect; 

SELECT object_name, status
FROM user_objects
WHERE object_type = 'TRIGGER'
AND object_name IN (
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE'
);

SHOW ERRORS TRIGGER trg_enrollments_before_insert;
SHOW ERRORS TRIGGER trg_enrollments_score;




==========================================
-- trigger:trg_enrollments_audit
-- table:enrollments
-- timing:after | level: row
-- events:insert or update or delete
-- rules:r7
-- Names:NKINGI Welldone |
   Id:20251IMA021
-- ==========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action        enrollment_audit.action%TYPE;
  v_enrollment_id enrollments.enrollment_id%TYPE;
  v_student_id    enrollments.student_id%TYPE;
  v_course_id     enrollments.course_id%TYPE;
BEGIN
  IF INSERTING THEN
    v_action := 'I';
    v_enrollment_id := :NEW.enrollment_id;
    v_student_id := :NEW.student_id;
    v_course_id := :NEW.course_id;

  ELSIF UPDATING THEN
    v_action := 'U';
    v_enrollment_id := :NEW.enrollment_id;
    v_student_id := :NEW.student_id;
    v_course_id := :NEW.course_id;

  ELSE
    v_action := 'D';
    v_enrollment_id := :OLD.enrollment_id;
    v_student_id := :OLD.student_id;
    v_course_id := :OLD.course_id;
  END IF;

  INSERT INTO enrollment_audit
    (audit_id, enrollment_id, student_id, course_id, action,
     old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES
    (enrollment_audit_seq.NEXTVAL,
     v_enrollment_id,
     v_student_id,
     v_course_id,
     v_action,
     :OLD.status,
     :NEW.status,
     :OLD.score,
     :NEW.score,
     :OLD.grade,
     :NEW.grade);

END trg_enrollments_audit;
/

SHOW ERRORS TRIGGER trg_enrollments_audit;
-- ==========================================
-- trigger:trg_students_status_cascade
-- table:students
-- timing:after | level: row (with when)
-- events:update of status
-- rules:r8
-- Author:UMUTONIWASE Sonia | Id:20251IMA013
-- ==========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET status = 'Dropped'
  WHERE student_id = :NEW.student_id
    AND status = reg_constants_pkg.c_enrollment_active;

  DBMS_OUTPUT.PUT_LINE(
    SQL%ROWCOUNT || ' enrollment(s) set to Dropped for student '
    || :NEW.student_id
  );
END trg_students_status_cascade;
/

SHOW ERRORS TRIGGER trg_students_status_cascade;
-- ==========================================
-- trigger:trg_enrollments_capacity
-- table:enrollments
-- timing:after | level: statement
-- events:insert or update of status
-- rules:r4
-- Author:UMUTONIWASE Sonia| Id:20251IMA013
-- ==========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (
    SELECT c.course_code,
           c.max_students,
           COUNT(*) AS active_count
    FROM courses c
    JOIN enrollments e ON e.course_id = c.course_id
    WHERE e.status = reg_constants_pkg.c_enrollment_active
    GROUP BY c.course_id, c.course_code, c.max_students
    HAVING COUNT(*) > c.max_students
  )
  LOOP
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_course_full,
      r.course_code || ' has ' || r.active_count ||
      ' of ' || r.max_students || ' seats taken'
    );
  END LOOP;
END trg_enrollments_capacity;
/

SHOW ERRORS TRIGGER trg_enrollments_capacity;

-- ==========================================
-- trigger:trg_enrollments_maintenance
-- table:enrollments
-- timing:before | level: statement
-- events:insert or update or delete
-- rules:r10
-- Author:UMUTONIWASE Sonia | Id:20251IMA013
-- ==========================================
CREATE OR REPLACE TRIGGER trg_capacity_row_try
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_taken PLS_INTEGER;
BEGIN
  SELECT COUNT(*)
  INTO v_taken
  FROM enrollments
  WHERE course_id = :NEW.course_id
    AND status = reg_constants_pkg.c_enrollment_active;
END trg_capacity_row_try;
/

SHOW ERRORS TRIGGER trg_capacity_row_try;

-- Test the mutating table problem

SET SERVEROUTPUT ON SIZE UNLIMITED;

BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  SELECT 100000 + s.student_id, s.student_id, 103
  FROM students s
  WHERE s.student_id BETWEEN 1001 AND 1003;

  DBMS_OUTPUT.PUT_LINE('insert ... select | no error');

EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(
      'insert ... select | sqlcode = ' || SQLCODE
    );
    DBMS_OUTPUT.PUT_LINE(
      'insert ... select | ' || SQLERRM
    );
END;
/

ROLLBACK;

-- Remove the temporary demonstration trigger

DROP TRIGGER trg_capacity_row_try;






==========================================
-- package : report_pkg
-- Author:UMUTONIWASE Sonia | Id:20251IMA013
-- ==========================================
CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION active_credits(p_student_id NUMBER)
    RETURN NUMBER
    IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_active;

        RETURN v_credits;
    END active_credits;


    FUNCTION tuition_for_credits(p_credits NUMBER)
    RETURN NUMBER
    IS
    BEGIN
        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;


    FUNCTION tuition_for_student(p_student_id NUMBER)
    RETURN NUMBER
    IS
    BEGIN
        RETURN tuition_for_credits(active_credits(p_student_id));
    END tuition_for_student;


    PROCEDURE student_transcript(p_student_id NUMBER)
    IS
        v_gpa students.gpa%TYPE;
    BEGIN
        SELECT gpa
        INTO v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);

        FOR r IN (
            SELECT c.course_code, c.course_name, c.credits,
                   e.score, e.grade
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code
        )
        LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' - ' || r.course_name ||
                ' | Credits: ' || r.credits ||
                ' | Score: ' || NVL(TO_CHAR(r.score), 'N/A') ||
                ' | Grade: ' || NVL(r.grade, 'N/A')
            );
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa);
        DBMS_OUTPUT.PUT_LINE('Active Credits: ' || active_credits(p_student_id));
        DBMS_OUTPUT.PUT_LINE('Tuition: ' || tuition_for_student(p_student_id));
    END student_transcript;


    PROCEDURE course_report(p_department VARCHAR2 DEFAULT NULL)
    IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');

        FOR r IN (
            SELECT c.course_code, c.course_name, c.max_students,
                   COUNT(CASE WHEN e.grade = 'A' THEN 1 END) AS grade_a,
                   COUNT(CASE WHEN e.grade = 'B' THEN 1 END) AS grade_b,
                   COUNT(CASE WHEN e.grade = 'C' THEN 1 END) AS grade_c,
                   COUNT(CASE WHEN e.grade = 'D' THEN 1 END) AS grade_d,
                   COUNT(CASE WHEN e.grade = 'F' THEN 1 END) AS grade_f,
                   COUNT(CASE WHEN e.grade IS NULL THEN 1 END) AS ungraded,
                   COUNT(CASE WHEN e.status = reg_constants_pkg.c_enrollment_active THEN 1 END) AS active_count
            FROM courses c
            LEFT JOIN enrollments e ON c.course_id = e.course_id
            WHERE p_department IS NULL
               OR c.department = p_department
            GROUP BY c.course_code, c.course_name, c.max_students
            ORDER BY c.course_code
        )
        LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' - ' || r.course_name ||
                ' | A: ' || r.grade_a ||
                ' | B: ' || r.grade_b ||
                ' | C: ' || r.grade_c ||
                ' | D: ' || r.grade_d ||
                ' | F: ' || r.grade_f ||
                ' | Ungraded: ' || r.ungraded ||
                ' | Seats left: ' || (r.max_students - r.active_count)
            );
        END LOOP;
    END course_report;


    PROCEDURE audit_report(p_since TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP))
    IS
        v_inserts NUMBER := 0;
        v_updates NUMBER := 0;
        v_deletes NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT');

        FOR r IN (
            SELECT a.audit_id, a.enrollment_id, a.student_id,
                   s.first_name || ' ' || s.last_name AS student_name,
                   c.course_code, a.action,
                   a.old_score, a.new_score,
                   a.old_grade, a.new_grade,
                   a.changed_by, a.changed_at
            FROM enrollment_audit a
            LEFT JOIN students s ON a.student_id = s.student_id
            LEFT JOIN courses c ON a.course_id = c.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.changed_at
        )
        LOOP
            DBMS_OUTPUT.PUT_LINE(
                'Audit ID: ' || r.audit_id ||
                ' | Enrollment: ' || r.enrollment_id ||
                ' | Student: ' || r.student_name ||
                ' | Course: ' || r.course_code ||
                ' | Action: ' || r.action ||
                ' | Score: ' || NVL(TO_CHAR(r.old_score), 'N/A') ||
                ' -> ' || NVL(TO_CHAR(r.new_score), 'N/A') ||
                ' | Grade: ' || NVL(r.old_grade, 'N/A') ||
                ' -> ' || NVL(r.new_grade, 'N/A') ||
                ' | User: ' || r.changed_by ||
                ' | Time: ' || TO_CHAR(r.changed_at, 'YYYY-MM-DD HH24:MI:SS')
            );

            IF r.action = 'I' THEN
                v_inserts := v_inserts + 1;
            ELSIF r.action = 'U' THEN
                v_updates := v_updates + 1;
            ELSIF r.action = 'D' THEN
                v_deletes := v_deletes + 1;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('TOTAL INSERTS: ' || v_inserts);
        DBMS_OUTPUT.PUT_LINE('TOTAL UPDATES: ' || v_updates);
        DBMS_OUTPUT.PUT_LINE('TOTAL DELETES: ' || v_deletes);
    END audit_report;

END report_pkg;
/










 --package : go_live_test
-- Author:NKINGI Welldone | Id:20251IMA021
-- PHASE 6: GO-LIVE TEST
-- Tests the triggers using direct SQL statements.
-- All test changes are rolled back at the end.
-- ========================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- Save the original database state before testing.
VARIABLE b_enr NUMBER
VARIABLE b_stu NUMBER
VARIABLE b_max115 NUMBER
VARIABLE b_aud NUMBER
VARIABLE b_audmax NUMBER

BEGIN
    SELECT COUNT(*) INTO :b_enr FROM enrollments;
    SELECT COUNT(*) INTO :b_stu FROM students;
    SELECT max_students INTO :b_max115
    FROM courses
    WHERE course_id = 115;
    SELECT COUNT(*) INTO :b_aud FROM enrollment_audit;
    SELECT NVL(MAX(audit_id), 0) INTO :b_audmax FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Before: enrollments = ' || :b_enr ||
        ', students = ' || :b_stu ||
        ', course 115 max_students = ' || :b_max115 ||
        ', audit rows = ' || :b_aud
    );
END;
/

DECLARE
    v_start       TIMESTAMP := SYSTIMESTAMP;
    v_rows        PLS_INTEGER;
    v_expected    PLS_INTEGER;
    v_count       PLS_INTEGER;
    v_new_stu     NUMBER;
    v_new_enr     NUMBER;
    v_g5_enr      NUMBER;
    v_scored      NUMBER;
    v_last_enr    NUMBER;
    v_before      PLS_INTEGER;
    v_after       PLS_INTEGER;
    v_first       students.first_name%TYPE;
    v_last        students.last_name%TYPE;
    v_email       students.email%TYPE;
    v_status      students.status%TYPE;
    v_date        enrollments.enrollment_date%TYPE;
    v_score       enrollments.score%TYPE;
    v_grade       enrollments.grade%TYPE;
    v_ins         PLS_INTEGER;
    v_upd         PLS_INTEGER;
    v_del         PLS_INTEGER;

    PROCEDURE result(
        p_id   IN VARCHAR2,
        p_ok   IN BOOLEAN,
        p_text IN VARCHAR2
    ) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            RPAD(p_id, 5) ||
            CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END ||
            ' | ' || p_text
        );
    END result;

    PROCEDURE expect_error(
        p_id      IN VARCHAR2,
        p_code    IN PLS_INTEGER,
        p_sqlcode IN NUMBER,
        p_sqlerrm IN VARCHAR2
    ) IS
    BEGIN
        IF p_sqlcode = p_code THEN
            result(p_id, TRUE, 'sqlcode ' || p_sqlcode || ' | ' || p_sqlerrm);
        ELSE
            result(p_id, FALSE, 'Expected ' || p_code || ', received ' ||
                   p_sqlcode || ' | ' || p_sqlerrm);
        END IF;
    END expect_error;

BEGIN
    SELECT MAX(enrollment_id)
    INTO v_last_enr
    FROM enrollments;

    -- G1: Recheck all existing grades using the score trigger.
    BEGIN
        SELECT COUNT(*)
        INTO v_expected
        FROM enrollments
        WHERE score IS NOT NULL;

        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;

        v_rows := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments e
        WHERE e.score IS NOT NULL
          AND NVL(e.grade, '-') <>
              CASE
                  WHEN e.score >= reg_constants_pkg.c_grade_a THEN 'A'
                  WHEN e.score >= reg_constants_pkg.c_grade_b THEN 'B'
                  WHEN e.score >= reg_constants_pkg.c_grade_c THEN 'C'
                  WHEN e.score >= reg_constants_pkg.c_grade_d THEN 'D'
                  ELSE 'F'
              END;

        result('g1', v_rows = v_expected AND v_count = 0,
               v_rows || ' rows updated, grade mismatches left: ' || v_count);
    EXCEPTION
        WHEN OTHERS THEN
            result('g1', FALSE, SQLERRM);
    END;

    -- G2: Student names and email are formatted automatically.
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1
        INTO v_new_stu
        FROM students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_stu, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
        INTO v_first, v_last, v_email, v_status
        FROM students
        WHERE student_id = v_new_stu;

        result('g2',
               v_first = 'Jane'
               AND v_last = 'Doe'
               AND v_email = 'jane.doe@email.com'
               AND v_status = reg_constants_pkg.c_student_active,
               'stored as ' || v_first || ' / ' || v_last || ' / ' ||
               v_email || ' / ' || v_status);
    EXCEPTION
        WHEN OTHERS THEN
            result('g2', FALSE, SQLERRM);
    END;

    -- G3: An invalid email address must be rejected.
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1
        INTO v_new_stu
        FROM students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_stu, 'John', 'Doe', 'jane.doe-at-email');

        result('g3', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g3', trg_support_pkg.c_err_invalid_student,
                         SQLCODE, SQLERRM);
    END;

    -- G4: An invalid student status must be rejected.
    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;

        result('g4', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g4', trg_support_pkg.c_err_invalid_student,
                         SQLCODE, SQLERRM);
    END;

    -- G5: Find a student who is not already enrolled in course 103.
    -- This avoids the duplicate student/course combination from the old test.
    BEGIN
        SELECT MIN(s.student_id)
        INTO v_new_stu
        FROM students s
        WHERE s.status = reg_constants_pkg.c_student_active
          AND NOT EXISTS (
              SELECT 1
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.course_id = 103
          );

        IF v_new_stu IS NULL THEN
            RAISE_APPLICATION_ERROR(-20991,
                'No active student is available for course 103');
        END IF;

        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, v_new_stu, 103);

        v_g5_enr := v_new_enr;

        SELECT enrollment_date, status
        INTO v_date, v_status
        FROM enrollments
        WHERE enrollment_id = v_g5_enr;

        result('g5',
               TRUNC(v_date) = TRUNC(SYSDATE)
               AND v_status = reg_constants_pkg.c_enrollment_active,
               'inserted with date ' || TO_CHAR(v_date, 'YYYY-MM-DD') ||
               ' and status ' || v_status);
    EXCEPTION
        WHEN OTHERS THEN
            result('g5', FALSE, SQLERRM);
    END;

    -- G6: A student with a low GPA cannot enter a 500-level course.
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, 1016, 110);

        result('g6', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g6', trg_support_pkg.c_err_gpa_too_low,
                         SQLCODE, SQLERRM);
    END;

    -- G7: Changing an active student to Suspended drops active enrollments.
    BEGIN
        SELECT COUNT(*)
        INTO v_before
        FROM enrollments
        WHERE student_id = 1049
          AND status = reg_constants_pkg.c_enrollment_active;

        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_after
        FROM enrollments
        WHERE student_id = 1049
          AND status = reg_constants_pkg.c_enrollment_active;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        result('g7',
               v_before > 0 AND v_after = 0 AND v_count >= v_before,
               v_before || ' active enrollment(s) before, ' ||
               v_after || ' active after, ' || v_count || ' dropped');
    EXCEPTION
        WHEN OTHERS THEN
            result('g7', FALSE, SQLERRM);
    END;

    -- G8: A suspended student cannot create a new enrollment.
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, 1049, 105);

        result('g8', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g8', trg_support_pkg.c_err_student_not_active,
                         SQLCODE, SQLERRM);
    END;

    -- G9: Set course 115 capacity to its current active enrollment count.
    -- The trigger should allow capacity equal to the active count.
    BEGIN
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = 115
          AND status = reg_constants_pkg.c_enrollment_active;

        UPDATE courses
        SET max_students = v_count
        WHERE course_id = 115;

        result('g9',
               SQL%ROWCOUNT = 1,
               'allowed capacity equal to active enrollments: ' || v_count);
    EXCEPTION
        WHEN OTHERS THEN
            result('g9', FALSE, SQLERRM);
    END;

    -- G10: Find a student not already enrolled in course 115.
    -- Since capacity now equals the active count, this extra enrollment
    -- should be rejected by the statement-level capacity trigger.
    BEGIN
        SELECT MIN(s.student_id)
        INTO v_new_stu
        FROM students s
        WHERE s.status = reg_constants_pkg.c_student_active
          AND NOT EXISTS (
              SELECT 1
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.course_id = 115
          );

        IF v_new_stu IS NULL THEN
            RAISE_APPLICATION_ERROR(-20992,
                'No active student is available for course 115');
        END IF;

        SELECT COUNT(*)
        INTO v_before
        FROM enrollments
        WHERE student_id = v_new_stu
          AND course_id = 115;

        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, v_new_stu, 115);

        result('g10', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            SELECT COUNT(*)
            INTO v_after
            FROM enrollments
            WHERE student_id = v_new_stu
              AND course_id = 115;

            IF SQLCODE = trg_support_pkg.c_err_course_full
               AND v_after = v_before THEN
                result('g10', TRUE,
                       'sqlcode ' || SQLCODE || ' | ' || SQLERRM ||
                       ' | insert undone');
            ELSE
                result('g10', FALSE, SQLERRM);
            END IF;
    END;

    -- G11: Capacity below the active enrollment count must be rejected.
    BEGIN
        UPDATE courses
        SET max_students = 1
        WHERE course_id = 115;

        result('g11', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g11', trg_support_pkg.c_err_capacity_too_low,
                         SQLCODE, SQLERRM);
    END;

    -- G12: Score is rounded to the nearest 0.5 and grade is calculated.
    BEGIN
        IF v_g5_enr IS NULL THEN
            RAISE_APPLICATION_ERROR(-20993,
                'G5 did not create an enrollment, so G12 cannot run');
        END IF;

        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enr;

        SELECT score, grade
        INTO v_score, v_grade
        FROM enrollments
        WHERE enrollment_id = v_g5_enr;

        result('g12',
               v_score = 87.5 AND v_grade = 'B',
               'stored as ' || TO_CHAR(v_score, 'FM990.0') ||
               ', grade ' || v_grade);
    EXCEPTION
        WHEN OTHERS THEN
            result('g12', FALSE, SQLERRM);
    END;

    -- Select an existing scored enrollment for the invalid score and grade tests.
    SELECT MIN(enrollment_id)
    INTO v_scored
    FROM enrollments
    WHERE score IS NOT NULL
      AND enrollment_id <> NVL(v_g5_enr, -1);

    -- G13: A score above 100 must be rejected.
    BEGIN
        IF v_scored IS NULL THEN
            RAISE_APPLICATION_ERROR(-20994,
                'No scored enrollment is available for G13');
        END IF;

        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = v_scored;

        result('g13', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g13', trg_support_pkg.c_err_invalid_score,
                         SQLCODE, SQLERRM);
    END;

    -- G14: A grade cannot be changed without changing the score.
    BEGIN
        IF v_scored IS NULL THEN
            RAISE_APPLICATION_ERROR(-20995,
                'No scored enrollment is available for G14');
        END IF;

        UPDATE enrollments
        SET grade = CASE
                        WHEN NVL(grade, '-') = 'A' THEN 'B'
                        ELSE 'A'
                    END
        WHERE enrollment_id = v_scored;

        result('g14', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g14', trg_support_pkg.c_err_grade_change,
                         SQLCODE, SQLERRM);
    END;

    -- G15: A course with enrollments cannot be deleted.
    BEGIN
        DELETE FROM courses
        WHERE course_id = (SELECT MIN(course_id) FROM enrollments);

        result('g15', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g15', trg_support_pkg.c_err_course_in_use,
                         SQLCODE, SQLERRM);
    END;

    -- G16: Maintenance mode must block enrollment changes.
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);

        BEGIN
            DELETE FROM enrollments
            WHERE enrollment_id = v_last_enr;

            result('g16', FALSE, 'No error was raised');
        EXCEPTION
            WHEN OTHERS THEN
                expect_error('g16', trg_support_pkg.c_err_maintenance_mode,
                             SQLCODE, SQLERRM);
        END;

        trg_support_pkg.set_maintenance_mode(FALSE);
    END;

    -- G17: Check audit records created during this test.
    -- Expected: one insert from G5 and updates from G1, G7, and G12.
    BEGIN
        SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
               COUNT(CASE WHEN action = 'U' THEN 1 END),
               COUNT(CASE WHEN action = 'D' THEN 1 END)
        INTO v_ins, v_upd, v_del
        FROM enrollment_audit
        WHERE audit_id > :b_audmax;

        result('g17',
               v_ins = 1 AND v_upd = v_expected + 2 AND v_del = 0,
               'I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
    EXCEPTION
        WHEN OTHERS THEN
            result('g17', FALSE, SQLERRM);
    END;

    -- Display the audit report before rolling back the test.
    report_pkg.audit_report(v_start);

END;
/

-- Undo all data changes made by the tests.
ROLLBACK;

-- G18: Confirm that the original data has been restored.
SELECT 'enrollments' AS item,
       :b_enr AS before_test,
       COUNT(*) AS after_rollback,
       CASE WHEN COUNT(*) = :b_enr THEN 'PASS' ELSE 'FAIL' END AS result
FROM enrollments
UNION ALL
SELECT 'students',
       :b_stu,
       COUNT(*),
       CASE WHEN COUNT(*) = :b_stu THEN 'PASS' ELSE 'FAIL' END
FROM students
UNION ALL
SELECT 'course 115 max_students',
       :b_max115,
       MAX(max_students),
       CASE WHEN MAX(max_students) = :b_max115 THEN 'PASS' ELSE 'FAIL' END
FROM courses
WHERE course_id = 115
UNION ALL
SELECT 'audit rows',
       :b_aud,
       COUNT(*),
       CASE WHEN COUNT(*) = :b_aud THEN 'PASS' ELSE 'FAIL' END
FROM enrollment_audit;

-- Confirm that maintenance mode is off.
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Maintenance mode: ' ||
        CASE
            WHEN trg_support_pkg.is_maintenance_mode THEN 'ON'
            ELSE 'OFF'
        END
    );
END;
/

 --package : go_live_test
-- Author:UMUTONIWASE Sonia | Id:20251IMA013
-- =========================================================
-- PHASE 6: GO-LIVE TEST
-- Tests the triggers using direct SQL statements.
-- All test changes are rolled back at the end.
-- =========================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- Save the original database state before testing.
VARIABLE b_enr NUMBER
VARIABLE b_stu NUMBER
VARIABLE b_max115 NUMBER
VARIABLE b_aud NUMBER
VARIABLE b_audmax NUMBER

BEGIN
    SELECT COUNT(*) INTO :b_enr FROM enrollments;
    SELECT COUNT(*) INTO :b_stu FROM students;
    SELECT max_students INTO :b_max115
    FROM courses
    WHERE course_id = 115;
    SELECT COUNT(*) INTO :b_aud FROM enrollment_audit;
    SELECT NVL(MAX(audit_id), 0) INTO :b_audmax FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Before: enrollments = ' || :b_enr ||
        ', students = ' || :b_stu ||
        ', course 115 max_students = ' || :b_max115 ||
        ', audit rows = ' || :b_aud
    );
END;
/

DECLARE
    v_start       TIMESTAMP := SYSTIMESTAMP;
    v_rows        PLS_INTEGER;
    v_expected    PLS_INTEGER;
    v_count       PLS_INTEGER;
    v_new_stu     NUMBER;
    v_new_enr     NUMBER;
    v_g5_enr      NUMBER;
    v_scored      NUMBER;
    v_last_enr    NUMBER;
    v_before      PLS_INTEGER;
    v_after       PLS_INTEGER;
    v_first       students.first_name%TYPE;
    v_last        students.last_name%TYPE;
    v_email       students.email%TYPE;
    v_status      students.status%TYPE;
    v_date        enrollments.enrollment_date%TYPE;
    v_score       enrollments.score%TYPE;
    v_grade       enrollments.grade%TYPE;
    v_ins         PLS_INTEGER;
    v_upd         PLS_INTEGER;
    v_del         PLS_INTEGER;

    PROCEDURE result(
        p_id   IN VARCHAR2,
        p_ok   IN BOOLEAN,
        p_text IN VARCHAR2
    ) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            RPAD(p_id, 5) ||
            CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END ||
            ' | ' || p_text
        );
    END result;

    PROCEDURE expect_error(
        p_id      IN VARCHAR2,
        p_code    IN PLS_INTEGER,
        p_sqlcode IN NUMBER,
        p_sqlerrm IN VARCHAR2
    ) IS
    BEGIN
        IF p_sqlcode = p_code THEN
            result(p_id, TRUE, 'sqlcode ' || p_sqlcode || ' | ' || p_sqlerrm);
        ELSE
            result(p_id, FALSE, 'Expected ' || p_code || ', received ' ||
                   p_sqlcode || ' | ' || p_sqlerrm);
        END IF;
    END expect_error;

BEGIN
    SELECT MAX(enrollment_id)
    INTO v_last_enr
    FROM enrollments;

    -- G1: Recheck all existing grades using the score trigger.
    BEGIN
        SELECT COUNT(*)
        INTO v_expected
        FROM enrollments
        WHERE score IS NOT NULL;

        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;

        v_rows := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments e
        WHERE e.score IS NOT NULL
          AND NVL(e.grade, '-') <>
              CASE
                  WHEN e.score >= reg_constants_pkg.c_grade_a THEN 'A'
                  WHEN e.score >= reg_constants_pkg.c_grade_b THEN 'B'
                  WHEN e.score >= reg_constants_pkg.c_grade_c THEN 'C'
                  WHEN e.score >= reg_constants_pkg.c_grade_d THEN 'D'
                  ELSE 'F'
              END;

        result('g1', v_rows = v_expected AND v_count = 0,
               v_rows || ' rows updated, grade mismatches left: ' || v_count);
    EXCEPTION
        WHEN OTHERS THEN
            result('g1', FALSE, SQLERRM);
    END;

    -- G2: Student names and email are formatted automatically.
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1
        INTO v_new_stu
        FROM students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_stu, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
        INTO v_first, v_last, v_email, v_status
        FROM students
        WHERE student_id = v_new_stu;

        result('g2',
               v_first = 'Jane'
               AND v_last = 'Doe'
               AND v_email = 'jane.doe@email.com'
               AND v_status = reg_constants_pkg.c_student_active,
               'stored as ' || v_first || ' / ' || v_last || ' / ' ||
               v_email || ' / ' || v_status);
    EXCEPTION
        WHEN OTHERS THEN
            result('g2', FALSE, SQLERRM);
    END;

    -- G3: An invalid email address must be rejected.
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1
        INTO v_new_stu
        FROM students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_stu, 'John', 'Doe', 'jane.doe-at-email');

        result('g3', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g3', trg_support_pkg.c_err_invalid_student,
                         SQLCODE, SQLERRM);
    END;

    -- G4: An invalid student status must be rejected.
    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;

        result('g4', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g4', trg_support_pkg.c_err_invalid_student,
                         SQLCODE, SQLERRM);
    END;

    -- G5: Find a student who is not already enrolled in course 103.
    -- This avoids the duplicate student/course combination from the old test.
    BEGIN
        SELECT MIN(s.student_id)
        INTO v_new_stu
        FROM students s
        WHERE s.status = reg_constants_pkg.c_student_active
          AND NOT EXISTS (
              SELECT 1
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.course_id = 103
          );

        IF v_new_stu IS NULL THEN
            RAISE_APPLICATION_ERROR(-20991,
                'No active student is available for course 103');
        END IF;

        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, v_new_stu, 103);

        v_g5_enr := v_new_enr;

        SELECT enrollment_date, status
        INTO v_date, v_status
        FROM enrollments
        WHERE enrollment_id = v_g5_enr;

        result('g5',
               TRUNC(v_date) = TRUNC(SYSDATE)
               AND v_status = reg_constants_pkg.c_enrollment_active,
               'inserted with date ' || TO_CHAR(v_date, 'YYYY-MM-DD') ||
               ' and status ' || v_status);
    EXCEPTION
        WHEN OTHERS THEN
            result('g5', FALSE, SQLERRM);
    END;

    -- G6: A student with a low GPA cannot enter a 500-level course.
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, 1016, 110);

        result('g6', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g6', trg_support_pkg.c_err_gpa_too_low,
                         SQLCODE, SQLERRM);
    END;

    -- G7: Changing an active student to Suspended drops active enrollments.
    BEGIN
        SELECT COUNT(*)
        INTO v_before
        FROM enrollments
        WHERE student_id = 1049
          AND status = reg_constants_pkg.c_enrollment_active;

        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_after
        FROM enrollments
        WHERE student_id = 1049
          AND status = reg_constants_pkg.c_enrollment_active;

        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        result('g7',
               v_before > 0 AND v_after = 0 AND v_count >= v_before,
               v_before || ' active enrollment(s) before, ' ||
               v_after || ' active after, ' || v_count || ' dropped');
    EXCEPTION
        WHEN OTHERS THEN
            result('g7', FALSE, SQLERRM);
    END;

    -- G8: A suspended student cannot create a new enrollment.
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, 1049, 105);

        result('g8', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g8', trg_support_pkg.c_err_student_not_active,
                         SQLCODE, SQLERRM);
    END;

    -- G9: Set course 115 capacity to its current active enrollment count.
    -- The trigger should allow capacity equal to the active count.
    BEGIN
        SELECT COUNT(*)
        INTO v_count
        FROM enrollments
        WHERE course_id = 115
          AND status = reg_constants_pkg.c_enrollment_active;

        UPDATE courses
        SET max_students = v_count
        WHERE course_id = 115;

        result('g9',
               SQL%ROWCOUNT = 1,
               'allowed capacity equal to active enrollments: ' || v_count);
    EXCEPTION
        WHEN OTHERS THEN
            result('g9', FALSE, SQLERRM);
    END;

    -- G10: Find a student not already enrolled in course 115.
    -- Since capacity now equals the active count, this extra enrollment
    -- should be rejected by the statement-level capacity trigger.
    BEGIN
        SELECT MIN(s.student_id)
        INTO v_new_stu
        FROM students s
        WHERE s.status = reg_constants_pkg.c_student_active
          AND NOT EXISTS (
              SELECT 1
              FROM enrollments e
              WHERE e.student_id = s.student_id
                AND e.course_id = 115
          );

        IF v_new_stu IS NULL THEN
            RAISE_APPLICATION_ERROR(-20992,
                'No active student is available for course 115');
        END IF;

        SELECT COUNT(*)
        INTO v_before
        FROM enrollments
        WHERE student_id = v_new_stu
          AND course_id = 115;

        SELECT NVL(MAX(enrollment_id), 0) + 1
        INTO v_new_enr
        FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_new_enr, v_new_stu, 115);

        result('g10', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            SELECT COUNT(*)
            INTO v_after
            FROM enrollments
            WHERE student_id = v_new_stu
              AND course_id = 115;

            IF SQLCODE = trg_support_pkg.c_err_course_full
               AND v_after = v_before THEN
                result('g10', TRUE,
                       'sqlcode ' || SQLCODE || ' | ' || SQLERRM ||
                       ' | insert undone');
            ELSE
                result('g10', FALSE, SQLERRM);
            END IF;
    END;

    -- G11: Capacity below the active enrollment count must be rejected.
    BEGIN
        UPDATE courses
        SET max_students = 1
        WHERE course_id = 115;

        result('g11', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g11', trg_support_pkg.c_err_capacity_too_low,
                         SQLCODE, SQLERRM);
    END;

    -- G12: Score is rounded to the nearest 0.5 and grade is calculated.
    BEGIN
        IF v_g5_enr IS NULL THEN
            RAISE_APPLICATION_ERROR(-20993,
                'G5 did not create an enrollment, so G12 cannot run');
        END IF;

        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enr;

        SELECT score, grade
        INTO v_score, v_grade
        FROM enrollments
        WHERE enrollment_id = v_g5_enr;

        result('g12',
               v_score = 87.5 AND v_grade = 'B',
               'stored as ' || TO_CHAR(v_score, 'FM990.0') ||
               ', grade ' || v_grade);
    EXCEPTION
        WHEN OTHERS THEN
            result('g12', FALSE, SQLERRM);
    END;

    -- Select an existing scored enrollment for the invalid score and grade tests.
    SELECT MIN(enrollment_id)
    INTO v_scored
    FROM enrollments
    WHERE score IS NOT NULL
      AND enrollment_id <> NVL(v_g5_enr, -1);

    -- G13: A score above 100 must be rejected.
    BEGIN
        IF v_scored IS NULL THEN
            RAISE_APPLICATION_ERROR(-20994,
                'No scored enrollment is available for G13');
        END IF;

        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = v_scored;

        result('g13', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g13', trg_support_pkg.c_err_invalid_score,
                         SQLCODE, SQLERRM);
    END;

    -- G14: A grade cannot be changed without changing the score.
    BEGIN
        IF v_scored IS NULL THEN
            RAISE_APPLICATION_ERROR(-20995,
                'No scored enrollment is available for G14');
        END IF;

        UPDATE enrollments
        SET grade = CASE
                        WHEN NVL(grade, '-') = 'A' THEN 'B'
                        ELSE 'A'
                    END
        WHERE enrollment_id = v_scored;

        result('g14', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g14', trg_support_pkg.c_err_grade_change,
                         SQLCODE, SQLERRM);
    END;

    -- G15: A course with enrollments cannot be deleted.
    BEGIN
        DELETE FROM courses
        WHERE course_id = (SELECT MIN(course_id) FROM enrollments);

        result('g15', FALSE, 'No error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            expect_error('g15', trg_support_pkg.c_err_course_in_use,
                         SQLCODE, SQLERRM);
    END;

    -- G16: Maintenance mode must block enrollment changes.
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);

        BEGIN
            DELETE FROM enrollments
            WHERE enrollment_id = v_last_enr;

            result('g16', FALSE, 'No error was raised');
        EXCEPTION
            WHEN OTHERS THEN
                expect_error('g16', trg_support_pkg.c_err_maintenance_mode,
                             SQLCODE, SQLERRM);
        END;

        trg_support_pkg.set_maintenance_mode(FALSE);
    END;

    -- G17: Check audit records created during this test.
    -- Expected: one insert from G5 and updates from G1, G7, and G12.
    BEGIN
        SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
               COUNT(CASE WHEN action = 'U' THEN 1 END),
               COUNT(CASE WHEN action = 'D' THEN 1 END)
        INTO v_ins, v_upd, v_del
        FROM enrollment_audit
        WHERE audit_id > :b_audmax;

        result('g17',
               v_ins = 1 AND v_upd = v_expected + 2 AND v_del = 0,
               'I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
    EXCEPTION
        WHEN OTHERS THEN
            result('g17', FALSE, SQLERRM);
    END;

    -- Display the audit report before rolling back the test.
    report_pkg.audit_report(v_start);

END;
/

-- Undo all data changes made by the tests.
ROLLBACK;

-- G18: Confirm that the original data has been restored.
SELECT 'enrollments' AS item,
       :b_enr AS before_test,
       COUNT(*) AS after_rollback,
       CASE WHEN COUNT(*) = :b_enr THEN 'PASS' ELSE 'FAIL' END AS result
FROM enrollments
UNION ALL
SELECT 'students',
       :b_stu,
       COUNT(*),
       CASE WHEN COUNT(*) = :b_stu THEN 'PASS' ELSE 'FAIL' END
FROM students
UNION ALL
SELECT 'course 115 max_students',
       :b_max115,
       MAX(max_students),
       CASE WHEN MAX(max_students) = :b_max115 THEN 'PASS' ELSE 'FAIL' END
FROM courses
WHERE course_id = 115
UNION ALL
SELECT 'audit rows',
       :b_aud,
       COUNT(*),
       CASE WHEN COUNT(*) = :b_aud THEN 'PASS' ELSE 'FAIL' END
FROM enrollment_audit;

-- Confirm that maintenance mode is off.
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Maintenance mode: ' ||
        CASE
            WHEN trg_support_pkg.is_maintenance_mode THEN 'ON'
            ELSE 'OFF'
        END
    );
END;
/