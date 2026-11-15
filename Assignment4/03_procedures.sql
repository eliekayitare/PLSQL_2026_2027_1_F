-- ===========================================
-- PHASE 2: Core procedures
-- Script  : 03_procedures.sql
-- Order   : pr_log_action and pr_round_score first, because the others call them
-- R9      : none of these procedures COMMITs or ROLLBACKs
-- ===========================================

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG (the only way the module logs)
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Returns : nothing (the user and the time come from the column defaults
--           USER and SYSDATE)
-- Rules   : R8, R9
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================

create or replace procedure pr_log_action (
    p_action in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,
    p_course_id in registrar_log.course_id%type  default null,
    p_details in registrar_log.details%type default null
) is
begin
    insert into registrar_log (log_id, action, student_id, course_id, details) 
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER (the value in, the rounded value out)
-- Returns : nothing (the result comes back in p_score)
-- Rules   : R5, R9
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================


create or replace procedure pr_round_score (p_score in out number) is
begin 
    p_score := round(p_score * 2) /2;
end pr_round_score;
/


-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course when fn_can_enroll says 'OK';
--           otherwise inserts nothing and logs the rejection
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
-- Returns : nothing; p_message = 'Enrolled: [name] in [code]' or
--           'Rejected: [reason]'
-- Rules   : R1, R2, R3, R4, R8, R9
-- Author  : Mpano Bnjamin | ID: 20251SEN283
-- ===========================================


create or replace procedure pr_enroll_student (
    p_student_id in students.student_id%type,
    p_course_id in courses.course_id%type,
    p_message out varchar2
) is
    v_result  varchar2(50);
    v_code courses.course_code%type;
begin

    v_result := fn_can_enroll(p_student_id, p_course_id);

    if v_result = 'OK' then
        insert into enrollments
            (enrollment_id, student_id, course_id, enrollment_date, status)
        values
            (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');
        
        select course_code
        into v_code
        from courses
        where course_id = p_course_id;
        
        pr_log_action ('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
        p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
        
    else
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
        p_message := 'Rejected: ' || v_result;
    end if;

end pr_enroll_student;
/



-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : stores a score and its letter grade for one enrollment
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  NUMBER
--           p_message       OUT VARCHAR2
-- Returns : nothing; p_message = 'Score saved: 87.5 (B)' or 'Rejected: ...'
-- Rules   : R5, R6, R8, R9
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================


create or replace procedure pr_record_score (
    p_enrollment_id in enrollments.enrollment_id%type,
    p_score in number,
    p_message out varchar2
) is 
    c_min_score constant number := 0;
    c_max_score constant number := 100;

    v_student_id enrollments.STUDENT_ID%TYPE;
    v_course_id enrollments.COURSE_ID%TYPE;
    v_old_score enrollments.SCORE%TYPE;
    v_score number;
    v_grade enrollments.GRADE%TYPE;
begin
    -- look the row up only to fill the log; if it is missing the variables
    -- stay NULL and the UPDATE below (SQL%ROWCOUNT) detects the problem
    begin
        select student_id, course_id, score
        into v_student_id, v_course_id, v_old_score
        from ENROLLMENTS
        where enrollment_id = p_enrollment_id;
    exception
        when no_data_found then
            null;
    end;

    if p_score is null or p_score < c_min_score or p_score > c_max_score then
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id, 'Enrollment' || p_enrollment_id || ':score' || nvl(to_char(p_score), 'NULL') || ' is outside ' || c_min_score || ' to ' || c_max_score);

        p_message := 'Rejected: score must be between ' || c_min_score || ' and ' || c_max_score;

        else
            v_score := p_score;
            pr_round_score(v_score);
            v_grade := FN_LETTER_GRADE(v_score);

            update enrollments
            set score = v_score,
                grade = v_grade
            where enrollment_id = p_enrollment_id;

            if sql%ROWCOUNT = 0 then 
                pr_log_action('SCORE_REJECTED', null, null, 'Enrollment ' || p_enrollment_id || 'not found');
                p_message := 'Rejected: enrollment not found';
            else
                pr_log_action ('SCORE', v_student_id, v_course_id, 'Enrollment' || p_enrollment_id || ': ' || nvl(to_char(v_old_score), 'none') || '->' || v_score);
                p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
            end if;
        end if;

end pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates the GPA of one student from the graded scores
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Returns : nothing; both OUT values hold the current GPA when nothing is
--           graded or the GPA does not change (and both are NULL when the
--           student does not exist)
-- Rules   : R7, R8, R9
-- Author  : Mpano Benjamin | ID: 20251SEN283
-- ===========================================
create or replace procedure pr_recalculate_gpa (
    p_student_id in students.student_id%type,
    p_old_gpa out students.gpa%type,
    p_new_gpa out students.gpa%type
) is
    c_score_per_point constant number := 25;
    c_max_gpa constant number := 4.00;
    v_average number;
begin
    select gpa
    into p_old_gpa
    from students
    where student_id = p_student_id;
    v_average := FN_STUDENT_AVERAGE(P_STUDENT_ID);

    if v_average is null then
        p_new_gpa := p_old_gpa;
    else
        p_new_gpa := least(round(v_average / c_score_per_point, 2), c_max_gpa);

        if p_old_gpa is null or p_new_gpa <> p_old_gpa then
            update students
            set gpa = p_new_gpa
            where student_id = p_student_id;

            pr_log_action('GPA_UPDATE', p_student_id, null, 'GPA' || p_old_gpa || ' -> ' || p_new_gpa);
        end if;
    end if;
exception
    when no_data_found then
        p_old_gpa := null;
        p_new_gpa := null;
end pr_recalculate_gpa;
/


-- ===========================================
-- TESTS (the procedures do not commit, so everything is rolled back)
-- ===========================================

set serveroutput on;

-- 2.2: a variable holding 87.3 must hold 87.5 after the call

declare 
    v_score number := 87.3;
begin
    dbms_output.put_line('Before: ' || v_score);
    pr_round_score(v_score);
    dbms_output.put_line('After: ' || v_score);
    
end;
/

-- 2.1 to 2.5 together

declare 
    v_msg varchar2(200);
    v_enr enrollments.enrollment_id%type;
    v_old students.gpa%type;
    v_new students.gpa%type;

begin
    pr_enroll_student(1010, 103, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_enroll_student(1001, 101, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_enroll_student(1016, 110, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_enroll_student(9999, 101, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_enroll_student(1030, 999, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);


    select enrollment_id
    into v_enr
    from ENROLLMENTS
    where student_id = 1010 and COURSE_ID = 103;

    pr_record_score(v_enr, 87.3, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_record_score(3, 91.2, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_record_score(5, 105, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);
    pr_record_score(9999, 80, v_msg); DBMS_OUTPUT.PUT_LINE(v_msg);

    pr_recalculate_gpa(1001, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('1001: ' || v_old || ' -> ' || v_new);
    pr_recalculate_gpa(1010, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('1010: ' || v_old || ' -> ' || v_new);
end;
/




select action, count(*) as rows_logged
from REGISTRAR_LOG
group by action
order by action;

rollback;
select count(*) as enrollments_after from ENROLLMENTS;
select count(*) as log_rows_after from REGISTRAR_LOG;