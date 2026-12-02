-- ==========================================================
-- PACKAGE: REGISTRAR_PKG
-- Purpose: Handles student enrollment, scores and GPA updates.
-- Public: Enrollment, score, GPA and session management procedures.
-- Private: Eligibility check, logging procedure and session variables.
-- Author: Nurssah Ufitinema | ID: 29584
-- ==========================================================
-----Phase 3: registrar_pkg, Private Routines, State and Initialization 
-- 3.1 package specification

create or replace package registrar_pkg as

-- enroll student using course id
procedure enroll_student(p_student_id in number, p_course_id in number, p_message out varchar2);

-- enroll student using course code
procedure enroll_student(p_student_id in number, p_course_code in varchar2, p_message out varchar2);

-- record student score
procedure record_score(p_enrollment_id in number, p_score in number, p_message out varchar2);

-- recalculate student gpa
procedure recalculate_gpa(p_student_id in number, p_old_gpa out number, p_new_gpa out number);

-- print current session summary
procedure print_session_summary;

-- reset session counters
procedure reset_session;

end;
/

-- ==========================================================
-- 3.2 and 3.3 package body
-- ==========================================================

create or replace package body registrar_pkg as

-- session variables
v_students_enrolled number := 0;
v_enrollments_rejected number := 0;
v_scores_saved number := 0;
v_scores_rejected number := 0;
v_gpas_updated number := 0;
v_session_start timestamp with time zone;
v_current_semester courses.semester%type;

-- check whether a student can enroll in a course
function can_enroll(p_student_id number, p_course_id number)
return varchar2 is
    v_status students.status%type;
    v_gpa students.gpa%type;
    v_course_code courses.course_code%type;
    v_count number;
begin
    -- check whether the student exists
    begin
        select status, gpa
        into v_status, v_gpa
        from students
        where student_id = p_student_id;
    exception
        when no_data_found then
            return 'STUDENT NOT FOUND';
    end;

    -- check whether the student is active
    if nvl(v_status, 'UNKNOWN') <> reg_constants_pkg.c_active_status then
        return 'STUDENT NOT ACTIVE';
    end if;

    -- check whether the course exists
    begin
        select course_code
        into v_course_code
        from courses
        where course_id = p_course_id;
    exception
        when no_data_found then
            return 'COURSE NOT FOUND';
    end;

    -- check whether the student is already enrolled
    select count(*)
    into v_count
    from enrollments
    where student_id = p_student_id
    and course_id = p_course_id;

    if v_count > 0 then
        return 'ALREADY ENROLLED';
    end if;

    -- check whether the course is full
    if reg_util_pkg.seats_left(p_course_id) <= 0 then
        return 'COURSE FULL';
    end if;

    -- check gpa for 500-level courses
    if to_number(substr(v_course_code, -3)) >= reg_constants_pkg.c_500_level
       and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 then
        return 'GPA TOO LOW';
    end if;

    return 'OK';
end;

-- insert an action into the registrar log
procedure log_action(
    p_action in varchar2,
    p_student_id in number,
    p_course_id in number,
    p_details in varchar2
) is
begin
    insert into registrar_log (log_id, action, student_id, course_id, details)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end;

-- enroll a student using course id
procedure enroll_student(
    p_student_id in number,
    p_course_id in number,
    p_message out varchar2
) is
    v_reason varchar2(50);
    v_student_name varchar2(100);
    v_course_code varchar2(20);
begin
    v_reason := can_enroll(p_student_id, p_course_id);

    if v_reason = 'OK' then
        select course_code
        into v_course_code
        from courses
        where course_id = p_course_id;

        insert into enrollments(enrollment_id, student_id, course_id, enrollment_date, status)
        values(enrollment_seq.nextval, p_student_id, p_course_id, sysdate, reg_constants_pkg.c_active_status);

        v_students_enrolled := v_students_enrolled + 1;
        v_student_name := reg_util_pkg.student_name(p_student_id);

        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code || ' (' || v_current_semester || ')';

        log_action('ENROLL', p_student_id, p_course_id, p_message);
    else
        v_enrollments_rejected := v_enrollments_rejected + 1;
        p_message := 'Rejected: ' || v_reason;

        log_action('ENROLL_REJECTED', p_student_id, p_course_id, p_message);
    end if;
end;

-- enroll a student using course code
procedure enroll_student(
    p_student_id in number,
    p_course_code in varchar2,
    p_message out varchar2
) is
    v_course_id courses.course_id%type;
begin
    begin
        select course_id
        into v_course_id
        from courses
        where upper(course_code) = upper(trim(p_course_code));
    exception
        when no_data_found then
            v_enrollments_rejected := v_enrollments_rejected + 1;
            p_message := 'Rejected: COURSE NOT FOUND';

            log_action('ENROLL_REJECTED', p_student_id, null, p_message);
            return;
    end;

    -- use the course id version
    enroll_student(p_student_id, v_course_id, p_message);
