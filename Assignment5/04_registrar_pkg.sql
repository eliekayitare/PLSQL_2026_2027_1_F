-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1 to R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
set serveroutput on

-- specification: the public list
create or replace package registrar_pkg is
procedure enroll_student (p_student_id in number,
p_course_id in number,
p_message out varchar2);
procedure enroll_student (p_student_id in number,
p_course_code in varchar2,
p_message out varchar2);
procedure record_score (p_enrollment_id in number,
p_score in number,
p_message out varchar2);
procedure recalculate_gpa (p_student_id in number,
p_old_gpa out number,
p_new_gpa out number);
procedure print_session_summary;
procedure reset_session;
end registrar_pkg;
/

-- body: the private routines, the public procedures, the counters and the initialization
create or replace package body registrar_pkg is

-- private variables: the counters of the current session and the semester
v_enrolled number := 0;
v_rejected number := 0;
v_scores_saved number := 0;
v_scores_rejected number := 0;
v_gpa_updates number := 0;
v_session_start timestamp;
v_semester courses.semester%type;

-- ===========================================
-- log_action (private)
-- Purpose : writes one row to registrar_log
-- Parameters: p_action, p_student_id, p_course_id, p_details
-- Rule    : R8, there is no commit here (R9)
-- ===========================================
procedure log_action (p_action in varchar2,
p_student_id in number,
p_course_id in number,
p_details in varchar2) is
begin
insert into registrar_log (log_id, action, student_id, course_id, details)
values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, p_details);
end log_action;

-- ===========================================
-- can_enroll (private)
-- Purpose : gives 'OK' or the first rule that fails
-- Parameters: p_student_id, p_course_id
-- Rules   : R1, R2, R3, R4
-- ===========================================
function can_enroll (p_student_id in number, p_course_id in number)
return varchar2 is
v_status students.status%type;
v_gpa students.gpa%type;
v_code courses.course_code%type;
v_count number;
begin
begin
select status, gpa
into v_status, v_gpa
from students
where student_id = p_student_id;
exception
when no_data_found then
return 'STUDENT NOT FOUND';
end;

if v_status is null or v_status <> reg_constants_pkg.c_student_active then
return 'STUDENT NOT ACTIVE';
end if;

begin
select course_code
into v_code
from courses
where course_id = p_course_id;
exception
when no_data_found then
return 'COURSE NOT FOUND';
end;

select count(*)
into v_count
from enrollments
where student_id = p_student_id
and course_id = p_course_id;

if v_count > 0 then
return 'ALREADY ENROLLED';
end if;

if reg_util_pkg.seats_left(p_course_id) <= 0 then
return 'COURSE FULL';
end if;

if to_number(regexp_substr(v_code, '[0-9]+')) >= reg_constants_pkg.c_advanced_level
and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced then
return 'GPA TOO LOW';
end if;

return 'OK';
end can_enroll;

-- ===========================================
-- enroll_student (version 1, by course id)
-- Purpose : enrolls a student if can_enroll says OK, otherwise only logs the reason
-- Parameters: p_student_id, p_course_id, p_message (out)
-- Rules   : R1 to R4, R8, R9
-- ===========================================
procedure enroll_student (p_student_id in number,
p_course_id in number,
p_message out varchar2) is
v_result varchar2(50);
v_code courses.course_code%type;
begin
v_result := can_enroll(p_student_id, p_course_id);

if v_result = 'OK' then
insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate,
reg_constants_pkg.c_enrollment_active);

select course_code into v_code from courses where course_id = p_course_id;

log_action(reg_constants_pkg.c_action_enroll, p_student_id, p_course_id,
'Enrolled in ' || v_code);
v_enrolled := v_enrolled + 1;
p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
|| ' in ' || v_code || ' (' || v_semester || ')';
else
log_action(reg_constants_pkg.c_action_enroll_rejected, p_student_id, p_course_id, v_result);
v_rejected := v_rejected + 1;
p_message := 'Rejected: ' || v_result;
end if;
end enroll_student;

-- ===========================================
-- enroll_student (version 2, by course code)
-- Purpose : finds the course id from the code, then calls version 1
-- Parameters: p_student_id, p_course_code, p_message (out)
-- Rule    : the enrollment logic exists only once, in version 1
-- ===========================================
procedure enroll_student (p_student_id in number,
p_course_code in varchar2,
p_message out varchar2) is
v_course_id courses.course_id%type;
begin
begin
select course_id
into v_course_id
from courses
where course_code = p_course_code;
exception
when no_data_found then
v_course_id := null;
end;

