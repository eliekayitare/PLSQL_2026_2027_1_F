
SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : inserts one row into REGISTRAR_LOG
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE (default NULL)
--            p_details    IN registrar_log.details%TYPE   (default NULL)
-- Rules    : R8, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581
-- ===========================================

create or replace procedure pr_log_action (
    p_action     in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,
    p_course_id  in registrar_log.course_id%type default null,
    p_details    in registrar_log.details%type default null
)
is
begin
    insert into registrar_log (log_id, action, student_id, course_id,
                               details, logged_by, logged_at)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
            p_details, user, sysdate);
end pr_log_action;
/


-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    -- Double it, round to a whole number, halve it: 87.3 -> 174.6 -> 175 -> 87.5
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student in a course if all rules allow it
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
-- Rules    : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581 m
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(30);
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Ask the function whether the enrollment is allowed
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        -- New enrollment: today's date, Active, no grade or score yet
        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                SYSDATE, 'Active');

        SELECT course_code INTO v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_course_code);

        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_course_code;
    ELSE
        -- Nothing is inserted; the reason goes to the log
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);

        p_message := 'Rejected: ' || v_result;
    END IF;
END pr_enroll_student;
/

-- ===========================================
-- procedure: pr_record_score
-- purpose  : validates, rounds and saves a score and its letter grade
-- params   : p_enrollment_id in  enrollments.enrollment_id%type
--            p_score         in  number
--            p_message       out varchar2
-- rules    : r5 (range + pr_round_score), r6 (fn_letter_grade), r8, r9
-- author   :Umulisa Rugira Cynthia | id: 29581  k
-- ===========================================
create or replace procedure pr_record_score (
    p_enrollment_id in  enrollments.enrollment_id%type,
    p_score         in  number,
    p_message       out varchar2
)
is
    c_min_score constant number := 0;     -- r5
    c_max_score constant number := 100;   -- r5

    v_score      enrollments.score%type;
    v_grade      enrollments.grade%type;
    v_old_score  enrollments.score%type;
    v_student_id enrollments.student_id%type;
    v_course_id  enrollments.course_id%type;
begin
    select max(score), max(student_id), max(course_id)
    into   v_old_score, v_student_id, v_course_id
    from   enrollments
    where  enrollment_id = p_enrollment_id;

    -- r5: range check
    if p_score is null or p_score < c_min_score or p_score > c_max_score then
        p_message := 'Rejected: score ' || nvl(to_char(p_score), 'NULL')
                     || ' is outside ' || c_min_score || '-' || c_max_score
                     || ', score unchanged';
        pr_log_action(p_action     => 'SCORE_REJECTED',
                      p_student_id => v_student_id,
                      p_course_id  => v_course_id,
                      p_details    => 'enrollment ' || p_enrollment_id
                                      || ': score ' || nvl(to_char(p_score), 'NULL')
                                      || ' out of range');
        return;
    end if;

    -- r5: rounding, r6: letter grade
    v_score := p_score;
    pr_round_score(v_score);
    v_grade := fn_letter_grade(v_score);

    update enrollments
    set    score = v_score,
           grade = v_grade
    where  enrollment_id = p_enrollment_id;

    if sql%rowcount = 0 then
        p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
        pr_log_action(p_action     => 'SCORE_REJECTED',
                      p_student_id => null,
                      p_course_id  => null,
                      p_details    => 'enrollment ' || p_enrollment_id
                                      || ' not found');
    else
        p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
        pr_log_action(p_action     => 'SCORE',
                      p_student_id => v_student_id,
                      p_course_id  => v_course_id,
                      p_details    => 'enrollment ' || p_enrollment_id
                                      || ': old score '
                                      || nvl(to_char(v_old_score), 'none')
                                      || ', new score ' || v_score
                                      || ' (' || v_grade || ')');
    end if;
end pr_record_score;
/

