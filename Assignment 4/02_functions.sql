
-- ===========================================
-- function: fn_letter_grade
-- purpose : converts a numeric score to a letter grade
-- params  : p_score in number
-- returns : varchar2 (from A to F), or null when p_score is null
-- rules   : r6
-- author  : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace function fn_letter_grade(p_score number) return varchar2 is
    v_grade varchar2(10);

    begin
        case
            when p_score >= 90 then
                v_grade:='A';
            when p_score >= 80 and p_score < 90 then
                v_grade:='B';
            when p_score >= 70 and p_score < 80 then
                v_grade:='C';
            when p_score >= 60 and p_score < 70 then
                v_grade:='D';
            when p_score < 60 then
                v_grade:='F';
            when p_score is null then
                v_grade:= null;
        end case;

        return v_grade;
    end;
    /


-- ===========================================
-- function: fn_student_name
-- purpose : returns a student's full name, or 'Unknown student' if the id does not exist
-- params  : p_student_id in students.student_id%type
-- returns : varchar2 (first and last name concatenated)
-- rules   : none
-- author  : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace function fn_student_name(p_student_id in students.student_id%type) return varchar2 is
    v_first_name students.first_name%type;
    v_last_name  students.last_name%type;
    begin
        select first_name,last_name into v_first_name,v_last_name from students where student_id = p_student_id;

        return v_first_name || ' ' || v_last_name;
    exception
        when no_data_found then
            return 'Unknown student';
    end;
    /


-- ===========================================
-- function: fn_seats_left
-- purpose : returns the number of seats remaining in a course
-- params  : p_course_id in courses.course_id%type
-- returns : number (max_students minus active enrollments), or null if course not found
-- rules   : r3
-- author  : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%type) return number is
    max_stu    courses.max_students%type;
    active_stu number;

    begin
        select max_students into   max_stu from courses where  course_id = p_course_id;
        select count(*) into   active_stu from   enrollments where  course_id = p_course_id and status    = 'Active';

        return max_stu - active_stu;
        exception
            when no_data_found then
                return null;
    end;
    /


-- ===========================================
-- function: fn_student_average
-- purpose : returns the average of a student's graded scores, rounded to 2 decimals
-- params  : p_student_id in students.student_id%type
-- returns : number (2 decimals), or null if the student has no graded scores
-- rules   : r7
-- author  : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace function fn_student_average(p_student_id in students.student_id%type) return number is
    v_avg number;
    begin
        select round(avg(score),2) into v_avg from enrollments where student_id = p_student_id;

        return v_avg;
    end;
    /
-- ===========================================
-- function: fn_can_enroll
-- purpose : checks whether a student may enroll in a course
-- params  : p_student_id in students.student_id%type
--           p_course_id  in courses.course_id%type
-- returns : varchar2 'OK', or the first rule that fails, in this order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- rules   : r1, r2, r3 (through fn_seats_left), r4
-- author  : HIRWA KAYIHURA Kevin | id: 29019
-- ===========================================
create or replace function fn_can_enroll (
    p_student_id in students.student_id%type,
    p_course_id  in courses.course_id%type
) return varchar2
is
    v_status      students.status%type;
    v_gpa         students.gpa%type;
    v_course_code courses.course_code%type;
    v_count       number;
begin
    begin
        select status, gpa
        into   v_status, v_gpa
        from   students
        where  student_id = p_student_id;
    exception
        when no_data_found then
            return 'STUDENT NOT FOUND';
    end;

    if v_status is null or v_status <> 'Active' then
        return 'STUDENT NOT ACTIVE';
    end if;

    begin
        select course_code
        into   v_course_code
        from   courses
        where  course_id = p_course_id;
    exception
        when no_data_found then
            return 'COURSE NOT FOUND';
    end;

    -- r2: the missing count
    select count(*)
    into   v_count
    from   enrollments
    where  student_id = p_student_id
    and    course_id  = p_course_id;

    if v_count > 0 then
        return 'ALREADY ENROLLED';
    end if;

    if fn_seats_left(p_course_id) <= 0 then
        return 'COURSE FULL';
    end if;

    if substr(v_course_code, -3, 1) = '5' and nvl(v_gpa, 0) < 3.0 then
        return 'GPA TOO LOW';
    end if;

    return 'OK';
end;
/

select enrollments.enrollment_id, enrollments.student_id,
        fn_student_name(enrollments.student_id) as student_name, courses.course_code, enrollments.score,
        fn_letter_grade(enrollments.score) as letter_grade, fn_seats_left(enrollments.course_id) as seats_left,
        fn_student_average(enrollments.student_id) as student_average, fn_can_enroll(enrollments.student_id,110) as can_enroll
        from enrollments join courses on courses.course_id = enrollments.course_id where enrollments.student_id between 1001 and 1010
            order by enrollments.student_id, courses.course_code;
