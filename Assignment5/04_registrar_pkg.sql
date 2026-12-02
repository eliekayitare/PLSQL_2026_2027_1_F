-- =====================================================================
-- assignment 5 - registrar module 2.0
-- script  : 04_registrar_pkg.sql                 (phase 3)
-- =====================================================================

-- ===========================================
-- package : registrar_pkg
-- purpose : enrollment, scores and gpa (r1-r9)
-- public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- private : can_enroll, log_action, student_average,
--           session counters, session start time, current semester
-- Author  : MARARA Ishimwe | ID: 20251SEN045
-- ===========================================
create or replace package registrar_pkg is

procedure enroll_student (p_student_id  in  number,
p_course_id   in  number,
p_message     out varchar2);

procedure enroll_student (p_student_id  in  number,
p_course_code in  varchar2,
p_message     out varchar2);

procedure record_score   (p_enrollment_id in  number,
p_score         in  number,
p_message       out varchar2);

procedure recalculate_gpa (p_student_id in  number,
p_old_gpa    out number,
p_new_gpa    out number);

procedure print_session_summary;

procedure reset_session;

end registrar_pkg;
/

create or replace package body registrar_pkg is

-- =========================================================
-- private state (session-level, not visible outside the body)
-- =========================================================
g_enrolled        pls_integer := 0;
g_rejected        pls_integer := 0;
g_scores_saved    pls_integer := 0;
g_scores_rejected pls_integer := 0;
g_gpa_updates     pls_integer := 0;
g_session_start   timestamp;
g_semester        courses.semester%type;

-- =========================================================
-- private: log_action
-- purpose : write one row to registrar_log (r8)
-- params  : p_action in, p_student_id in,
--           p_course_id in default null, p_details in default null
-- rules   : r8, r9 (no commit)
-- =========================================================
procedure log_action (p_action     in registrar_log.action%type,
p_student_id in registrar_log.student_id%type,
p_course_id  in registrar_log.course_id%type default null,
p_details    in registrar_log.details%type   default null) is
begin
insert into registrar_log (log_id, action, student_id, course_id,
details, logged_by, logged_at)
values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
substr(p_details, 1, 400), user, sysdate);
end log_action;

-- =========================================================
-- private: can_enroll
-- purpose : 'ok' or the first rule that fails
-- params  : p_student_id in, p_course_id in
-- returns : varchar2
-- rules   : r1, r2, r3, r4
-- =========================================================
function can_enroll (p_student_id in students.student_id%type,
p_course_id  in courses.course_id%type) return varchar2 is
v_status      students.status%type;
v_gpa         students.gpa%type;
v_course_code courses.course_code%type;
v_count       number;
begin
-- student exists? / r1 active?
begin
select status, gpa into v_status, v_gpa
from students
where student_id = p_student_id;
exception
when no_data_found then
return 'STUDENT NOT FOUND';
end;

if nvl(v_status, 'x') <> reg_constants_pkg.c_status_active then
return 'STUDENT NOT ACTIVE';
end if;

-- course exists?
begin
select course_code into v_course_code
from courses
where course_id = p_course_id;
exception
when no_data_found then
return 'COURSE NOT FOUND';
end;

-- r2 already enrolled?
select count(*) into v_count
from enrollments
where student_id = p_student_id
and course_id  = p_course_id;

if v_count > 0 then
return 'ALREADY ENROLLED';
end if;

-- r3 capacity
if reg_util_pkg.seats_left(p_course_id) <= 0 then
return 'COURSE FULL';
end if;

-- r4 500-level courses need gpa >= 3.0
if regexp_substr(v_course_code, '[0-9]') = reg_constants_pkg.c_level_500_digit
and nvl(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 then
return 'GPA TOO LOW';
end if;

return 'OK';
end can_enroll;

-- =========================================================
-- private: student_average
-- purpose : average of the student's graded scores (2 dp), null if none
-- rules   : r7
-- =========================================================
function student_average (p_student_id in students.student_id%type) return number is
v_avg number;
begin
select round(avg(score), reg_constants_pkg.c_gpa_decimals)
into v_avg
from enrollments
where student_id = p_student_id
and score is not null;
return v_avg;
end student_average;

-- =========================================================
-- public: enroll_student (by course id)
-- purpose : enroll a student after checking r1-r4, log the result
-- params  : p_student_id in, p_course_id in, p_message out
-- rules   : r1-r4, r8, r9
-- =========================================================
procedure enroll_student (p_student_id in  number,
p_course_id  in  number,
p_message    out varchar2) is
v_result      varchar2(30);
v_course_code courses.course_code%type;
begin
v_result := can_enroll(p_student_id, p_course_id);

if v_result = 'OK' then
insert into enrollments (enrollment_id, student_id, course_id,
enrollment_date, status, grade, score)
values (enrollment_seq.nextval, p_student_id, p_course_id,
trunc(sysdate), reg_constants_pkg.c_status_active, null, null);

select course_code into v_course_code
from courses where course_id = p_course_id;

log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
'Enrolled in ' || v_course_code);
g_enrolled := g_enrolled + 1;

p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
|| ' in ' || v_course_code || ' (' || g_semester || ')';
else
log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
p_course_id, v_result);
g_rejected := g_rejected + 1;
p_message := 'Rejected: ' || v_result;
end if;
end enroll_student;

-- =========================================================
-- public: enroll_student (by course code)
-- purpose : find the course_id, then call the id version
-- params  : p_student_id in, p_course_code in, p_message out
-- rules   : r1-r4, r8, r9 (through the id version)
-- =========================================================
procedure enroll_student (p_student_id  in  number,
p_course_code in  varchar2,
p_message     out varchar2) is
v_course_id courses.course_id%type;
begin
select course_id into v_course_id
from courses
where upper(course_code) = upper(trim(p_course_code));

