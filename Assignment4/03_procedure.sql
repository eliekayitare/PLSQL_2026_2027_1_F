

-- ==============================================================================
-- PROCEDURE: pr_log_action
-- Purpose: records audit log entries into registrar_log
-- Params : p_action IN, p_student_id IN, p_course_id IN DEFAULT NULL, p_details IN DEFAULT NULL
-- Rules : R8
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_log_action(p_action in varchar2, p_student_id in number, p_course_id in number default null, p_details in varchar2 default null) is
begin
insert into registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at) values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details, user, sysdate);
end pr_log_action;
/
set serveroutput on;
declare
  v_test_score number := 87.3;
begin
  dbms_output.put_line('Before rounding: ' || v_test_score);
  pr_round_score(v_test_score);
  dbms_output.put_line('After rounding: ' || v_test_score); -- Expected: 87.5
end;
/
-- ==============================================================================
-- PROCEDURE: pr_round_score
-- Purpose: rounds a score to the nearest 0.5
-- Params : p_score IN OUT NUMBER
-- Rules : R5
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_round_score(p_score in out number) is
begin
if p_score is not null then
p_score := round(p_score * 2) / 2;
end if;
end pr_round_score;
/
set serveroutput on;
declare
  v_test_score number := 87.3;
begin
  dbms_output.put_line('Before rounding: ' || v_test_score);
  pr_round_score(v_test_score);
  dbms_output.put_line('After rounding: ' || v_test_score); -- Expected: 87.5
end;
/
-- ==============================================================================
-- PROCEDURE: pr_enroll_student
-- Purpose: enrolls student if eligible, logging actions and returning status message
-- Params : p_student_id IN, p_course_id IN, p_message OUT VARCHAR2
-- Rules : R1, R2, R3, R4, R8
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_enroll_student(p_student_id in number, p_course_id in number, p_message out varchar2) is
v_check varchar2(100);
v_name varchar2(100);
v_code varchar2(20);
begin
v_check := fn_can_enroll(p_student_id, p_course_id);
if v_check = 'OK' then
v_name := fn_student_name(p_student_id);
select course_code into v_code from courses where course_id = p_course_id;
insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status) values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, 'Active');
pr_log_action('enroll', p_student_id, p_course_id, 'Enrolled student in course');
p_message := 'Enrolled: ' || v_name || ' in ' || v_code;
else
pr_log_action('enroll_rejected', p_student_id, p_course_id, v_check);
p_message := 'Rejected: ' || v_check;
end if;
end pr_enroll_student;
/

set serveroutput on;
declare
  v_message varchar2(200);
begin
  pr_enroll_student(
    p_student_id => 1010,
    p_course_id  => 103,
    p_message    => v_message
  );
  dbms_output.put_line(v_message);
end;
/

-- ==============================================================================
-- PROCEDURE: pr_record_score
-- Purpose: validates, rounds, and records assignment scores, updating grades
-- Params : p_enrollment_id IN, p_score IN, p_message OUT VARCHAR2
-- Rules : R5, R6, R8
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_record_score(p_enrollment_id in number, p_score in number, p_message out varchar2) is
v_old_score enrollments.score%type;
v_new_score number;
v_student_id enrollments.student_id%type;
v_course_id enrollments.course_id%type;
begin
if p_score < 0 or p_score > 100 then
begin
select student_id, course_id into v_student_id, v_course_id from enrollments where enrollment_id = p_enrollment_id;
pr_log_action('score_rejected', v_student_id, v_course_id, 'Score out of range: ' || p_score);
exception
when no_data_found then
null;
end;
p_message := 'Rejected, score unchanged';
return;
end if;
v_new_score := p_score;
pr_round_score(v_new_score);
begin
select student_id, course_id, score into v_student_id, v_course_id, v_old_score from enrollments where enrollment_id = p_enrollment_id;
update enrollments set score = v_new_score, grade = fn_letter_grade(v_new_score) where enrollment_id = p_enrollment_id;
if sql%rowcount = 0 then
p_message := 'Rejected, enrollment not found';
else
pr_log_action('score', v_student_id, v_course_id, 'Old score: ' || v_old_score || ', New score: ' || v_new_score);
p_message := 'Score saved: ' || v_new_score || ' (' || fn_letter_grade(v_new_score) || ')';
end if;
exception
when no_data_found then
pr_log_action('score_rejected', null, null, 'Enrollment not found: ' || p_enrollment_id);
p_message := 'Rejected, enrollment not found';
end;
end pr_record_score;
/

set serveroutput on;
declare
  v_message varchar2(200);
begin
  -- Example using enrollment_id = 3 and score 91.2
  pr_record_score(
    p_enrollment_id => 3,
    p_score         => 91.2,
    p_message       => v_message
  );
  dbms_output.put_line(v_message);
end;
/

-- ==============================================================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose: recalculates student GPA based on graded scores
-- Params : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
-- Rules : R7, R8
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_recalculate_gpa(p_student_id in number, p_old_gpa out number, p_new_gpa out number) is
v_avg number;
v_count number;
begin
select gpa into p_old_gpa from students where student_id = p_student_id;
select count(*), avg(score) into v_count, v_avg from enrollments where student_id = p_student_id and score is not null;
if v_count = 0 or v_avg is null then
p_new_gpa := p_old_gpa;
else
p_new_gpa := round(v_avg / 25, 2);
if p_new_gpa > 4.00 then
p_new_gpa := 4.00;
end if;
if p_new_gpa != p_old_gpa then
update students set gpa = p_new_gpa where student_id = p_student_id;
pr_log_action('gpa_update', p_student_id, null, 'Old GPA: ' || p_old_gpa || ', New GPA: ' || p_new_gpa);
end if;
end if;
end pr_recalculate_gpa;

set serveroutput on;
declare
  v_old_gpa number;
  v_new_gpa number;
begin
  pr_recalculate_gpa(
    p_student_id => 1001,
    p_old_gpa    => v_old_gpa,
    p_new_gpa    => v_new_gpa
  );
  dbms_output.put_line('Student 1001 GPA updated: ' || v_old_gpa || ' -> ' || v_new_gpa);
end;
/
