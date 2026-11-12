set serveroutput on
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params : p_action in registrar_log.action%TYPE
-- p_student_id in registrar_log.student_id%TYPE
-- p_course_id  in registrar_log.course_id%TYPE DEFAULT NULL
-- p_details in registrar_log.details%TYPE   DEFAULT NULL
-- Rules : R8, R9
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace procedure pr_log_action(p_action in registrar_log.action%TYPE,
  p_student_id in registrar_log.student_id%TYPE,p_course_id in registrar_log.course_id%TYPE DEFAULT NULL,
  p_details in registrar_log.details%TYPE   DEFAULT NULL)
is
begin
insert into registrar_log (log_id, action, student_id, course_id, details)
  values (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
end;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params : p_score IN OUT NUMBER
-- Rules : R5
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
set serveroutput on
create or replace procedure pr_round_score(p_score in out number)
is
begin
  p_score:= round(p_score * 2) / 2;
end;
/
declare
  v_score number:= 87.3;
begin
  pr_round_score(v_score);
  dbms_output.put_line('The Score is: ' || v_score);
end;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : validates and enrolls a student, logs the outcome
-- Params : p_student_id in students.student_id%TYPE
-- p_course_id in courses.course_id%TYPE
-- p_message out VARCHAR2
-- Rules : R1, R2, R3, R4 (via fn_can_enroll), R8, R9
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace procedure pr_enroll_student(p_student_id in  students.student_id%TYPE,
p_course_id  in  courses.course_id%TYPE,p_message out varchar2)
is
  v_verdict varchar2(50);
  v_code courses.course_code%TYPE;
begin
v_verdict:= fn_can_enroll(p_student_id, p_course_id);
  if v_verdict = 'OK' then
select course_code into v_code from courses where course_id = p_course_id;
insert into enrollments (enrollment_id, student_id, course_id,enrollment_date, status, grade, score)
  values (enrollment_seq.NEXTVAL, p_student_id, p_course_id,sysdate, 'Active', NULL, NULL);
  pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
  p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
 else
  pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_verdict);
  p_message := 'Rejected: ' || v_verdict;
  end if;
exception
 when others then
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
    p_message := 'Rejected: ALREADY ENROLLED';
end;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score and its letter grade
-- Params : p_enrollment_id in enrollments.enrollment_id%TYPE
-- p_score in enrollments.score%TYPE
-- p_message out VARCHAR2
-- Rules : R5, R6, R8, R9
-- Author : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
create or replace procedure pr_record_score(p_enrollment_id in enrollments.enrollment_id%TYPE,
  p_score in enrollments.score%TYPE,p_message out varchar2)
is
  v_score number:= p_score;   
  v_student enrollments.student_id%TYPE;
  v_course enrollments.course_id%TYPE;
  v_old enrollments.score%TYPE;
  v_grade enrollments.grade%TYPE;
begin
  begin
    select student_id, course_id, score into v_student, v_course, v_old
    from enrollments where enrollment_id = p_enrollment_id;
exception
  when NO_DATA_FOUND then null;
  end;
  if v_score is null or v_score < 0 or v_score > 100 then
    pr_log_action('SCORE_REJECTED', v_student, v_course, 'Enrollment ' || p_enrollment_id || ': score ' || v_score || ' out of range 0-100');
    p_message:= 'Rejected: score must be between 0 and 100';
  return;
  end if;
  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);
 update enrollments
  set score = v_score,grade = v_grade
  where enrollment_id = p_enrollment_id;
  if SQL%ROWCOUNT = 0 then
  pr_log_action('SCORE_REJECTED', NULL, NULL,'Enrollment ' || p_enrollment_id || ' not found');
    p_message:= 'Rejected: enrollment not found';
  else
    pr_log_action('SCORE', v_student, v_course,'Enrollment ' || p_enrollment_id || ': old=' || NVL(TO_CHAR(v_old), 'NULL')|| ' new=' || v_score);
    p_message:= 'Score saved: ' || RTRIM(TO_CHAR(v_score, 'FM9990.9'), '.')|| ' (' || v_grade || ')';
  end if;
end;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Recalculates and stores a student's GPA.
-- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Returns : Old and new GPA through OUT parameters
-- Rules   : R7, R8, R9
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
 create or replace procedure pr_recalculate_gpa (p_student_id in students.student_id%TYPE,
p_old_gpa out students.gpa%TYPE,p_new_gpa out students.gpa%TYPE)is
v_average number;
begin
select gpa into p_old_gpa from students where student_id = p_student_id;
 v_average:= fn_student_average(p_student_id);
if v_average IS NULL then
p_new_gpa:= p_old_gpa;
  else
  p_new_gpa:= least(round(v_average / 25, 2), 4.00);
  if p_new_gpa <> nvl(p_old_gpa, -1) then
  update students set gpa = p_new_gpa where student_id = p_student_id;
    pr_log_action('GPA_UPDATE', p_student_id, NULL,'old=' || p_old_gpa || ' new=' || p_new_gpa);
end if;
  end if;
exception
  when no_data_found then
    pr_log_action('GPA_UPDATE', p_student_id, NULL,'Error recalculating GPA: ' || SQLERRM);
    p_old_gpa := NULL;
    p_new_gpa := NULL;
end;
/
set serveroutput on;
declare
v_score number:= 87.3;
begin
pr_round_score(v_score);
dbms_output.put_line('Rounded score: ' || v_score);
end;
/
