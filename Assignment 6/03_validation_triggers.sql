-- INSY 8311 Database Development with PL/SQL
-- Assignment 6 (Project): Guarding the Registrar Data - Triggers
-- Phase 2: row-level validation triggers (BEFORE)
-- Lorie Altessa UGANJE - 28820
--
-- every error goes through trg_support_pkg.raise_error with a c_err_ constant;
-- no row trigger queries or changes its own table (no ora-04091).

set serveroutput on

-- ===========================================
-- TRIGGER : trg_students_validate
-- Purpose : stores names trimmed and in proper case and the e-mail in lower
--           case; checks the e-mail ('@' and a '.' after it) and the status;
--           a missing status becomes 'Active'
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
declare
    v_at pls_integer;
begin
    -- clean the values
    :new.first_name := initcap(trim(:new.first_name));
    :new.last_name  := initcap(trim(:new.last_name));
    :new.email      := lower(trim(:new.email));
    :new.status     := nvl(trim(:new.status), reg_constants_pkg.c_status_active);

    -- e-mail: an '@' and at least one '.' somewhere after it
    if :new.email is not null then
        v_at := instr(:new.email, '@');

        if v_at = 0 or instr(:new.email, '.', v_at + 1) = 0 then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                        'e-mail ''' || :new.email || ''' must contain @ and a . after it');
        end if;
    end if;

    -- status: one of the four allowed values
    if :new.status not in (reg_constants_pkg.c_status_active,
                           trg_support_pkg.c_status_inactive,
                           trg_support_pkg.c_status_suspended,
                           trg_support_pkg.c_status_graduated) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'status ''' || :new.status || ''' is not allowed');
    end if;
end trg_students_validate;
/

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Purpose : fills a missing enrollment date / status, then only lets Active
--           students enroll and checks the gpa for 500-level courses
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- it reads STUDENTS and COURSES, never ENROLLMENTS, so there is no mutating-table
-- problem. unknown students / courses are left to the foreign keys.
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
    v_status      students.status%type;
    v_gpa         students.gpa%type;
    v_course_code courses.course_code%type;
begin
    -- r2: defaults when not supplied
    :new.enrollment_date := nvl(:new.enrollment_date, trunc(sysdate));
    :new.status          := nvl(:new.status, reg_constants_pkg.c_status_active);

    begin
        select status, gpa into v_status, v_gpa
        from   students
        where  student_id = :new.student_id;
    exception
        when no_data_found then
            return;   -- the foreign key reports the unknown student
    end;

    -- r3
    if nvl(v_status, '-') <> reg_constants_pkg.c_status_active then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'student ' || :new.student_id || ' is ' || nvl(v_status, 'without status'));
    end if;

    begin
        select course_code into v_course_code
        from   courses
        where  course_id = :new.course_id;
    exception
        when no_data_found then
            return;   -- the foreign key reports the unknown course
    end;

    -- r11: hundreds digit of the course code gives the level (cs501 -> '5')
    if substr(v_course_code, -3, 1) = reg_constants_pkg.c_restricted_level
       and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500_level then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                    'student ' || :new.student_id || ' has gpa ' || nvl(to_char(v_gpa, 'fm0.00'), 'none')
                                    || ', ' || v_course_code || ' needs '
                                    || to_char(reg_constants_pkg.c_min_gpa_500_level, 'fm0.0'));
    end if;
end trg_enrollments_before_insert;
/

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Purpose : the grade can only change through the score; checks the score
--           range, rounds it to 0.5 and always derives the grade from it
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- follows trg_enrollments_before_insert so that on an insert the defaults and
-- student checks always run first.
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
follows trg_enrollments_before_insert
begin
    -- r6: an update that sets the grade but not the score
    if updating('GRADE') and not updating('SCORE') then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'enrollment ' || :old.enrollment_id || ' grade '
                                    || nvl(:old.grade, 'NULL') || ' -> ' || nvl(:new.grade, 'NULL')
                                    || ' without a score change');
    end if;

    -- r5: range
    if :new.score is not null
       and (:new.score < reg_constants_pkg.c_score_min or :new.score > reg_constants_pkg.c_score_max) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                    'score ' || :new.score || ' is outside '
                                    || reg_constants_pkg.c_score_min || '-' || reg_constants_pkg.c_score_max);
    end if;

    -- r5: rounding and the grade (null score -> null grade)
    :new.score := reg_util_pkg.round_score(:new.score);
    :new.grade := reg_util_pkg.letter_grade(:new.score);
end trg_enrollments_score;
/

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Purpose : a course with enrollments cannot be deleted, and max_students
--           cannot go below the current number of Active enrollments
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
-- it reads ENROLLMENTS, not COURSES, so it is allowed at row level. on a delete
-- it fires before the foreign key check, so the user gets -20106 instead of ora-02292.
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
    v_count number;
begin
    if deleting then
        select count(*) into v_count
        from   enrollments
        where  course_id = :old.course_id;

        if v_count > 0 then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :old.course_code || ' still has ' || v_count || ' enrollment(s)');
        end if;
    elsif updating then
        select count(*) into v_count
        from   enrollments
        where  course_id = :new.course_id
        and    status    = reg_constants_pkg.c_status_active;

        if :new.max_students < v_count then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :new.course_code || ' has ' || v_count || ' active enrollments, max_students '
                                        || :new.max_students || ' is too low');
        end if;
    end if;
end trg_courses_protect;
/

-- check: the four triggers compiled and are enabled
select trigger_name, table_name, trigger_type, triggering_event, status
from   user_triggers
where  trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                        'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
order by table_name, trigger_name;

select object_name, status
from   user_objects
where  object_type = 'TRIGGER'
and    object_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                       'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
order by object_name;
