-- =========================================================
-- Procedure: pr_log_action
-- Purpose: Records registrar actions in REGISTRAR_LOG.
-- Parameters:
--   p_action     IN - Action being recorded.
--   p_student_id IN - Student involved.
--   p_course_id  IN - Course involved (optional).
--   p_details    IN - Additional information (optional).
-- Rules: Supports R8 (logging). Does not commit or rollback.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_log_action(
p_action in varchar2,
p_student_id in number,
p_course_id in number default null,
p_details in varchar2 default null
)
is
begin
insert into registrar_log (
log_id,
action,
student_id,
course_id,
details,
logged_by,
logged_at
)
values (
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



-- =========================================================
-- Procedure: pr_round_score
-- Purpose: Rounds a score to the nearest 0.5.
-- Parameters:
--   p_score IN OUT - Score before and after rounding.
-- Rule: R5 (scores are rounded to nearest 0.5).
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_round_score(p_score in out number) is
begin
p_score := round(p_score * 2) / 2;
end pr_round_score;
/



-- =========================================================
-- Procedure: pr_enroll_student
-- Purpose: Enrolls a student after checking eligibility.
-- Parameters:
--   p_student_id IN  - Student ID.
--   p_course_id  IN  - Course ID.
--   p_message    OUT - Enrollment result message.
-- Rules: R1, R2, R3, R4, R8.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_enroll_student(
p_student_id in number,
p_course_id in number,
p_message out varchar2
)
is
v_result varchar2(50);
begin
v_result := fn_can_enroll(p_student_id, p_course_id);
if v_result = 'OK' then
insert into enrollments (
enrollment_id,
student_id,
course_id,
enrollment_date,
grade,
score,
status
)
values (
enrollment_seq.nextval,
p_student_id,
p_course_id,
sysdate,
null,
null,
'Active'
);
pr_log_action('ENROLL',p_student_id, p_course_id, 'Student successfully enrolled');
p_message := 'Enrollment successful';
else
pr_log_action('ENROLL_REJECTED',p_student_id, p_course_id, v_result);
p_message := v_result;
end if;
end pr_enroll_student;
/



-- =========================================================
-- Procedure: pr_record_score
-- Purpose: Records and rounds a student's course score.
-- Parameters:
--   p_enrollment_id IN - Enrollment ID.
--   p_score         IN - Score to record.
--   p_message       OUT - Result message.
-- Rules: R5, R6, R8.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_record_score(
p_enrollment_id in number,
p_score in number,
p_message out varchar2
)
is
v_student_id enrollments.student_id%type;
v_course_id enrollments.course_id%type;
v_old_score enrollments.score%type;
v_new_score enrollments.score%type;
begin
begin
select student_id, course_id, score
into v_student_id, v_course_id, v_old_score
from enrollments
where enrollment_id = p_enrollment_id;

exception
when no_data_found then pr_log_action(
'SCORE_REJECTED', null, null,'Enrollment ID not found: ' || p_enrollment_id);
p_message := 'Enrollment not found';
return;
end;
if p_score < 0 or p_score > 100 or p_score is null then
pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,'Invalid score: ' || p_score);
p_message := 'Score must be between 0 and 100';
else
v_new_score := p_score;
pr_round_score(v_new_score);
update enrollments
set score = v_new_score,
grade = fn_letter_grade(v_new_score)
where enrollment_id = p_enrollment_id;
pr_log_action(
'SCORE',
v_student_id,
v_course_id,
'Old score: ' || nvl(to_char(v_old_score), 'NULL') ||
', New score: ' || to_char(v_new_score)
);
p_message := 'Score saved: ' || v_new_score ||
             ' (' || fn_letter_grade(v_new_score) || ')';
end if;
end pr_record_score;
/



-- =========================================================
-- Procedure: pr_recalculate_gpa
-- Purpose: Recalculates and updates a student's GPA.
-- Parameters:
--   p_student_id IN - Student ID.
--   p_old_gpa OUT - Previous GPA.
--   p_new_gpa OUT - Recalculated GPA.
-- Rule: R7, R8.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace procedure pr_recalculate_gpa(
p_student_id in number,
p_old_gpa out number,
p_new_gpa out number
)
is
v_average number;
begin
select gpa
into p_old_gpa
from students
where student_id = p_student_id;

v_average := fn_student_average(p_student_id);
if v_average is null then
p_new_gpa := p_old_gpa;
else
p_new_gpa := round(least(v_average / 25, 4), 2);
if p_old_gpa is null or p_old_gpa <> p_new_gpa then
update students
set gpa = p_new_gpa
where student_id = p_student_id;
pr_log_action('GPA_UPDATE', p_student_id, null,'Old GPA: ' || nvl(to_char(p_old_gpa), 'NULL') ||
', New GPA: ' || to_char(p_new_gpa)
);
end if;
end if;

exception
when no_data_found then
p_old_gpa := null;
p_new_gpa := null;
end pr_recalculate_gpa;
/
