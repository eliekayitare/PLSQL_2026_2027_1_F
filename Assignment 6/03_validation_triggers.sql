
-- ===========================================
-- Trigger : trg_students_validate
-- Purpose : Clean and validate student names, email and status
-- Target  : students
-- Timing  : before | Level: row
-- Rules   : r1
-- Author  :Umulisa Rugira Cynthia | id:29581
-- ===========================================

create or replace trigger trg_students_validate
before insert or update on students
for each row
begin

    -- remove unnecessary spaces and format names
    :new.first_name := initcap(trim(:new.first_name));
    :new.last_name := initcap(trim(:new.last_name));

    -- convert email to lowercase
    :new.email := lower(trim(:new.email));

    -- give active status if no status is provided
    if :new.status is null then
        :new.status := 'Active';
    end if;

    -- check email format
    if :new.email is null
       or instr(:new.email, '@') = 0
       or instr(:new.email, '.', instr(:new.email, '@') + 1) = 0
    then
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid email address'
        );
    end if;

    -- check student status
    if :new.status not in
       ('Active', 'Inactive', 'Suspended', 'Graduated')
    then
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_invalid_student,
            'Invalid student status'
        );
    end if;

end;
/

-- ===========================================
-- Trigger : trg_enrollments_before_insert
-- Purpose : Check the student before allowing enrollment using Insert On 
-- Table   : Enrollments
-- Timing  : before | Level: row
-- Rules   : R2, R3, R11
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ===========================================

create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row

declare
    v_status students.status%type;
    v_gpa students.gpa%type;
    v_course_code courses.course_code%type;

begin

    -- set default enrollment date
    if :new.enrollment_date is null then
        :new.enrollment_date := sysdate;
    end if;

    -- set default enrollment status
    if :new.status is null then
        :new.status := 'Active';
    end if;

    -- get student status and gpa
    select status, gpa
    into v_status, v_gpa
    from students
    where student_id = :new.student_id;

    -- get course code
    select course_code
    into v_course_code
    from courses
    where course_id = :new.course_id;

    -- student must be active
    if v_status <> 'Active' then

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_student_not_active,
            'Student cannot enroll'
        );

    end if;

    -- 500-level courses require gpa of at least 3.0
    if regexp_like(v_course_code, '5[0-9][0-9]$')
       and nvl(v_gpa, 0) < 3.0
    then

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_gpa_too_low,
            'GPA must be at least 3.0'
        );

    end if;

end;
/

-- ===========================================
-- Trigger : trg_enrollments_score
-- Purpose : Make sure scores and grades are always correct.
-- Table   : enrollments
-- Timing  : before | Level: row
-- Rules   : R5, R6
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ===========================================

create or replace trigger trg_enrollments_score
before insert or update of score, grade
on enrollments
for each row
begin

    -- grade cannot be changed without changing score
    if updating('GRADE')
       and not updating('SCORE')
    then
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_grade_change,
            'Change the score instead of the grade'
        );
    end if;
    -- check whether score is between 0 and 100
    if :new.score is not null then

        if :new.score < 0 or :new.score > 100 then
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_invalid_score,
                'Score must be between 0 and 100'
            );
        end if;
        -- round score to nearest 0.5
        :new.score :=
            reg_util_pkg.round_score(:new.score);
        -- automatically calculate the grade
        :new.grade :=
            reg_util_pkg.letter_grade(:new.score);
    else
        -- no score means no grade
        :new.grade := null;

    end if;
end;
/

-- ===========================================
-- Trigger : trg_courses_protect
-- Purpose : Protect a course that already have enrollments
-- Table   : courses
-- Timing  : before | Level: row
-- Rules   : R9
-- Author  : Umulisa Rugira Cynthia | id:29581
-- ===========================================

create or replace trigger trg_courses_protect
before delete or update of max_students
on courses
for each row

declare
    v_count number;

begin

    -- prevent deletion of a course with enrollments
    if deleting then

        select count(*)
        into v_count
        from enrollments
        where course_id = :old.course_id;

        if v_count > 0 then

            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_course_in_use,
                'Course has existing enrollments'
            );

        end if;

    end if;


    -- prevent capacity from going below active enrollments
    if updating('MAX_STUDENTS') then

        select count(*)
        into v_count
        from enrollments
        where course_id = :old.course_id
        and status = 'Active';

        if :new.max_students < v_count then
            trg_support_pkg.raise_error(
                trg_support_pkg.c_err_capacity_too_low,
                'Capacity is below active enrollments'
            );
        end if;
    end if;
end;
/

