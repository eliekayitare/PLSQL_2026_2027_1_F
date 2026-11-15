set serveroutput on

-- needs phase 0.1 (registrar_log + registrar_log_seq) and phase 1 (fn_ functions) to exist first

-- ===========================================
-- procedure: pr_log_action
-- purpose  : inserts one row into registrar_log for every action taken
-- params   : p_action     in registrar_log.action%type
--            p_student_id in registrar_log.student_id%type
--            p_course_id  in registrar_log.course_id%type  default null
--            p_details    in registrar_log.details%type    default null
-- rules    : r8, r9
-- author   : Lorie Altessa UGANJE | id: 28820
-- ===========================================
create or replace procedure pr_log_action(
    p_action     in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,            -- fixed: anchored to the log table
    p_course_id  in registrar_log.course_id%type default null,
    p_details    in registrar_log.details%type  default null
) is
begin
    insert into registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
            substr(p_details, 1, 400), user, sysdate);         -- fixed: never longer than the column
end pr_log_action;
/

-- ===========================================
-- procedure: pr_round_score
-- purpose  : rounds a score to the nearest 0.5 in place
-- params   : p_score in out number
-- rules    : r5
-- author   : Lorie Altessa UGANJE | id: 28820
-- ===========================================
create or replace procedure pr_round_score(p_score in out number) is
begin
    p_score := round(p_score * 2) / 2;
end pr_round_score;
/

-- ===========================================
-- procedure: pr_enroll_student
-- purpose  : enrolls a student in a course when every rule passes, otherwise rejects the request; both outcomes are logged
-- params   : p_student_id in  students.student_id%type
--            p_course_id  in  courses.course_id%type
--            p_message    out varchar2
-- rules    : r1, r2, r3, r4 (through fn_can_enroll), r8, r9
-- author   : Lorie Altessa UGANJE | id: 28820
-- ===========================================
create or replace procedure pr_enroll_student (
    p_student_id in  students.student_id%type,
    p_course_id  in  courses.course_id%type,
    p_message    out varchar2
)
is
    v_answer      varchar2(50);
    v_course_code courses.course_code%type;
begin
    v_answer := fn_can_enroll(p_student_id, p_course_id);

    if v_answer = 'OK' then
        -- the course exists here, so this select cannot fail
        select course_code into v_course_code from courses where course_id = p_course_id;

        insert into enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, grade, score, status)
        values (enrollment_seq.nextval, p_student_id, p_course_id,
                sysdate, null, null, 'Active');

        p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_course_code;
        pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
    else
        p_message := 'Rejected: ' || v_answer;
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_answer);
    end if;
exception
    -- fixed: safety net if the unique key on enrollments catches a duplicate
    when dup_val_on_index then
        p_message := 'Rejected: ALREADY ENROLLED';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
end pr_enroll_student;
/

-- ===========================================
-- procedure: pr_record_score
-- purpose  : validates, rounds and saves a score and its letter grade
-- params   : p_enrollment_id in  enrollments.enrollment_id%type
--            p_score         in  number
--            p_message       out varchar2
-- rules    : r5 (range + pr_round_score), r6 (fn_letter_grade), r8, r9
-- author   : Lorie Altessa UGANJE | id: 28820
-- ===========================================
create or replace procedure pr_record_score (
    p_enrollment_id in  enrollments.enrollment_id%type,
    p_score         in  number,
    p_message       out varchar2
)
is
    v_score      enrollments.score%type;
    v_grade      enrollments.grade%type;
    v_old_score  enrollments.score%type;
    v_student_id enrollments.student_id%type;
    v_course_id  enrollments.course_id%type;
begin
    -- a missing enrollment leaves the values null; the missing id is
    -- detected below with sql%rowcount
    begin
        select score, student_id, course_id
        into   v_old_score, v_student_id, v_course_id
        from   enrollments
        where  enrollment_id = p_enrollment_id;
    exception
        when no_data_found then
            v_old_score  := null;
            v_student_id := null;
            v_course_id  := null;
    end;

    -- r5: range check
    if p_score is null or p_score not between 0 and 100 then
        -- fixed: a null score used to print "score  out of range"
        p_message := 'Rejected: score ' || nvl(to_char(p_score), 'NULL') || ' out of range, score unchanged';
        pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                      'enrollment ' || p_enrollment_id || ': score '
                      || nvl(to_char(p_score), 'NULL') || ' out of range');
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
        pr_log_action('SCORE_REJECTED', null, null,
                      'enrollment ' || p_enrollment_id || ' not found');
    else
        p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
        pr_log_action('SCORE', v_student_id, v_course_id,
                      'enrollment ' || p_enrollment_id || ': old score '
                      || nvl(to_char(v_old_score), 'none') || ', new score '
                      || v_score || ' (' || v_grade || ')');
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
-- author   : Lorie Altessa UGANJE | id: 28820
-- ===========================================
create or replace procedure pr_recalculate_gpa (
    p_student_id in  students.student_id%type,
    p_old_gpa    out students.gpa%type,
    p_new_gpa    out students.gpa%type
) is
    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
    v_avg     number;
