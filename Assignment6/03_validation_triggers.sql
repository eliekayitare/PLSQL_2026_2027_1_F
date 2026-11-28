-- Run after 02_trg_support_pkg.sql
set serveroutput on size unlimited

-- ===========================================
-- TRIGGER : trg_students_validate
-- Table   : STUDENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE
-- Rules   : R1
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students
for each row
declare
  v_at pls_integer;
begin
  -- clean the values by assigning to :new (R1)
  :new.first_name := initcap(trim(:new.first_name));
  :new.last_name  := initcap(trim(:new.last_name));
  :new.email      := lower(trim(:new.email));

  -- a missing status becomes Active
  if :new.status is null then
    :new.status := reg_constants_pkg.c_student_active;
  end if;

  -- the e-mail is checked on insert, or when the e-mail column is changed, so other updates
  -- (for example a GPA recalculation) are not blocked by old data
  if (inserting or updating('EMAIL')) and :new.email is not null then
    v_at := instr(:new.email, '@');
    -- needs a character before the @ and a . after it with at least one character in between
    if v_at < 2 or instr(:new.email, '.', v_at) <= v_at + 1 then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'invalid e-mail ' || :new.email);
    end if;
  end if;

  -- the status is checked on insert, or when the status column is changed
  if (inserting or updating('STATUS'))
     and :new.status not in ('Active', 'Inactive', 'Suspended', 'Graduated') then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'invalid status ' || :new.status);
  end if;
end trg_students_validate;
/
-- Used a before row trigger so the values can be fixed by assigning to :new before they are stored. The e-mail and status are only checked when they are inserted or changed, so unrelated updates of an old row never fail because of old data. A missing e-mail is left empty and not rejected.

-- ===========================================
-- TRIGGER : trg_enrollments_before_insert
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R2, R3, R11
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
  v_status students.status%type;
  v_gpa    students.gpa%type;
  v_code   courses.course_code%type;
begin
  -- R2: default date and status
  :new.enrollment_date := nvl(:new.enrollment_date, sysdate);
  :new.status := nvl(:new.status, reg_constants_pkg.c_enrollment_active);

  -- look up the student and the course; if one does not exist the foreign key rejects the row afterwards
  begin
    select status, gpa into v_status, v_gpa from students where student_id = :new.student_id;
  exception
    when no_data_found then
      return;
  end;
  begin
    select course_code into v_code from courses where course_id = :new.course_id;
  exception
    when no_data_found then
      return;
  end;

  -- R3: only Active students
  if nvl(v_status, 'x') <> reg_constants_pkg.c_student_active then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
      'student ' || :new.student_id || ' is ' || nvl(v_status, 'unknown'));
  end if;

  -- R11: 500-level courses need the minimum GPA
  if regexp_substr(v_code, '[0-9]') = reg_constants_pkg.c_advanced_digit
     and nvl(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
      v_code || ' needs a GPA of ' || reg_constants_pkg.c_gpa_min_500 || ', student ' ||
      :new.student_id || ' has ' || nvl(to_char(v_gpa), 'none'));
  end if;
end trg_enrollments_before_insert;
/
-- Reads the student and the course (other tables, so no mutating error). If the student or course does not exist the trigger just returns, so the foreign key gives the normal error instead of a confusing no data found.

-- ===========================================
-- TRIGGER : trg_enrollments_score
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT OR UPDATE OF score, grade
-- Rules   : R5, R6
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
follows trg_enrollments_before_insert
begin
  -- R6: the grade can only change together with the score
  if updating('GRADE') and not updating('SCORE') then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
      'enrollment ' || :old.enrollment_id || ': change the score, not the grade');
  end if;

  -- R5: score range
  if :new.score is not null
     and (:new.score < reg_constants_pkg.c_score_min or :new.score > reg_constants_pkg.c_score_max) then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
      'score ' || :new.score || ' must be between ' || reg_constants_pkg.c_score_min ||
      ' and ' || reg_constants_pkg.c_score_max);
  end if;

  -- round the score and always derive the grade from it (NULL score gives a NULL grade)
  :new.score := reg_util_pkg.round_score(:new.score);
  :new.grade := reg_util_pkg.letter_grade(:new.score);
end trg_enrollments_score;
/
-- The updating('GRADE') and updating('SCORE') predicates tell which columns were in the update statement. The grade is then always replaced by the one worked out from the score, so a wrong stored grade is fixed whenever the score is touched. The follows clause makes this trigger fire after trg_enrollments_before_insert on an insert.

-- ===========================================
-- TRIGGER : trg_courses_protect
-- Table   : COURSES
-- Timing  : BEFORE | Level: ROW
-- Events  : DELETE OR UPDATE OF max_students
-- Rules   : R9
-- Author  : Guy Nkubana | ID: 29056
-- ===========================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
  v_count number;
begin
  if deleting then
    -- a course with any enrollment cannot be deleted (clear message instead of ORA-02292)
    select count(*) into v_count from enrollments where course_id = :old.course_id;
    if v_count > 0 then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
        :old.course_code || ' still has ' || v_count || ' enrollment(s)');
    end if;
  elsif updating then
    -- the new capacity cannot be lower than the current Active enrollments
    select count(*) into v_count
    from enrollments
    where course_id = :new.course_id and status = reg_constants_pkg.c_enrollment_active;
    if :new.max_students < v_count then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
        :new.course_code || ' has ' || v_count || ' Active enrollment(s), cannot set ' ||
        :new.max_students || ' seats');
    end if;
  end if;
end trg_courses_protect;
/
-- The deleting and updating predicates let one trigger handle both events. It reads ENROLLMENTS, a different table from the one it is defined on, so there is no mutating-table problem.

-- check that the four triggers compiled and are enabled
select trigger_name, table_name, status
from user_triggers
where trigger_name in ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT')
order by trigger_name;