enroll_student(p_student_id, v_course_id, p_message);
exception
when no_data_found then
log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, null,
'COURSE NOT FOUND (' || p_course_code || ')');
g_rejected := g_rejected + 1;
p_message := 'Rejected: COURSE NOT FOUND';
end enroll_student;

-- =========================================================
-- public: record_score
-- purpose : validate, round and save a score + derived grade
-- params  : p_enrollment_id in, p_score in, p_message out
-- rules   : r5, r6, r8, r9
-- =========================================================
procedure record_score (p_enrollment_id in  number,
p_score         in  number,
p_message       out varchar2) is
v_old_score  enrollments.score%type;
v_student_id enrollments.student_id%type;
v_course_id  enrollments.course_id%type;
v_new_score  enrollments.score%type;
v_grade      enrollments.grade%type;
begin
-- read the current row (nulls if the enrollment does not exist)
begin
select score, student_id, course_id
into v_old_score, v_student_id, v_course_id
from enrollments
where enrollment_id = p_enrollment_id;
exception
when no_data_found then null;
end;

-- r5 range check
if p_score is null
or p_score < reg_constants_pkg.c_score_min
or p_score > reg_constants_pkg.c_score_max then
log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
'Enrollment ' || p_enrollment_id || ': invalid score '
|| nvl(to_char(p_score), 'NULL'));
g_scores_rejected := g_scores_rejected + 1;
p_message := 'Rejected: score ' || nvl(to_char(p_score), 'NULL')
|| ' is outside ' || reg_constants_pkg.c_score_min
|| ' to ' || reg_constants_pkg.c_score_max || ', score unchanged';
return;
end if;

v_new_score := reg_util_pkg.round_score(p_score);
v_grade     := reg_util_pkg.letter_grade(v_new_score);

update enrollments
set score = v_new_score,
grade = v_grade
where enrollment_id = p_enrollment_id;

if sql%rowcount = 0 then
log_action(reg_constants_pkg.c_act_score_rejected, null, null,
'Enrollment ' || p_enrollment_id || ' not found');
g_scores_rejected := g_scores_rejected + 1;
p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
else
log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
'Enrollment ' || p_enrollment_id || ': score '
|| nvl(to_char(v_old_score), 'NULL') || ' -> ' || v_new_score);
g_scores_saved := g_scores_saved + 1;
p_message := 'Score saved: ' || v_new_score || ' (' || v_grade || ')';
end if;
end record_score;

-- =========================================================
-- public: recalculate_gpa
-- purpose : gpa = average / 25, 2 dp, max 4.00 (r7)
-- params  : p_student_id in, p_old_gpa out, p_new_gpa out
-- rules   : r7, r8, r9
-- =========================================================
procedure recalculate_gpa (p_student_id in  number,
p_old_gpa    out number,
p_new_gpa    out number) is
v_avg number;
begin
select gpa into p_old_gpa
from students
where student_id = p_student_id;

v_avg := student_average(p_student_id);

if v_avg is null then              -- nothing graded: no change
p_new_gpa := p_old_gpa;
return;
end if;

p_new_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor,
reg_constants_pkg.c_gpa_decimals),
reg_constants_pkg.c_gpa_max);

if p_old_gpa is null or p_new_gpa <> p_old_gpa then
update students
set gpa = p_new_gpa
where student_id = p_student_id;

log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, null,
'GPA ' || nvl(to_char(p_old_gpa, 'FM0.00'), 'NULL')
|| ' -> ' || to_char(p_new_gpa, 'FM0.00'));
g_gpa_updates := g_gpa_updates + 1;
end if;
exception
when no_data_found then            -- unknown student
p_old_gpa := null;
p_new_gpa := null;
end recalculate_gpa;

-- =========================================================
-- public: print_session_summary
-- purpose : print the session counters and the start time
-- =========================================================
procedure print_session_summary is
begin
dbms_output.put_line('--- Registrar session summary ---');
dbms_output.put_line('Session started : '
|| to_char(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
dbms_output.put_line('Semester        : ' || g_semester);
dbms_output.put_line('Enrolled        : ' || g_enrolled);
dbms_output.put_line('Rejected        : ' || g_rejected);
dbms_output.put_line('Scores saved    : ' || g_scores_saved);
dbms_output.put_line('Scores rejected : ' || g_scores_rejected);
dbms_output.put_line('GPA updates     : ' || g_gpa_updates);
end print_session_summary;

-- =========================================================
-- public: reset_session
-- purpose : set all counters back to zero
-- =========================================================
procedure reset_session is
begin
g_enrolled        := 0;
g_rejected        := 0;
g_scores_saved    := 0;
g_scores_rejected := 0;
g_gpa_updates     := 0;
end reset_session;

-- =========================================================
-- initialization section
-- runs once per session, the first time anything in the
-- package is referenced.
-- =========================================================
begin
g_session_start := systimestamp;

-- current semester = the semester used by most courses
begin
select semester into g_semester
from (select semester, count(*) as n
from courses
where semester is not null
group by semester
order by n desc, semester desc)
where rownum = 1;
exception
when no_data_found then
g_semester := null;
end;

dbms_output.put_line('registrar_pkg loaded for ' || nvl(g_semester, 'unknown semester'));
end registrar_pkg;
/


set serveroutput on
begin
registrar_pkg.print_session_summary;   -- first call: 'loaded for ...' appears
registrar_pkg.print_session_summary;   -- second call: no 'loaded' message
end;
/