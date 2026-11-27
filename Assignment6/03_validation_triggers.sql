

-- ===========================================
-- Trigger : trg_students_validate
-- Purpose : Clean and validate student names, email and status
-- Table   : students
-- Timing  : before | Level: row
-- Events  : insert or update
-- Rules   : r1
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_students_validate
before insert or update on students 
for each row
begin
    :new.first_name := initcap(trim(:new.first_name));
    :new.last_name := initcap(trim(:new.last_name));
    :new.email := lower(trim(:new.email));


    if :new.status is null then
        :new.status := 'Active';
    end if;


    if :new.email is null or instr(:new.email, '@') = 0 or instr(:new.email, '.', instr(:new.email, '@')) = 0 then

        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'bad email: ' || :new.email);
    end if;

    if :new.status not in ('Active', 'Inactive' , 'Suspended' , 'Graduated' ) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'bad status: ' || :new.status);
    end if;

end;
/



-- ===========================================
-- Trigger : trg_enrollments_before_insert
-- Purpose : Default the date and status, then check the student is active and the gpa for 500-level courses
-- Table   : enrollments
-- Timing  : before | Level: row
-- Events  : insert
-- Rules   : r2, r3, r11
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_enrollments_before_insert
before insert on enrollments
for each row

declare 
    v_status students.status%type;
    v_gpa students.gpa%type;
    v_code courses.course_code%type;

begin
    if :new.enrollment_date is null then
        :new.enrollment_date := sysdate;
    end if;

    if :new.status is null then 
        :new.status := 'Active';
    end if;


    select status, gpa into v_status, v_gpa from students where student_id = :new.student_id;

    select course_code into v_code from courses where course_id = :new.course_id;


    if v_status <> 'Active' then 
        trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active, 'student' || :new.student_id);
    end if;

    if to_number(regexp_substr(v_code, '\d+')) >= 500 and v_gpa < reg_constants_pkg.c_min_gpa_500 then 
        trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, v_code || ' needs gpa ' || reg_constants_pkg.c_min_gpa_500 || ', student has ' || v_gpa);
    end if;
end;
/


-- ===========================================
-- Trigger : trg_enrollments_score
-- Purpose : Validate and round the score, derive the grade, and block a lone grade change
-- Table   : enrollments
-- Timing  : before | Level: row
-- Events  : insert or update of score, grade
-- Rules   : r5, r6
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_enrollments_score 
before insert or update of score, grade on enrollments 
for each row
begin
    if updating('grade') and not updating('score') then 
        trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change, 'enrollment ' || :new.enrollment_id);
    end if;

    if :new.score is not null and (:new.score < reg_constants_pkg.c_score_min or :new.score > reg_constants_pkg.c_score_max) then
        trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score, 'score ' || :new.score);
    end if;

    :new.score := reg_util_pkg.round_score(:new.score);
    :new.grade:= reg_util_pkg.letter_grade(:new.score);
end;
/





-- ===========================================
-- Trigger : trg_courses_protect
-- Purpose : Protect a course from being deleted or shrunk below its active enrollments
-- Table   : courses
-- Timing  : before | Level: row
-- Events  : delete or update of max_students
-- Rules   : r9
-- Author  : Hirwa Kayihura Kevin | ID: 29019
-- ===========================================
create or replace trigger trg_courses_protect
before delete or update of max_students on courses 
for each row 

declare 
    v_count number;
    v_active number;
begin
    if deleting then 
        select count(*) into v_count from enrollments where course_id = :old.course_id;

        if v_count > 0 then
            trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use, :old.course_code || ' has ' || v_count || ' enrollments');
        end if;

    elsif updating then 

        select count(*) into v_active from enrollments where course_id = :old.course_id and status = 'Active';
        if :new.max_students < v_active then 
            trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low, :old.course_code || ' has ' || v_active || ' active enrollments');
        end if;    
    end if;
end;
/