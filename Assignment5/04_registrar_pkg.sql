-- ===========================================
-- Package : registrar_pkg
-- Purpose : manage enrollment, scores and GPA
-- Public  : enroll_student (2 versions),
--           record_score, recalculate_gpa,
--           print_session_summary, reset_session
-- Rules   : R1-R9
-- Author  : Muyango Hirwa Herve | ID: 29276
-- ===========================================

-- =====================================================
-- 3.1 PACKAGE SPECIFICATION
-- =====================================================

create or replace package registrar_pkg as
procedure enroll_student(p_student_id in number,
p_course_id in number, p_message out varchar2);
procedure enroll_student(p_student_id in number,
p_course_code in varchar2, p_message out varchar2);
procedure record_score(p_enrollment_id in number,
p_score in number, p_message out varchar2);
procedure recalculate_gpa(p_student_id in number,
p_old_gpa out number, p_new_gpa out number);
procedure print_session_summary;
procedure reset_session;
end registrar_pkg;
/


-- =====================================================
-- 3.2 PACKAGE BODY AND PRIVATE ELEMENTS
-- =====================================================

create or replace package body registrar_pkg as

-- Private session variables

v_enrolled number := 0;
v_enroll_rejected number := 0;
v_scores_saved number := 0;
v_scores_rejected number := 0;
v_gpa_updated number := 0;
v_session_start timestamp;
v_semester courses.semester%type;


-- =====================================================
-- Function: can_enroll (private)
-- Purpose: check student enrollment eligibility
-- Parameters: p_student_id in, p_course_id in
-- Rules: R1, R2, R3, R4
-- =====================================================

function can_enroll(
p_student_id in number,
p_course_id in number)
return varchar2
is
v_status students.status%type;
v_gpa number;
v_count number;
v_course_code courses.course_code%type;
begin

-- Check if student exists

begin
select status, gpa into v_status, v_gpa
from students where student_id = p_student_id;

exception
when no_data_found then
return 'STUDENT NOT FOUND';
end;

-- R1: student must be active

if v_status is null
or v_status <> reg_constants_pkg.c_student_active then
return 'STUDENT NOT ACTIVE';
end if;

-- Check if course exists

begin
select course_code into v_course_code from courses
where course_id = p_course_id;

exception
when no_data_found then
return 'COURSE NOT FOUND';
end;

-- R2: prevent duplicate enrollment

select count(*) into v_count from enrollments
where student_id = p_student_id
and course_id = p_course_id;

if v_count > 0 then
return 'ALREADY ENROLLED';
end if;

-- R3: check course capacity

if reg_util_pkg.seats_left(p_course_id) <= 0 then
return 'COURSE FULL';
end if;

-- R4: check gpa for 500-level courses

if to_number(regexp_substr(v_course_code, '[0-9]+'))
>= reg_constants_pkg.c_course_level_500 then

if nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 then
return 'GPA TOO LOW';
end if;

end if;

return 'OK';

end can_enroll;


-- =====================================================
-- Procedure: log_action (private)
-- Purpose: record activities in registrar_log
-- Parameters: p_action in, p_student_id in,
--             p_course_id in, p_details in
-- Rules: R8, R9
-- =====================================================

procedure log_action(
p_action in varchar2,
p_student_id in number,
p_course_id in number,
p_details in varchar2)
is
begin

insert into registrar_log
(log_id, action, student_id, course_id,
details, logged_by, logged_at)
values
(registrar_log_seq.nextval, p_action,
p_student_id, p_course_id, p_details, user, sysdate);

end log_action;


-- =====================================================
-- 3.3 PUBLIC PROCEDURES
-- =====================================================


-- =====================================================
-- Procedure: enroll_student (version 1)
-- Purpose: enroll a student using course id
-- Parameters: p_student_id in, p_course_id in,
--             p_message out
-- Rules: R1, R2, R3, R4, R8, R9
-- =====================================================

procedure enroll_student(
p_student_id in number,
p_course_id in number,
p_message out varchar2)
is
v_result varchar2(100);
v_course_code courses.course_code%type;
begin

v_result := can_enroll(p_student_id, p_course_id);

if v_result <> 'OK' then

p_message := 'Rejected: ' || v_result;
v_enroll_rejected := v_enroll_rejected + 1;

log_action(reg_constants_pkg.c_log_enroll_rejected,
p_student_id, p_course_id, p_message);

return;
end if;

select course_code into v_course_code from courses
where course_id = p_course_id;

insert into enrollments
(enrollment_id, student_id, course_id,
enrollment_date, grade, score, status)
values
(enrollment_seq.nextval, p_student_id, p_course_id,
sysdate, null, null,
reg_constants_pkg.c_enrollment_active);

p_message := 'Enrolled: ' ||
reg_util_pkg.student_name(p_student_id) ||
' in ' || v_course_code || ' (' || v_semester || ')';

v_enrolled := v_enrolled + 1;

log_action(reg_constants_pkg.c_log_enroll,
p_student_id, p_course_id, p_message);

end enroll_student;


-- =====================================================
-- Procedure: enroll_student (version 2)
-- Purpose: enroll a student using course code
-- Parameters: p_student_id in, p_course_code in,
--             p_message out
-- Rules: R1, R2, R3, R4, R8, R9
-- =====================================================

procedure enroll_student(
p_student_id in number,
p_course_code in varchar2,
p_message out varchar2)
is
v_course_id number;
begin

