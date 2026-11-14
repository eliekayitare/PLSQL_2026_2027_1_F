
-- =========================================
-- SCRIPT  : 03_procedures.sql
-- Purpose : core registrar procedures
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes one row to registrar_log
-- Params   : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL
-- Rules    : R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_log_action (
  p_action     in registrar_log.action%type,
  p_student_id in registrar_log.student_id%type,
  p_course_id  in registrar_log.course_id%type default null,
  p_details    in registrar_log.details%type default null
) is
begin
  insert into registrar_log (log_id, action, student_id, course_id, details)
  values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_round_score (p_score in out number) is
begin
  p_score := round(p_score * 2) / 2;
end pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student if fn_can_enroll says OK, otherwise logs rejection
-- Params   : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
-- Rules    : R1-R4, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_enroll_student (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type,
  p_message    out varchar2
) is
  v_result varchar2(50);
  v_code   courses.course_code%type;
begin
  v_result := fn_can_enroll(p_student_id, p_course_id);

  if v_result = 'OK' then
    insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');

    select course_code into v_code from courses where course_id = p_course_id;
    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  else
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  end if;
end pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and saves a score and its grade
-- Params   : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_record_score (
  p_enrollment_id in enrollments.enrollment_id%type,
  p_score         in enrollments.score%type,
  p_message       out varchar2
) is
  v_score   number := p_score;
  v_old     enrollments.score%type;
  v_student enrollments.student_id%type;
  v_course  enrollments.course_id%type;
begin
  begin
    select score, student_id, course_id into v_old, v_student, v_course
    from enrollments
    where enrollment_id = p_enrollment_id;
  exception
    when no_data_found then
      null;
  end;

  if p_score is null or p_score < 0 or p_score > 100 then
    pr_log_action('SCORE_REJECTED', v_student, v_course, 'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
    p_message := 'Rejected: score must be between 0 and 100';
    return;
  end if;

  pr_round_score(v_score);

  update enrollments
  set score = v_score, grade = fn_letter_grade(v_score)
  where enrollment_id = p_enrollment_id;

  if sql%rowcount = 0 then
    pr_log_action('SCORE_REJECTED', null, null, 'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  else
    pr_log_action('SCORE', v_student, v_course, 'Enrollment ' || p_enrollment_id || ': old ' || nvl(to_char(v_old), 'none') || ', new ' || v_score);
    p_message := 'Score saved: ' || v_score || ' (' || fn_letter_grade(v_score) || ')';
  end if;
end pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates one student's gpa from graded scores
-- Params   : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Rules    : R7, R8, R9
-- Author   : Shania Nyakare | ID: 29700
-- ===========================================
create or replace procedure pr_recalculate_gpa (
  p_student_id in students.student_id%type,
  p_old_gpa    out students.gpa%type,
  p_new_gpa    out students.gpa%type
) is
  v_avg number;
begin
  select gpa into p_old_gpa from students where student_id = p_student_id;
  v_avg := fn_student_average(p_student_id);

  if v_avg is null then
    p_new_gpa := p_old_gpa;
    return;
  end if;

  p_new_gpa := least(round(v_avg / 25, 2), 4);

  if nvl(p_new_gpa, -1) <> nvl(p_old_gpa, -1) then
    update students set gpa = p_new_gpa where student_id = p_student_id;
    pr_log_action('GPA_UPDATE', p_student_id, null, 'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
  end if;
exception
  when no_data_found then
    p_old_gpa := null;
    p_new_gpa := null;
end pr_recalculate_gpa;
/
