-- trigger: trg_students_validate
-- table: students | timing: before | level: row
-- events: insert or update | rules: r1
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_students_validate
before insert or update on students
for each row
begin
    :new.first_name := initcap(trim(:new.first_name));
    :new.last_name := initcap(trim(:new.last_name));
    :new.email := lower(trim(:new.email));
    if :new.status is null then :new.status := 'Active'; end if;
    if :new.email is null or not regexp_like(:new.email, '^[^@ ]+@[^@ .]+(\.[^@ .]+)+$')
       or :new.status not in ('Active', 'Inactive', 'Suspended', 'Graduated') then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,
                                    'Check student email and status');
    end if;
end;
/

-- trigger: trg_enrollments_before_insert
-- table: enrollments | timing: before | level: row
-- events: insert | rules: r2, r3, r11
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row
declare
    v_status students.status%type;
    v_gpa students.gpa%type;
    v_code courses.course_code%type;
begin
    if :new.enrollment_date is null then :new.enrollment_date := sysdate; end if;
    if :new.status is null then :new.status := reg_constants_pkg.c_enrollment_active; end if;
    select status, gpa into v_status, v_gpa
    from students where student_id = :new.student_id;
    if v_status is null or v_status <> reg_constants_pkg.c_student_active then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
                                    'Student ' || :new.student_id);
    end if;
    select course_code into v_code from courses where course_id = :new.course_id;
    if regexp_substr(v_code, '[0-9]') = reg_constants_pkg.c_level_500
       and (v_gpa is null or v_gpa < reg_constants_pkg.c_min_level_500_gpa) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, v_code);
    end if;
exception
    when no_data_found then null; -- existing foreign keys reject invalid IDs
end;
/

-- trigger: trg_enrollments_score
-- table: enrollments | timing: before | level: row
-- events: insert or update of score, grade | rules: r5, r6
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_enrollments_score
before insert or update of score, grade on enrollments
for each row
begin
    if updating('GRADE') and not updating('SCORE') then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change,
                                    'Update score instead of grade');
    end if;
    if :new.score is not null then
        if :new.score < reg_constants_pkg.c_score_min
           or :new.score > reg_constants_pkg.c_score_max then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,
                                        'Score must be between 0 and 100');
        end if;
        :new.score := reg_util_pkg.round_score(:new.score);
        :new.grade := reg_util_pkg.letter_grade(:new.score);
    else
        :new.grade := null;
    end if;
end;
/

-- trigger: trg_courses_protect
-- table: courses | timing: before | level: row
-- events: delete or update of max_students | rules: r9
-- author: davy karl karuranga | id: 29197
create or replace trigger trg_courses_protect
before delete or update of max_students on courses
for each row
declare
    v_total number;
    v_active number;
begin
    if deleting then
        select count(*) into v_total from enrollments where course_id = :old.course_id;
        if v_total > 0 then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use,
                                        :old.course_code);
        end if;
    elsif updating then
        select count(*) into v_active from enrollments
        where course_id = :old.course_id
          and status = reg_constants_pkg.c_enrollment_active;
        if :new.max_students is null or :new.max_students < v_active then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low,
                                        :old.course_code || ' has ' || v_active || ' active enrollments');
        end if;
    end if;
end;
/
