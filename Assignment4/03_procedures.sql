-- ============================================================================
-- SCRIPT: 03_procedures.sql
-- PROJECT: The AUCA Registrar Module
-- AUTHOR: Cynthia Uwase | ID: 29582
-- PHASE: 2 - Core Procedures
-- ============================================================================

set serveroutput on;

-- ----------------------------------------------------------------------------
-- Task 2.1: pr_log_action
-- ----------------------------------------------------------------------------
create or replace procedure pr_log_action (
    p_action     in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,
    p_course_id  in registrar_log.course_id%type default null,
    p_details    in registrar_log.details%type default null
) is
/*
===============================================================================
PROCEDURE: pr_log_action
Purpose  : Inserts an audit event into REGISTRAR_LOG
Params   : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL
Rules    : R8, R9
Author   : Cynthia Uwase | ID: 29582
===============================================================================
*/
begin
    insert into registrar_log (
        log_id,
        action,
        student_id,
        course_id,
        details,
        logged_by,
        logged_at
    ) values (
        registrar_log_seq.nextval,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        user,
        sysdate
    );
end pr_log_action;
/

-- ----------------------------------------------------------------------------
-- Task 2.2: pr_round_score
-- ----------------------------------------------------------------------------
create or replace procedure pr_round_score (
    p_score in out number
) is
/*
===============================================================================
PROCEDURE: pr_round_score
Purpose  : Rounds a score value to the nearest 0.5
Params   : p_score IN OUT NUMBER
Rules    : R5, R9
Author   : Cynthia Uwase | ID: 29582
===============================================================================
*/
begin
    if p_score is not null then
        p_score := round(p_score * 2) / 2;
    end if;
end pr_round_score;
/
declare
  v_score number := 87.3;
begin
  pr_round_score(v_score);
  dbms_output.put_line('87.3 -> ' || v_score);
end;


-- ----------------------------------------------------------------------------
-- Task 2.3: pr_enroll_student
-- ----------------------------------------------------------------------------
create or replace procedure pr_enroll_student (
    p_student_id in  students.student_id%type,
    p_course_id  in  courses.course_id%type,
    p_message    out varchar2
) is
/*
===============================================================================
PROCEDURE: pr_enroll_student
Purpose  : Validates eligibility and enrolls a student in a course
Params   : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
Rules    : R1, R2, R3, R4, R8, R9
Author   : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_validation  varchar2(50);
    v_stud_name   varchar2(101);
    v_course_code courses.course_code%type;
begin
    v_validation := fn_can_enroll(p_student_id, p_course_id);

    if v_validation = 'Ok' then
        insert into enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            grade,
            score,
            status
        ) values (
            enrollment_seq.nextval,
            p_student_id,
            p_course_id,
            trunc(sysdate),
            null,
            null,
            'Active'
        );

        v_stud_name := fn_student_name(p_student_id);
        
        select course_code
        into v_course_code
        from courses
        where course_id = p_course_id;

        pr_log_action(
            p_action     => 'ENROLL',
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => 'Enrolled ' || v_stud_name || ' in ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_stud_name || ' in ' || v_course_code;
    else
        pr_log_action(
            p_action     => 'ENROLL_REJECTED',
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => v_validation
        );

        p_message := 'Rejected: ' || v_validation;
    end if;
end pr_enroll_student;
/

-- ----------------------------------------------------------------------------
-- Task 2.4: pr_record_score
-- ----------------------------------------------------------------------------
create or replace procedure pr_record_score (
    p_enrollment_id in  enrollments.enrollment_id%type,
    p_score         in  number,
    p_message       out varchar2
) is
/*
===============================================================================
PROCEDURE: pr_record_score
Purpose  : Validates, rounds, and saves score and letter grade
Params   : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
Rules    : R5, R6, R8, R9
Author   : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_rounded_score number;
    v_grade         varchar2(2);
    v_student_id    enrollments.student_id%type;
    v_course_id     enrollments.course_id%type;
    v_old_score     enrollments.score%type;
begin
    if p_score is null or p_score < 0 or p_score > 100 then
        begin
            select student_id, course_id
            into v_student_id, v_course_id
            from enrollments
            where enrollment_id = p_enrollment_id;
        exception
            when no_data_found then
                v_student_id := null;
                v_course_id  := null;
        end;

        pr_log_action(
            p_action     => 'SCORE_REJECTED',
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => 'Invalid score: ' || nvl(to_char(p_score), 'NULL') || ' (must be 0-100)'
        );

        p_message := 'Rejected, score unchanged';
        return;
    end if;

    v_rounded_score := p_score;
    pr_round_score(v_rounded_score);

    v_grade := fn_letter_grade(v_rounded_score);

    begin
        select student_id, course_id, score
        into v_student_id, v_course_id, v_old_score
        from enrollments
        where enrollment_id = p_enrollment_id;
    exception
        when no_data_found then
            pr_log_action(
                p_action     => 'SCORE_REJECTED',
                p_student_id => null,
                p_course_id  => null,
                p_details    => 'Enrollment ID not found: ' || p_enrollment_id
            );
            p_message := 'Rejected, enrollment not found';
            return;
    end;

    update enrollments
    set score = v_rounded_score,
        grade = v_grade
    where enrollment_id = p_enrollment_id;

    if sql%rowcount > 0 then
        pr_log_action(
            p_action     => 'SCORE',
            p_student_id => v_student_id,
            p_course_id  => v_course_id,
            p_details    => 'Score changed from ' || nvl(to_char(v_old_score), 'NULL') || 
                            ' to ' || to_char(v_rounded_score) || ' (' || v_grade || ')'
        );

        p_message := 'Score saved: ' || to_char(v_rounded_score) || ' (' || v_grade || ')';
    else
        p_message := 'Rejected, enrollment not found';
    end if;
end pr_record_score;
/

-- ----------------------------------------------------------------------------
-- Task 2.5: pr_recalculate_gpa
-- ----------------------------------------------------------------------------
create or replace procedure pr_recalculate_gpa (
    p_student_id in  students.student_id%type,
    p_old_gpa    out students.gpa%type,
    p_new_gpa    out students.gpa%type
) is
/*
===============================================================================
PROCEDURE: pr_recalculate_gpa
Purpose  : Recomputes and updates student cumulative GPA using Rule R7
Params   : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
Rules    : R7, R8, R9
Author   : Cynthia Uwase | ID: 29582
===============================================================================
*/
    v_avg_score number;
    v_calc_gpa  number(3, 2);
