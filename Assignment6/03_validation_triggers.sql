-- =====================================================================
-- 03_validation_triggers.sql  --  PHASE 2: row-level validation (BEFORE)
-- Run order: after 02 (uses trg_support_pkg, reg_util_pkg and
--            reg_constants_pkg). No trigger commits or rolls back.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Purpose : stores names trimmed and in proper case and the e-mail in
--           lower case, gives a missing status the value 'Active', and
--           rejects an invalid e-mail or status (-20101)
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
begin
    -- clean the values by assigning to :NEW (allowed in a BEFORE row trigger)
    :new.first_name := initcap(trim(:new.first_name));
    :new.last_name  := initcap(trim(:new.last_name));
    :new.email      := lower(trim(:new.email));

    if :new.status is null then
        :new.status := reg_constants_pkg.c_student_active;
    end if;

    if not trg_support_pkg.is_valid_email(:new.email) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'e-mail "' || :new.email || '" must contain @ and a . after it');
    end if;

    if not trg_support_pkg.is_valid_status(:new.status) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
            'status "' || :new.status || '" must be Active, Inactive, Suspended or Graduated');
    end if;
end trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Purpose : fills in a missing date and status (R2), then rejects the
--           insert if the student is not Active (-20102) or if the course
--           is 500-level and the GPA is below 3.0 (-20109). It reads
--           STUDENTS and COURSES only, never ENROLLMENTS (no ORA-04091).
--           Unknown students and courses are left to the foreign keys.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
    v_status students.status%type;
    v_gpa    students.gpa%type;
    v_code   courses.course_code%type;
    v_level  number;
begin
    -- R2: defaults
    if :new.enrollment_date is null then
        :new.enrollment_date := trunc(sysdate);
    end if;
    if :new.status is null then
        :new.status := reg_constants_pkg.c_enrollment_active;
    end if;

    -- the student; if he does not exist the foreign key rejects the row
    begin
        select status, gpa into v_status, v_gpa
        from students
        where student_id = :new.student_id;
    exception
        when no_data_found then
            return;
    end;

    -- R3: only Active students
    if nvl(v_status, '-') <> reg_constants_pkg.c_student_active then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
            'student ' || :new.student_id || ' has status ' || nvl(v_status, 'NULL'));
    end if;

    -- the course; if it does not exist the foreign key rejects the row
    begin
        select course_code into v_code
        from courses
        where course_id = :new.course_id;
    exception
        when no_data_found then
            return;
    end;

    -- R11: course level = number in the code cut to hundreds (CS501 -> 500)
    v_level := trunc(to_number(regexp_substr(v_code, '[0-9]+')), -2);

    if v_level = reg_constants_pkg.c_advanced_level
       and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
            'student ' || :new.student_id || ' has GPA ' || to_char(nvl(v_gpa, 0), 'FM0.00')
            || ', ' || v_code || ' needs ' || to_char(reg_constants_pkg.c_min_gpa_advanced, 'FM0.00'));
    end if;
end trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Purpose : rejects a grade change without a score change (-20105) and
--           a score outside 0-100 (-20104); otherwise rounds the score
--           and derives the grade from it, so the grade is always right
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
begin
    -- R6: the grade may only change through the score
    if updating('GRADE') and not updating('SCORE') then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
            'enrollment ' || :old.enrollment_id || ': change the score, not the grade');
    end if;

    if inserting or updating('SCORE') then
        -- R5: range
        if :new.score < reg_constants_pkg.c_score_min
           or :new.score > reg_constants_pkg.c_score_max then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                'score ' || :new.score || ' is outside '
                || reg_constants_pkg.c_score_min || '-' || reg_constants_pkg.c_score_max);
        end if;

        -- R5: round, then derive the grade (NULL score -> NULL grade)
        :new.score := reg_util_pkg.round_score(:new.score);
        :new.grade := reg_util_pkg.letter_grade(:new.score);
    end if;
end trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Purpose : rejects deleting a course that still has enrollments
--           (-20106, instead of the foreign-key error ORA-02292) and a
--           max_students below the current Active enrollments (-20107).
--           It reads ENROLLMENTS, not COURSES, so there is no ORA-04091.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
    v_count number;
begin
    if deleting then
        select count(*) into v_count
        from enrollments
        where course_id = :old.course_id;

        if v_count > 0 then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                :old.course_code || ' still has ' || v_count || ' enrollment(s)');
        end if;

    elsif updating('MAX_STUDENTS') then
        select count(*) into v_count
        from enrollments
        where course_id = :new.course_id
          and status    = reg_constants_pkg.c_enrollment_active;

        if :new.max_students < v_count then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                :new.course_code || ' has ' || v_count || ' Active enrollments, max_students cannot be '
                || :new.max_students);
        end if;
    end if;
end trg_courses_protect;
/

-- ===========================================
-- CHECK: the four triggers compiled and are enabled
-- ===========================================
column trigger_name     format a30
column table_name       format a12
column trigger_type     format a16
column triggering_event format a28
select t.trigger_name, t.table_name, t.trigger_type, t.triggering_event,
       t.status, o.status as compiled
from user_triggers t
join user_objects  o on o.object_name = t.trigger_name and o.object_type = 'TRIGGER'
where t.trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                         'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
order by t.table_name, t.trigger_name;
clear columns