end enroll_student;

-- record a student's score
procedure record_score(
    p_enrollment_id in number,
    p_score in number,
    p_message out varchar2
) is
    v_student_id enrollments.student_id%type;
    v_course_id enrollments.course_id%type;
    v_rounded_score number;
    v_grade varchar2(2);
    v_old_score enrollments.score%type;
begin
    begin
        select student_id, course_id, score
        into v_student_id, v_course_id, v_old_score
        from enrollments
        where enrollment_id = p_enrollment_id;
    exception
        when no_data_found then
            v_scores_rejected := v_scores_rejected + 1;
            p_message := 'Rejected: ENROLLMENT NOT FOUND';

            log_action('SCORE_REJECTED', null, null, p_message);
            return;
    end;

    v_rounded_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_rounded_score);

    update enrollments
    set score = v_rounded_score, grade = v_grade
    where enrollment_id = p_enrollment_id;

    v_scores_saved := v_scores_saved + 1;
    p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';

    log_action(
        'SCORE',
        v_student_id,
        v_course_id,
        'Score changed from ' || nvl(to_char(v_old_score), 'NULL') ||
        ' to ' || v_rounded_score
    );

exception
    when others then
        v_scores_rejected := v_scores_rejected + 1;
        p_message := 'Rejected: ' || sqlerrm;

        log_action('SCORE_REJECTED', v_student_id, v_course_id, p_message);
end;

-- recalculate a student's gpa
procedure recalculate_gpa(
    p_student_id in number,
    p_old_gpa out number,
    p_new_gpa out number
) is
    v_graded_count number;
    v_average_score number;
begin
    select gpa
    into p_old_gpa
    from students
    where student_id = p_student_id;

    select count(score), avg(score)
    into v_graded_count, v_average_score
    from enrollments
    where student_id = p_student_id
    and score is not null;

    p_new_gpa := p_old_gpa;

    if v_graded_count > 0 then
        p_new_gpa := least(
            round(v_average_score / reg_constants_pkg.c_gpa_divisor, 2),
            reg_constants_pkg.c_max_gpa
        );

        if nvl(p_new_gpa, -1) <> nvl(p_old_gpa, -1) then
            update students
            set gpa = p_new_gpa
            where student_id = p_student_id;

            v_gpas_updated := v_gpas_updated + 1;

            log_action(
                'GPA_UPDATE',
                p_student_id,
                null,
                'GPA changed from ' || p_old_gpa || ' to ' || p_new_gpa
            );
        end if;
    end if;

end;

-- ==========================================================
-- 3.4 session counters and initialization
-- ==========================================================

-- print current session summary
procedure print_session_summary is
begin
    dbms_output.put_line('Session started: ' || to_char(v_session_start, 'DD-MON-YYYY HH24:MI:SS'));
    dbms_output.put_line('Students enrolled: ' || v_students_enrolled);
    dbms_output.put_line('Enrollments rejected: ' || v_enrollments_rejected);
    dbms_output.put_line('Scores saved: ' || v_scores_saved);
    dbms_output.put_line('Scores rejected: ' || v_scores_rejected);
    dbms_output.put_line('GPAs updated: ' || v_gpas_updated);
end;

-- reset session counters
procedure reset_session is
begin
    v_students_enrolled := 0;
    v_enrollments_rejected := 0;
    v_scores_saved := 0;
    v_scores_rejected := 0;
    v_gpas_updated := 0;

    dbms_output.put_line('Session counters reset.');
end;

-- package initialization section
begin
    v_session_start := systimestamp;

    select max(semester)
    into v_current_semester
    from courses;

    dbms_output.put_line('registrar_pkg loaded for ' || v_current_semester);

end;
/
----- this is the test for 3.4
begin
    registrar_pkg.print_session_summary;
end;
/

---- this test is for testing this for to reset sessions and session summary

begin
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
end;
/
-- ==========================================================
-- Test: Record Student Score
-- Purpose: Test saving and rounding a student's score.
-- ==========================================================
declare
    v_message varchar2(200);
begin
    registrar_pkg.record_score(161, 87.3, v_message);
    dbms_output.put_line(v_message);
end;
/


-- ==========================================================
-- Test: Recalculate Student GPA
-- Purpose: Check if the student's GPA is updated.
-- ==========================================================

declare
    v_old_gpa number;
    v_new_gpa number;
begin
    -- recalculate GPA for Jack Anderson
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);

    -- display old and new GPA
    dbms_output.put_line('Old GPA: ' || v_old_gpa);
    dbms_output.put_line('New GPA: ' || v_new_gpa);
end;
/


-- check Jack's updated GPA
SELECT student_id, first_name, last_name, gpa
FROM students
WHERE student_id = 1010;

-- check Jack's saved score and grade
SELECT enrollment_id, score, grade
FROM enrollments
WHERE enrollment_id = 161;