begin
    select gpa
    into p_old_gpa
    from students
    where student_id = p_student_id;

    v_avg_score := fn_student_average(p_student_id);

    if v_avg_score is not null then
        v_calc_gpa := least(round(v_avg_score / 25, 2), 4.00);
        p_new_gpa  := v_calc_gpa;

        if p_old_gpa is null or p_new_gpa != p_old_gpa then
            update students
            set gpa = p_new_gpa
            where student_id = p_student_id;

            pr_log_action(
                p_action     => 'GPA_UPDATE',
                p_student_id => p_student_id,
                p_course_id  => null,
                p_details    => 'GPA changed from ' || nvl(to_char(p_old_gpa, 'FM990.00'), 'NULL') || 
                                ' to ' || to_char(p_new_gpa, 'FM990.00')
            );
        end if;
    else
        p_new_gpa := p_old_gpa;
    end if;
exception
    when no_data_found then
        p_old_gpa := null;
        p_new_gpa := null;
end pr_recalculate_gpa;
/

-- ----------------------------------------------------------------------------
-- Test Block: Task 2.2 pr_round_score Demonstration (87.3 -> 87.5)
-- ----------------------------------------------------------------------------
declare
    v_test_val number := 87.3;
begin
    dbms_output.put_line('Value before pr_round_score: ' || v_test_val);
    pr_round_score(v_test_val);
    dbms_output.put_line('Value after pr_round_score : ' || v_test_val);
end;
/




create or replace procedure pr_log_action (
    p_action     in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,
    p_course_id  in registrar_log.course_id%type default null,
    p_details    in registrar_log.details%type default null
) is
begin
    insert into registrar_log (
        log_id,
        action,
        student_id,
        course_id,
        details,
        logged_by,
        logged_at
    ) values (
        registrar_log_seq.nextval,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        user,
        sysdate
    );
end pr_log_action;
/
show errors procedure pr_log_action;