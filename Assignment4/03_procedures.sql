set serveroutput on size unlimited
 
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params : p_action IN registrar_log.action%TYPE,
--          p_student_id IN registrar_log.student_id%TYPE,
--          p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
--          p_details IN registrar_log.details%TYPE DEFAULT NULL
-- Rules : R8, R9 (no COMMIT or ROLLBACK)
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_log_action (
  p_action     in registrar_log.action%type,
  p_student_id in registrar_log.student_id%type,
  p_course_id  in registrar_log.course_id%type default null,
  p_details    in registrar_log.details%type default null
)
is
begin
  -- logged_by and logged_at fill themselves from the column defaults (user, sysdate)
  insert into registrar_log (log_id, action, student_id, course_id, details)
  values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, substr(p_details, 1, 400));
end pr_log_action;
/
 
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params : p_score IN OUT NUMBER
-- Rules : R5, R9
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_round_score (p_score in out number)
is
begin
  -- doubling, rounding to a whole number and halving gives the nearest 0.5
  if p_score is not null then
    p_score := round(p_score * 2) / 2;
  end if;
end pr_round_score;
/
 
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student if fn_can_enroll says OK, otherwise logs the rejection
-- Params : p_student_id IN students.student_id%TYPE,
--          p_course_id IN courses.course_id%TYPE,
--          p_message OUT VARCHAR2
-- Rules : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_enroll_student (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type,
  p_message    out varchar2
)
is
  v_result varchar2(50);
  v_code   courses.course_code%type;
begin
  v_result := fn_can_enroll(p_student_id, p_course_id);
 
  if v_result = 'OK' then
    insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');
 
    select course_code into v_code from courses where course_id = p_course_id;
 
    pr_log_action(p_action => 'ENROLL', p_student_id => p_student_id,
                  p_course_id => p_course_id, p_details => 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  else
    pr_log_action(p_action => 'ENROLL_REJECTED', p_student_id => p_student_id,
                  p_course_id => p_course_id, p_details => v_result);
    p_message := 'Rejected: ' || v_result;
  end if;
exception
  when dup_val_on_index then
    -- safety net in case a unique constraint catches a duplicate that slipped past the function
    pr_log_action(p_action => 'ENROLL_REJECTED', p_student_id => p_student_id,
                  p_course_id => p_course_id, p_details => 'ALREADY ENROLLED');
    p_message := 'Rejected: ALREADY ENROLLED';
end pr_enroll_student;
/
 
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score and its letter grade
-- Params : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--          p_score IN NUMBER,
--          p_message OUT VARCHAR2
-- Rules : R5, R6, R8, R9
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_record_score (
  p_enrollment_id in enrollments.enrollment_id%type,
  p_score         in number,
  p_message       out varchar2
)
is
  v_student_id enrollments.student_id%type;
  v_course_id  enrollments.course_id%type;
  v_old_score  enrollments.score%type;
  v_new_score  number;
  v_grade      enrollments.grade%type;
begin
  -- look the enrollment up first, only so the log row can carry the student, course and old score
  begin
    select student_id, course_id, score into v_student_id, v_course_id, v_old_score
    from enrollments
    where enrollment_id = p_enrollment_id;
  exception
    when no_data_found then
      null;   -- the missing enrollment is reported through sql%rowcount below
  end;
 
  -- R5: score must be between 0 and 100
  if p_score is null or p_score < 0 or p_score > 100 then
    pr_log_action(p_action => 'SCORE_REJECTED', p_student_id => v_student_id,
                  p_course_id => v_course_id,
                  p_details => 'Enrollment ' || p_enrollment_id || ': score ' || p_score || ' outside 0-100');
    p_message := 'Rejected: score must be between 0 and 100';
    return;
  end if;
 
  v_new_score := p_score;
  pr_round_score(v_new_score);
  v_grade := fn_letter_grade(v_new_score);
 
  update enrollments
  set score = v_new_score, grade = v_grade
  where enrollment_id = p_enrollment_id;
 
  if sql%rowcount = 0 then
    pr_log_action(p_action => 'SCORE_REJECTED', p_student_id => v_student_id,
                  p_course_id => v_course_id,
                  p_details => 'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  else
    pr_log_action(p_action => 'SCORE', p_student_id => v_student_id, p_course_id => v_course_id,
                  p_details => 'Enrollment ' || p_enrollment_id || ': old score ' ||
                               nvl(to_char(v_old_score), 'none') || ', new score ' || v_new_score);
    p_message := 'Score saved: ' || rtrim(to_char(v_new_score, 'FM990.9'), '.') || ' (' || v_grade || ')';
  end if;
end pr_record_score;
/
 
-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA from the graded scores
-- Params : p_student_id IN students.student_id%TYPE,
--          p_old_gpa OUT students.gpa%TYPE,
--          p_new_gpa OUT students.gpa%TYPE
-- Rules : R7, R8, R9
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace procedure pr_recalculate_gpa (
  p_student_id in students.student_id%type,
  p_old_gpa    out students.gpa%type,
  p_new_gpa    out students.gpa%type
)
is
  v_avg number;
  v_gpa students.gpa%type;
begin
  select gpa into p_old_gpa from students where student_id = p_student_id;
 
  v_avg := fn_student_average(p_student_id);
 
  -- nothing graded: leave the GPA alone and hand the current value back in both parameters
  if v_avg is null then
    p_new_gpa := p_old_gpa;
    return;
  end if;
 
  -- R7: average / 25, 2 decimals, never above 4.00
  v_gpa := least(round(v_avg / 25, 2), 4);
 
  if p_old_gpa is null or v_gpa <> p_old_gpa then
    update students set gpa = v_gpa where student_id = p_student_id;
    pr_log_action(p_action => 'GPA_UPDATE', p_student_id => p_student_id,
                  p_details => 'GPA ' || nvl(to_char(p_old_gpa), 'none') || ' -> ' || v_gpa);
  end if;
  p_new_gpa := v_gpa;
exception
  when no_data_found then
    p_old_gpa := null;
    p_new_gpa := null;
end pr_recalculate_gpa;
/
 
-- quick test block for pr_round_score (task 2.2): 87.3 must come back as 87.5
declare
  v_score number := 87.3;
begin
  pr_round_score(v_score);
  dbms_output.put_line('After pr_round_score: ' || v_score);
end;
/