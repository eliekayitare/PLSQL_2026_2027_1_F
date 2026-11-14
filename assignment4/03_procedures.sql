-- =====================================================================
-- Assignment 4 - Phase 2: Core procedures
-- Author : isingizwe hugue christopher   ID:28541
-- Run order inside this file: log -> round -> enroll -> score -> gpa
-- =====================================================================
set serveroutput on

/* ===============================================
PROCEDURE: pr_log_action
Purpose: writes one row to REGISTRAR_LOG (user and time recorded)
Params : p_action     IN registrar_log.action%TYPE
         p_student_id IN registrar_log.student_id%TYPE
         p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
         p_details    IN registrar_log.details%TYPE    DEFAULT NULL
Rules  : R8, R9 (no COMMIT / ROLLBACK)
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_log_action (
  p_action     in registrar_log.action%type,
  p_student_id in registrar_log.student_id%type,
  p_course_id  in registrar_log.course_id%type default null,
  p_details    in registrar_log.details%type   default null
)
is
begin
  insert into registrar_log (log_id, action, student_id, course_id,
                             details, logged_by, logged_at)
  values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
          p_details, user, sysdate);
end pr_log_action;
/

/* ===============================================
PROCEDURE: pr_round_score
Purpose: rounds a score to the nearest 0.5 and returns it in the same parameter
Params : p_score IN OUT NUMBER
Rules  : R5, R9
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_round_score (
  p_score in out number
)
is
begin
  if p_score is not null then
    p_score := round(p_score * 2) / 2;
  end if;
end pr_round_score;
/

declare
  v_score number := 87.3;
begin
  dbms_output.put_line('Before: ' || v_score);
  pr_round_score(v_score);
  dbms_output.put_line('After : ' || v_score);
end;
/



/* ===============================================
PROCEDURE: pr_enroll_student
Purpose: enrolls a student in a course if fn_can_enroll says OK,
         otherwise logs the rejection; nothing is committed
Params : p_student_id IN  students.student_id%TYPE
         p_course_id  IN  courses.course_id%TYPE
         p_message    OUT VARCHAR2
Rules  : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_enroll_student (
  p_student_id in  students.student_id%type,
  p_course_id  in  courses.course_id%type,
  p_message    out varchar2
)
is
  v_verdict varchar2(50);
  v_code    courses.course_code%type;
begin
  v_verdict := fn_can_enroll(p_student_id, p_course_id);

  if v_verdict = 'OK' then
    insert into enrollments (enrollment_id, student_id, course_id,
                             enrollment_date, grade, score, status)
    values (enrollment_seq.nextval, p_student_id, p_course_id,
            sysdate, null, null, 'Active');

    select course_code into v_code
    from   courses
    where  course_id = p_course_id;

    pr_log_action('ENROLL', p_student_id, p_course_id,
                  'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  else
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_verdict);
    p_message := 'Rejected: ' || v_verdict;
  end if;
exception
  when dup_val_on_index then
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id,
                  'DUPLICATE ENROLLMENT ID');
    p_message := 'Rejected: DUPLICATE ENROLLMENT ID';
end pr_enroll_student;
/

/* ===============================================
PROCEDURE: pr_record_score
Purpose: validates, rounds and stores a score and its letter grade
Params : p_enrollment_id IN  enrollments.enrollment_id%TYPE
         p_score         IN  NUMBER
         p_message       OUT VARCHAR2
Rules  : R5, R6 (through fn_letter_grade), R8, R9
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_record_score (
  p_enrollment_id in  enrollments.enrollment_id%type,
  p_score         in  number,
  p_message       out varchar2
)
is
  v_score      number := p_score;
  v_old_score  enrollments.score%type;
  v_student_id enrollments.student_id%type;
  v_course_id  enrollments.course_id%type;
  v_grade      enrollments.grade%type;
begin
  select max(score), max(student_id), max(course_id)
  into   v_old_score, v_student_id, v_course_id
  from   enrollments
  where  enrollment_id = p_enrollment_id;

  if v_score is null or v_score < 0 or v_score > 100 then
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': invalid score '
                  || nvl(to_char(p_score), 'NULL'));
    p_message := 'Rejected: score must be between 0 and 100';
    return;
  end if;

  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);

  update enrollments
  set    score = v_score,
         grade = v_grade
  where  enrollment_id = p_enrollment_id;

  if sql%rowcount = 0 then
    pr_log_action('SCORE_REJECTED', null, null,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  else
    pr_log_action('SCORE', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': old score '
                  || nvl(to_char(v_old_score), 'none') || ', new score '
                  || to_char(v_score));
    p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
  end if;
end pr_record_score;
/

/* ===============================================
PROCEDURE: pr_recalculate_gpa
Purpose: recalculates a student's GPA (average / 25, 2 decimals, max 4.00)
         and logs the change; does nothing if no graded course
Params : p_student_id IN  students.student_id%TYPE
         p_old_gpa    OUT students.gpa%TYPE
         p_new_gpa    OUT students.gpa%TYPE
Rules  : R7, R8, R9
Author :isingizwe hugue christopher   ID:28541
=============================================== */
create or replace procedure pr_recalculate_gpa (
  p_student_id in  students.student_id%type,
  p_old_gpa    out students.gpa%type,
  p_new_gpa    out students.gpa%type
)
is
  v_avg number;
begin
  select gpa into p_old_gpa
  from   students
  where  student_id = p_student_id;

  v_avg := fn_student_average(p_student_id);

  if v_avg is null then
    p_new_gpa := p_old_gpa;
    return;
  end if;

  p_new_gpa := least(round(v_avg / 25, 2), 4);

  if p_old_gpa is null or p_new_gpa <> p_old_gpa then
    update students
    set    gpa = p_new_gpa
    where  student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, null,
                  'GPA ' || nvl(to_char(p_old_gpa, 'FM0.00'), 'NULL')
                  || ' -> ' || to_char(p_new_gpa, 'FM0.00'));
  end if;
exception
  when no_data_found then
    p_old_gpa := null;
    p_new_gpa := null;
end pr_recalculate_gpa;
/

select object_name, object_type, status
from   user_objects
where  object_type in ('FUNCTION','PROCEDURE')
order by object_type, object_name;

