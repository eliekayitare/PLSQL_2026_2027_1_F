-- =====================================================================
-- ASSIGNMENT 6 - DATABASE TRIGGERS
-- Phase 2: validation triggers (before row)
-- Student: Nyange Arnold | ID: 23094
-- File   : 03_validation_triggers.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 120

-- ============================================================
-- TRIGGER  : trg_students_validate
-- Table    : STUDENTS
-- Timing   : BEFORE | Level: ROW
-- Events   : INSERT OR UPDATE
-- Rules    : R1
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
begin
   :new.first_name := initcap(trim(:new.first_name));
   :new.last_name  := initcap(trim(:new.last_name));

   if :new.email is not null then
      :new.email := lower(trim(:new.email));

      if instr(:new.email, '@') = 0
         or instr(:new.email, '.', instr(:new.email, '@') + 1) = 0 then
         trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'email ' || :new.email || ' is not valid');
      end if;
   end if;

   if :new.status is null then
      :new.status := reg_constants_pkg.c_status_active;
   elsif :new.status not in ('Active', 'Inactive', 'Suspended', 'Graduated') then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_invalid_student,
         'status ' || :new.status
         || ' is not Active/Inactive/Suspended/Graduated');
   end if;
end;
/

-- ============================================================
-- TRIGGER  : trg_enrollments_before_insert
-- Table    : ENROLLMENTS
-- Timing   : BEFORE | Level: ROW
-- Events   : INSERT
-- Rules    : R2, R3, R11
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
   v_status students.status%type;
   v_gpa    students.gpa%type;
   v_code   courses.course_code%type;
   v_digits varchar2(10);
begin
   if :new.enrollment_date is null then
      :new.enrollment_date := sysdate;
   end if;

   if :new.status is null then
      :new.status := reg_constants_pkg.c_status_active;
   end if;

   -- Unknown students and courses are left to the foreign keys.
   select status, gpa
     into v_status, v_gpa
     from students
    where student_id = :new.student_id;

   if v_status <> reg_constants_pkg.c_status_active then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_student_not_active,
         'student ' || :new.student_id || ' is ' || v_status);
   end if;

   select course_code
     into v_code
     from courses
    where course_id = :new.course_id;

   v_digits := regexp_replace(v_code, '[^0-9]', '');

   if substr(v_digits, 1, 1) = reg_constants_pkg.c_level_500
      and (v_gpa is null or v_gpa < reg_constants_pkg.c_min_gpa_500) then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_gpa_too_low,
         'student ' || :new.student_id || ' GPA ' || v_gpa
         || ' is below '
         || to_char(reg_constants_pkg.c_min_gpa_500, 'FM0.0')
         || ' for ' || v_code);
   end if;
end;
/

-- ============================================================
-- TRIGGER  : trg_enrollments_score
-- Table    : ENROLLMENTS
-- Timing   : BEFORE | Level: ROW
-- Events   : INSERT OR UPDATE OF score, grade
-- Rules    : R5, R6
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
begin
   if updating and updating('GRADE') and not updating('SCORE') then
      trg_support_pkg.raise_error(
         trg_support_pkg.c_err_grade_change,
         'enrollment ' || :new.enrollment_id
         || ' changed grade without changing score');
   end if;

   if :new.score is not null then
      if :new.score < reg_constants_pkg.c_score_min
         or :new.score > reg_constants_pkg.c_score_max then
         trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_score,
            'score ' || :new.score || ' is outside '
            || reg_constants_pkg.c_score_min || '-'
            || reg_constants_pkg.c_score_max);
      end if;

      :new.score := reg_util_pkg.round_score(:new.score);
      :new.grade := reg_util_pkg.letter_grade(:new.score);
   else
      :new.grade := null;
   end if;
end;
/

-- ============================================================
-- TRIGGER  : trg_courses_protect
-- Table    : COURSES
-- Timing   : BEFORE | Level: ROW
-- Events   : DELETE OR UPDATE OF max_students
-- Rules    : R9
-- Author   : Nyange Arnold | ID: 23094
-- ============================================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
   v_active number;
begin
   if deleting then
      select count(*)
        into v_active
        from enrollments
       where course_id = :old.course_id;

      if v_active > 0 then
         trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_in_use,
            'course ' || :old.course_code || ' still has '
            || v_active || ' enrollment(s)');
      end if;
   elsif updating then
      select count(*)
        into v_active
        from enrollments
       where course_id = :new.course_id
         and status = reg_constants_pkg.c_status_active;

      if :new.max_students < v_active then
         trg_support_pkg.raise_error(
            trg_support_pkg.c_err_capacity_too_low,
            'course ' || :new.course_code || ' max '
            || :new.max_students || ' is below '
            || v_active || ' active enrollment(s)');
      end if;
   end if;
end;
/

prompt ===== PHASE 2: VALIDATION TRIGGERS =====
select trigger_name, table_name, trigger_type, triggering_event, status
from user_triggers
where trigger_name in (
   'TRG_STUDENTS_VALIDATE',
   'TRG_ENROLLMENTS_BEFORE_INSERT',
   'TRG_ENROLLMENTS_SCORE',
   'TRG_COURSES_PROTECT'
)
order by trigger_name;