-- a null id makes can_enroll answer 'COURSE NOT FOUND'
enroll_student(p_student_id, v_course_id, p_message);
end enroll_student;

-- ===========================================
-- record_score
-- Purpose : checks, rounds and saves a score with its letter grade
-- Parameters: p_enrollment_id, p_score, p_message (out)
-- Rules   : R5, R6, R8, R9
-- ===========================================
procedure record_score (p_enrollment_id in number,
p_score in number,
p_message out varchar2) is
v_score number;
v_old number;
v_student number;
v_course number;
v_grade varchar2(2);
begin
-- max gives null (not an error) when the enrollment does not exist
select max(score), max(student_id), max(course_id)
into v_old, v_student, v_course
from enrollments
where enrollment_id = p_enrollment_id;

if p_score is null
or p_score < reg_constants_pkg.c_min_score
or p_score > reg_constants_pkg.c_max_score then
log_action(reg_constants_pkg.c_action_score_rejected, v_student, v_course,
'Enrollment ' || p_enrollment_id || ': score ' || p_score
|| ' is not between ' || reg_constants_pkg.c_min_score
|| ' and ' || reg_constants_pkg.c_max_score);
v_scores_rejected := v_scores_rejected + 1;
p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_min_score
|| ' and ' || reg_constants_pkg.c_max_score;
else
v_score := reg_util_pkg.round_score(p_score);
v_grade := reg_util_pkg.letter_grade(v_score);

update enrollments
set score = v_score,
grade = v_grade
where enrollment_id = p_enrollment_id;

if sql%rowcount = 0 then
log_action(reg_constants_pkg.c_action_score_rejected, v_student, v_course,
'Enrollment ' || p_enrollment_id || ' not found');
v_scores_rejected := v_scores_rejected + 1;
p_message := 'Rejected: enrollment not found';
else
log_action(reg_constants_pkg.c_action_score, v_student, v_course,
'Old score: ' || nvl(to_char(v_old), 'none') || ', new score: ' || v_score);
v_scores_saved := v_scores_saved + 1;
p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
end if;
end if;
end record_score;

-- ===========================================
-- recalculate_gpa
-- Purpose : works out the gpa again from the graded scores
-- Parameters: p_student_id, p_old_gpa (out), p_new_gpa (out)
-- Rules   : R7, R8, R9
-- ===========================================
procedure recalculate_gpa (p_student_id in number,
p_old_gpa out number,
p_new_gpa out number) is
v_avg number;
begin
select gpa
into p_old_gpa
from students
where student_id = p_student_id;

select round(avg(score), 2)
into v_avg
from enrollments
where student_id = p_student_id
and score is not null;

if v_avg is null then
-- nothing is graded: both values are the current gpa and nothing changes
p_new_gpa := p_old_gpa;
else
p_new_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
reg_constants_pkg.c_gpa_max);

if p_new_gpa <> p_old_gpa then
update students
set gpa = p_new_gpa
where student_id = p_student_id;

log_action(reg_constants_pkg.c_action_gpa_update, p_student_id, null,
'Old GPA: ' || p_old_gpa || ', new GPA: ' || p_new_gpa);
v_gpa_updates := v_gpa_updates + 1;
end if;
end if;
exception
when no_data_found then
p_old_gpa := null;
p_new_gpa := null;
end recalculate_gpa;

-- ===========================================
-- print_session_summary
-- Purpose : prints the counters of this session and its start time
-- ===========================================
procedure print_session_summary is
begin
dbms_output.put_line('Session started: ' || to_char(v_session_start, 'YYYY-MM-DD HH24:MI:SS'));
dbms_output.put_line('Enrolled: ' || v_enrolled);
dbms_output.put_line('Rejected: ' || v_rejected);
dbms_output.put_line('Scores saved: ' || v_scores_saved);
dbms_output.put_line('Scores rejected: ' || v_scores_rejected);
dbms_output.put_line('GPA updates: ' || v_gpa_updates);
end print_session_summary;

-- ===========================================
-- reset_session
-- Purpose : sets all the counters back to zero
-- ===========================================
procedure reset_session is
begin
v_enrolled := 0;
v_rejected := 0;
v_scores_saved := 0;
v_scores_rejected := 0;
v_gpa_updates := 0;
end reset_session;

-- initialization section: runs once, the first time the package is used in a session
begin
v_session_start := systimestamp;

select max(semester)
into v_semester
from courses;

dbms_output.put_line('registrar_pkg loaded for ' || v_semester);
end registrar_pkg;
/