begin
    select gpa into v_old_gpa from students where student_id = p_student_id;

    v_avg := fn_student_average(p_student_id);

    if v_avg is null then
        p_old_gpa := v_old_gpa;
        p_new_gpa := v_old_gpa;
        return;
    end if;

    v_new_gpa := least(round(v_avg / 25, 2), 4);

    if v_old_gpa is null or v_new_gpa != v_old_gpa then
        update students set gpa = v_new_gpa where student_id = p_student_id;

        pr_log_action('GPA_UPDATE', p_student_id, null,
                      'gpa ' || nvl(to_char(v_old_gpa, 'fm0.00'), 'none')
                      || ' -> ' || to_char(v_new_gpa, 'fm0.00'));
    end if;

    p_old_gpa := v_old_gpa;
    p_new_gpa := v_new_gpa;
exception
    when no_data_found then
        p_old_gpa := null;
        p_new_gpa := null;
end pr_recalculate_gpa;
/


-- ========================================= tests =====
declare
    v_score number := 87.3;
begin
    dbms_output.put_line('before pr_round_score: ' || v_score);
    pr_round_score(v_score);
    dbms_output.put_line('after  pr_round_score: ' || v_score);
end;
/

declare
    v_message varchar2(200);
    v_old_gpa students.gpa%type;
    v_new_gpa students.gpa%type;
    v_enr_id  enrollments.enrollment_id%type;
begin
    -- fixed: pr_log_action was never tested directly (course and details use their defaults)
    dbms_output.put_line('--- pr_log_action');
    pr_log_action('ENROLL', 1001);
    dbms_output.put_line('test log row written for 1001');

    dbms_output.put_line('--- pr_enroll_student');
    pr_enroll_student(1010, 103, v_message);
    dbms_output.put_line('1010 in 103: ' || v_message);
    pr_enroll_student(1001, 101, v_message);
    dbms_output.put_line('1001 in 101: ' || v_message);
    -- fixed: named notation call added
    pr_enroll_student(p_course_id => 101, p_student_id => 9999, p_message => v_message);
    dbms_output.put_line('9999 in 101 (named notation): ' || v_message);

    dbms_output.put_line('--- pr_record_score');
    select enrollment_id into v_enr_id from enrollments where student_id = 1010 and course_id = 103;

    pr_record_score(v_enr_id, 87.3, v_message);
    dbms_output.put_line('87.3 for enrollment ' || v_enr_id || ': ' || v_message);
    pr_record_score(5, 105, v_message);
    dbms_output.put_line('105 for enrollment 5: ' || v_message);
    pr_record_score(9999, 80, v_message);
    dbms_output.put_line('80 for enrollment 9999: ' || v_message);

    dbms_output.put_line('--- pr_recalculate_gpa');
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    -- fixed: 2 decimals, and an arrow between old and new
    dbms_output.put_line('student 1010: ' || to_char(v_old_gpa, 'fm0.00') || ' -> ' || to_char(v_new_gpa, 'fm0.00'));
    pr_recalculate_gpa(1007, v_old_gpa, v_new_gpa);
    dbms_output.put_line('student 1007: ' || to_char(v_old_gpa, 'fm0.00') || ' -> ' || to_char(v_new_gpa, 'fm0.00'));
    pr_recalculate_gpa(9999, v_old_gpa, v_new_gpa);
    dbms_output.put_line('student 9999: ' || nvl(to_char(v_old_gpa), 'NULL') || ' -> ' || nvl(to_char(v_new_gpa), 'NULL'));
end;
/

select   log_id, action, student_id, course_id, details, logged_by,
         to_char(logged_at, 'yyyy-mm-dd hh24:mi:ss') as logged_at
from     registrar_log
order by log_id;

-- the calling program decides (r9): undo the test
rollback;

-- fixed: check that every procedure compiled
select object_name, object_type, status
from   user_objects
where  object_type = 'PROCEDURE'
  and  object_name like 'PR\_%' escape '\'
order by object_name;
