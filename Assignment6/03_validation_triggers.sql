-- ==========================================
-- trigger:trg_students_validate
-- table:students
-- timing: before | level: row
-- events:insert or update
-- rules:r1
-- Name:Musabwa Kagisha Jemuel
-- Id:20251SEN172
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
-- Name:Musabwa Kagisha Jemuel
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
-- Name:Musabwa Kagisha Jemuel | Id:20251SEN172
-- ==========================================
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
follows trg_enrollments_before_insert
begin
  -- r6: a grade can never be changed on its own, only through the score
  if updating('grade') and not updating('score')
     and nvl(:new.grade, '-') <> nvl(:old.grade, '-') then
    trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                'enrollment ' || :old.enrollment_id
                                || ': change the score, not the grade');
  end if;

  if :new.score is not null then
    -- r5: the score must be inside the allowed range
    if :new.score < reg_constants_pkg.c_score_min
       or :new.score > reg_constants_pkg.c_score_max then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                  'score ' || :new.score || ' is not between '
                                  || reg_constants_pkg.c_score_min || ' and '
                                  || reg_constants_pkg.c_score_max);
    end if;

    -- r5: round to the nearest 0.5
    :new.score := reg_util_pkg.round_score(:new.score);
  end if;

  -- r5: the grade is always derived from the score (null for a null score)
  if inserting or updating('score') or updating('grade') then
    :new.grade := reg_util_pkg.letter_grade(:new.score);
  end if;
end trg_enrollments_score;
/
show errors trigger trg_enrollments_score

-- ==========================================
-- trigger:trg_courses_protect
-- table:courses
-- timing:before | level: row
-- events:delete or update of max_students
-- rules:r9
-- Author :Musabwa Kagisha Jemuel| Id:20251SEN172
-- ==========================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
  v_count pls_integer;
begin
  if deleting then
    -- r9: a course that still has enrollments cannot be deleted. this gives a
    -- clear message instead of the foreign key error ora-02292.
    select count(*)
    into   v_count
    from   enrollments
    where  course_id = :old.course_id;

    if v_count > 0 then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                  :old.course_code || ' still has ' || v_count
                                  || ' enrollment(s)');
    end if;

  elsif updating then
    -- r9: max_students cannot be lower than the active enrollments
    select count(*)
    into   v_count
    from   enrollments
    where  course_id = :old.course_id
    and    status    = reg_constants_pkg.c_enroll_active;

    if :new.max_students < v_count then
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                  :old.course_code || ' has ' || v_count
                                  || ' active enrollment(s), new capacity is '
                                  || :new.max_students);
    end if;
  end if;
end trg_courses_protect;
/
show errors trigger trg_courses_protect
