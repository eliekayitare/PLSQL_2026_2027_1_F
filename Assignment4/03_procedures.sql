-- ===========================================================
-- Assignment 4: AUCA Registrar Module
-- Phase 2: Procedures
-- Student: Ishimwe Ghislain | ID: 20251SEN170
-- No procedure here commits or rolls back (rule R9), the caller decides
-- ===========================================================
set serveroutput on

-- ===========================================================
-- PROCEDURE 2.1: pr_log_action
-- ===========================================================
-- writes one row into registrar_log; user and date fill themselves
create or replace procedure pr_log_action (
  p_action     in varchar2,
  p_student_id in number,
  p_course_id  in number   default null,
  p_details    in varchar2 default null
) is
begin
  insert into registrar_log (log_id, action, student_id, course_id, details)
  values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end pr_log_action;
/

-- ===========================================================
-- PROCEDURE 2.2: pr_round_score
-- ===========================================================
-- IN OUT: the same variable goes in and comes back rounded to the nearest 0.5
create or replace procedure pr_round_score (p_score in out number) is
begin
  p_score := round(p_score * 2) / 2;
end pr_round_score;
/

-- test: 87.3 must become 87.5
declare
  v_score number := 87.3;
begin
  dbms_output.put_line('Before: ' || v_score);
  pr_round_score(v_score);
  dbms_output.put_line('After: ' || v_score);
end;
/

-- ===========================================================
-- PROCEDURE 2.3: pr_enroll_student
-- ===========================================================
-- fn_can_enroll decides; OK gives an enrollment, anything else is only logged
create or replace procedure pr_enroll_student (
  p_student_id in number,
  p_course_id  in number,
  p_message    out varchar2
) is
  v_result varchar2(50);
  v_name   varchar2(100);
  v_code   courses.course_code%type;
begin
  v_result := fn_can_enroll(p_student_id, p_course_id);

  if v_result = 'OK' then
    insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');

    v_name := fn_student_name(p_student_id);
    select course_code into v_code from courses where course_id = p_course_id;

    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || v_name || ' in ' || v_code;
  else
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  end if;
end pr_enroll_student;
/

-- ===========================================================
-- PROCEDURE 2.4: pr_record_score
-- ===========================================================
-- max() gives null (not an error) when the enrollment does not exist
-- sql%rowcount = 0 after the update means the enrollment id was not found
create or replace procedure pr_record_score (
  p_enrollment_id in number,
  p_score         in number,
  p_message       out varchar2
) is
  v_score   number := p_score;
  v_old     number;
  v_student number;
  v_course  number;
  v_grade   varchar2(2);
begin
  select max(score), max(student_id), max(course_id)
  into v_old, v_student, v_course
  from enrollments
  where enrollment_id = p_enrollment_id;

  if p_score is null or p_score < 0 or p_score > 100 then
    pr_log_action('SCORE_REJECTED', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ': score ' || p_score || ' is not between 0 and 100');
    p_message := 'Rejected: score must be between 0 and 100';
  else
    pr_round_score(v_score);
    v_grade := fn_letter_grade(v_score);

    update enrollments
    set score = v_score,
        grade = v_grade
    where enrollment_id = p_enrollment_id;

    if sql%rowcount = 0 then
      pr_log_action('SCORE_REJECTED', v_student, v_course,
                    'Enrollment ' || p_enrollment_id || ' not found');
      p_message := 'Rejected: enrollment not found';
    else
      pr_log_action('SCORE', v_student, v_course,
                    'Old score: ' || nvl(to_char(v_old), 'none') || ', new score: ' || v_score);
      p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    end if;
  end if;
end pr_record_score;
/

-- ===========================================================
-- PROCEDURE 2.5: pr_recalculate_gpa (rule R7)
-- ===========================================================
-- no graded course: both OUT values are the current gpa and nothing changes
-- gpa changed: update students and log GPA_UPDATE with the old and new value
create or replace procedure pr_recalculate_gpa (
  p_student_id in number,
  p_old_gpa    out number,
  p_new_gpa    out number
) is
  v_avg number;
begin
  select gpa
  into p_old_gpa
  from students
  where student_id = p_student_id;

  v_avg := fn_student_average(p_student_id);

  if v_avg is null then
    p_new_gpa := p_old_gpa;
  else
    p_new_gpa := least(round(v_avg / 25, 2), 4);

    if p_new_gpa <> p_old_gpa then
      update students
      set gpa = p_new_gpa
      where student_id = p_student_id;

      pr_log_action('GPA_UPDATE', p_student_id, null,
                    'Old GPA: ' || p_old_gpa || ', new GPA: ' || p_new_gpa);
    end if;
  end if;
end pr_recalculate_gpa;
/