begin
select course_id into v_course_id from courses
where course_code = upper(trim(p_course_code));

exception
when no_data_found then

p_message := 'Rejected: COURSE NOT FOUND';
v_enroll_rejected := v_enroll_rejected + 1;

log_action(reg_constants_pkg.c_log_enroll_rejected,
p_student_id, null, p_message);

return;
end;

-- Call the first version using course id

enroll_student(p_student_id, v_course_id, p_message);

end enroll_student;


-- =====================================================
-- Procedure: record_score
-- Purpose: record and round a student score
-- Parameters: p_enrollment_id in, p_score in,
--             p_message out
-- Rules: R5, R6, R8, R9
-- =====================================================

procedure record_score(
p_enrollment_id in number,
p_score in number,
p_message out varchar2)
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
when no_data_found then

log_action(reg_constants_pkg.c_log_score_rejected,
null, null, 'enrollment id not found: ' || p_enrollment_id);

p_message := 'Rejected: Enrollment not found';
v_scores_rejected := v_scores_rejected + 1;

return;
end;

-- R5: validate score range

if p_score < reg_constants_pkg.c_min_score
or p_score > reg_constants_pkg.c_max_score
or p_score is null then

log_action(reg_constants_pkg.c_log_score_rejected,
v_student_id, v_course_id, 'invalid score: ' || p_score);

p_message := 'Rejected: Score must be between 0 and 100';
v_scores_rejected := v_scores_rejected + 1;

else

-- R5 and R6: round score and calculate grade

v_new_score := reg_util_pkg.round_score(p_score);

update enrollments
set score = v_new_score,
grade = reg_util_pkg.letter_grade(v_new_score)
where enrollment_id = p_enrollment_id;

log_action(reg_constants_pkg.c_log_score,
v_student_id, v_course_id,
'old score: ' || nvl(to_char(v_old_score), 'null') ||
', new score: ' || to_char(v_new_score));

p_message := 'Score saved: ' || v_new_score ||
' (' || reg_util_pkg.letter_grade(v_new_score) || ')';

v_scores_saved := v_scores_saved + 1;

end if;

end record_score;


-- =====================================================
-- Procedure: recalculate_gpa
-- Purpose: recalculate and update student gpa
-- Parameters: p_student_id in,
--             p_old_gpa out, p_new_gpa out
-- Rules: R7, R8, R9
-- =====================================================

procedure recalculate_gpa(
p_student_id in number,
p_old_gpa out number,
p_new_gpa out number)
is
v_average number;
begin

select gpa into p_old_gpa from students
where student_id = p_student_id;

-- R7: calculate average of graded scores

select avg(score) into v_average from enrollments
where student_id = p_student_id
and score is not null;

if v_average is null then

p_new_gpa := p_old_gpa;

else

p_new_gpa := round(least(
v_average / reg_constants_pkg.c_gpa_divisor,
reg_constants_pkg.c_max_gpa), 2);

if p_old_gpa is null or p_old_gpa <> p_new_gpa then

update students set gpa = p_new_gpa
where student_id = p_student_id;

log_action(reg_constants_pkg.c_log_gpa_update,
p_student_id, null,
'old gpa: ' || nvl(to_char(p_old_gpa), 'null') ||
', new gpa: ' || to_char(p_new_gpa));

v_gpa_updated := v_gpa_updated + 1;

end if;
end if;

exception
when no_data_found then
p_old_gpa := null;
p_new_gpa := null;

end recalculate_gpa;


-- =====================================================
-- 3.4 SESSION STATE AND INITIALIZATION
-- =====================================================


-- =====================================================
-- Procedure: print_session_summary
-- Purpose: display session activity counters
-- Parameters: none
-- Rule: R9
-- =====================================================

procedure print_session_summary
is
begin

dbms_output.put_line('--- session summary ---');
dbms_output.put_line('Session started: ' || v_session_start);
dbms_output.put_line('Enrolled: ' || v_enrolled);
dbms_output.put_line('Rejected: ' || v_enroll_rejected);
dbms_output.put_line('Scores saved: ' || v_scores_saved);
dbms_output.put_line('Scores rejected: ' || v_scores_rejected);
dbms_output.put_line('GPA updates: ' || v_gpa_updated);

end print_session_summary;


-- =====================================================
-- Procedure: reset_session
-- Purpose: reset all session counters to zero
-- Parameters: none
-- Rule: R9
-- =====================================================

procedure reset_session
is
begin

v_enrolled := 0;
v_enroll_rejected := 0;
v_scores_saved := 0;
v_scores_rejected := 0;
v_gpa_updated := 0;

end reset_session;


-- =====================================================
-- Package initialization
-- Purpose: record session start and semester
-- Executes once when the package is first used
-- in a database session
-- =====================================================

begin
v_session_start := systimestamp;
select max(semester) into v_semester from courses;
dbms_output.put_line('registrar_pkg loaded for ' || v_semester);
end registrar_pkg;
/

-- =====================================================
-- PACKAGE COMPILATION VERIFICATION
-- =====================================================

show errors package registrar_pkg;
show errors package body registrar_pkg;

select object_name, object_type, status from user_objects
where object_name = 'REGISTRAR_PKG';


-- =====================================================
-- SESSION INITIALIZATION TEST
-- =====================================================

set serveroutput on;

-- First call in a fresh session
begin
registrar_pkg.print_session_summary;
end;
/
-- Second call in the same session
begin
registrar_pkg.print_session_summary;
end;
/