-- ===========================================
-- procedure: pr_recalculate_gpa
-- purpose  : recalculates one student's gpa from the graded scores
-- params   : p_student_id in  students.student_id%type
--            p_old_gpa    out students.gpa%type
--            p_new_gpa    out students.gpa%type
-- rules    : r7 (through fn_student_average), r8, r9
-- author   : Umulisa Rugira Cynthia | id: 29581    k
-- ===========================================
create or replace procedure pr_recalculate_gpa (
    p_student_id in  students.student_id%type,
    p_old_gpa    out students.gpa%type,
    p_new_gpa    out students.gpa%type
)
is
    c_score_divisor constant number            := 25;     -- r7
    c_max_gpa       constant students.gpa%type := 4.00;   -- r7

    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
    v_average number;
begin
    select gpa
    into   v_old_gpa
    from   students
    where  student_id = p_student_id;

    v_average := fn_student_average(p_student_id);

    
    if v_average is null then
        p_old_gpa := v_old_gpa;            -- r7: no graded course(no changes)
        p_new_gpa := v_old_gpa;
        return;
    end if;

    v_new_gpa := least(round(v_average / c_score_divisor, 2), c_max_gpa);

    if v_old_gpa is null or v_new_gpa != v_old_gpa then
        update students
        set    gpa = v_new_gpa
        where  student_id = p_student_id;

        pr_log_action(p_action     => 'GPA_UPDATE',
                      p_student_id => p_student_id,
                      p_details    => 'gpa ' || nvl(to_char(v_old_gpa, 'fm0.00'), 'none')
                                      || ' -> ' || to_char(v_new_gpa, 'fm0.00'));
    end if;

    p_old_gpa := v_old_gpa;
    p_new_gpa := v_new_gpa;
exception
    when no_data_found then
        p_old_gpa := null;
        p_new_gpa := null;       -- unknown student(No recalculation)
end pr_recalculate_gpa;
/

-- ===========================================
-- TESTS ON PHASE 2
-- ===========================================

-- test 2.2 

declare
    v_score number := 87.3;
begin
    dbms_output.put_line('before pr_round_score: ' || v_score);
    pr_round_score(v_score);
    dbms_output.put_line('after  pr_round_score: ' || v_score);
end;
/

--  test 2.1
begin
    dbms_output.put_line('--- pr_log_action (default parameters) ---');
 -- using only the two required arguments
    pr_log_action('enroll_rejected', 1001);
    dbms_output.put_line('pr_log_action called with defaults (see the log query below)');
end;
/


-- test 2.3
declare
    v_message varchar2(200);
begin
    dbms_output.put_line('--- pr_enroll_student ---');
    pr_enroll_student(1010, 103, v_message);
    dbms_output.put_line(v_message);
    pr_enroll_student(1001, 101, v_message);
    dbms_output.put_line(v_message);
    pr_enroll_student(
        p_student_id => 9999,
        p_course_id  => 101,
        p_message    => v_message
    );
    dbms_output.put_line(v_message);
end;
/

-- test 2.4
declare    
    v_message varchar2(200);
    v_enr_id  enrollments.enrollment_id%type;
begin
    dbms_output.put_line('--- pr_record_score ---');
    select enrollment_id into v_enr_id
    from enrollments
    where student_id = 1010
    and course_id = 103;

    pr_record_score(v_enr_id, 87.3, v_message);
    dbms_output.put_line(v_message);

    pr_record_score(5, 105, v_message);
    dbms_output.put_line(v_message);

    pr_record_score(9999, 80, v_message);
    dbms_output.put_line(v_message);
end;
/

-- test 2.5
declare
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
begin
    dbms_output.put_line('--- pr_recalculate_gpa ---');

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);

    dbms_output.put_line('Student 1010: ' ||TO_CHAR(v_old_gpa, 'FM0.00') ||
        ' -> ' ||
        TO_CHAR(v_new_gpa, 'FM0.00')
    );
    pr_recalculate_gpa(1007, v_old_gpa, v_new_gpa);

    dbms_output.put_line( 'Student 1007: ' || TO_CHAR(v_old_gpa, 'FM0.00') ||
        ' -> ' ||
        TO_CHAR(v_new_gpa, 'FM0.00')
    );
end;
/

-- what the tests wrote to the log
select   log_id, action, student_id, course_id, details, logged_by,
         to_char(logged_at, 'yyyy-mm-dd hh24:mi:ss') as logged_at
from     registrar_log
order by log_id;

-- decided by the caller:
rollback; 



