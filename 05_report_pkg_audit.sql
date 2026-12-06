-- ===========================================
-- PACKAGE : report_pkg (assignment 6 version)
-- Purpose : tuition and printed reports, with the new audit_report
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- The four routines of assignment 5 are the same, audit_report is new
-- ===========================================
set serveroutput on
set linesize 200
set pagesize 100

-- specification: the public list
create or replace package report_pkg is
function tuition_for_student (p_student_id in number) return number;
function tuition_for_credits (p_credits in number) return number;
procedure student_transcript (p_student_id in number);
procedure course_report (p_department in varchar2 default null);
-- assignment 6: the report of the audit trail since a moment (the default is today)
procedure audit_report (p_since in timestamp default trunc(systimestamp));

end report_pkg;
/

-- body: the code of the functions and the reports
create or replace package body report_pkg is

-- ===========================================
-- tuition_for_credits
-- Purpose : tuition for a number of credits
-- Parameter: p_credits, the number of credits
-- Rule    : R10, the rate comes from reg_constants_pkg
-- ===========================================
function tuition_for_credits (p_credits in number) return number is
begin
return nvl(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
end tuition_for_credits;

-- ===========================================
-- tuition_for_student
-- Purpose : tuition of a student, counted over the Active enrollments
-- Parameter: p_student_id, the student id
-- Rule    : R10, it calls tuition_for_credits
-- ===========================================
function tuition_for_student (p_student_id in number) return number is
v_credits number;
begin
select sum(c.credits)
into v_credits
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = p_student_id
and e.status = reg_constants_pkg.c_enrollment_active;

return tuition_for_credits(v_credits);
end tuition_for_student;

-- ===========================================
-- student_transcript
-- Purpose : prints one line per course of the student, then the gpa,
--           the total credits and the tuition
-- Parameter: p_student_id, the student id
-- ===========================================
procedure student_transcript (p_student_id in number) is
v_gpa students.gpa%type;
v_credits number := 0;
v_score_text varchar2(12);
v_grade varchar2(2);
begin
select gpa
into v_gpa
from students
where student_id = p_student_id;

dbms_output.put_line('===== Transcript: ' || reg_util_pkg.student_name(p_student_id) || ' =====');

for r in (select c.course_code, c.course_name, c.credits, e.score, e.status
from enrollments e
join courses c on c.course_id = e.course_id
where e.student_id = p_student_id
order by c.course_code)
loop
if r.score is null then
v_score_text := 'Not graded';
v_grade := '-';
else
v_score_text := to_char(r.score);
v_grade := reg_util_pkg.letter_grade(r.score);
end if;

dbms_output.put_line(rpad(r.course_code, 8) || rpad(r.course_name, 32)
|| rpad(r.credits || ' cr', 6) || rpad(v_score_text, 12) || v_grade);

if r.status = reg_constants_pkg.c_enrollment_active then
v_credits := v_credits + r.credits;
end if;
end loop;

dbms_output.put_line('GPA: ' || to_char(v_gpa, 'FM0.00'));
dbms_output.put_line('Total credits: ' || v_credits);
dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
exception
when no_data_found then
dbms_output.put_line('Student ' || p_student_id || ' not found');
end student_transcript;

-- ===========================================
-- course_report
-- Purpose : prints every course of a department (all when null) with its
--           seats left and its grade distribution
-- Parameter: p_department, the department or null
-- ===========================================
procedure course_report (p_department in varchar2 default null) is
cursor c_courses is
select course_id, course_code, course_name, instructor
from courses
where p_department is null
or department = p_department
order by course_code;

cursor c_enr (p_course_id number) is
select score
from enrollments
where course_id = p_course_id;

v_course c_courses%rowtype;
v_graded number;
v_sum number;
v_a number;
v_b number;
v_c number;
v_d number;
v_f number;
v_avg_text varchar2(10);
v_courses number := 0;
v_tot_graded number := 0;
v_tot_sum number := 0;
begin
dbms_output.put_line('===== Course report: ' || nvl(p_department, 'All departments') || ' =====');

open c_courses;
loop
fetch c_courses into v_course;
exit when c_courses%notfound;

v_graded := 0;
v_sum := 0;
v_a := 0;
v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;

for e in c_enr(v_course.course_id) loop
if e.score is not null then
v_graded := v_graded + 1;
v_sum := v_sum + e.score;
end if;
v_a := v_a + case when reg_util_pkg.letter_grade(e.score) = 'A' then 1 else 0 end;
v_b := v_b + case when reg_util_pkg.letter_grade(e.score) = 'B' then 1 else 0 end;
v_c := v_c + case when reg_util_pkg.letter_grade(e.score) = 'C' then 1 else 0 end;
v_d := v_d + case when reg_util_pkg.letter_grade(e.score) = 'D' then 1 else 0 end;
v_f := v_f + case when reg_util_pkg.letter_grade(e.score) = 'F' then 1 else 0 end;
end loop;

if v_graded > 0 then
v_avg_text := to_char(round(v_sum / v_graded, 2));
else
v_avg_text := 'none';
end if;

dbms_output.put_line(v_course.course_code || ' - ' || v_course.course_name);
dbms_output.put_line('  Instructor: ' || v_course.instructor
|| ' | Seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
|| ' | Graded: ' || v_graded
|| ' | Average: ' || v_avg_text);
dbms_output.put_line('  Grades -> A: ' || v_a || '  B: ' || v_b || '  C: ' || v_c
|| '  D: ' || v_d || '  F: ' || v_f);

v_courses := v_courses + 1;
v_tot_graded := v_tot_graded + v_graded;
v_tot_sum := v_tot_sum + v_sum;
end loop;
close c_courses;

if v_tot_graded > 0 then
v_avg_text := to_char(round(v_tot_sum / v_tot_graded, 2));
else
v_avg_text := 'none';
end if;

dbms_output.put_line('TOTAL ' || nvl(p_department, 'All departments') || ': ' || v_courses
|| ' courses, ' || v_tot_graded || ' graded scores, average ' || v_avg_text);
end course_report;

-- ===========================================
-- audit_report (assignment 6)
-- Purpose : prints every enrollment that has audit rows since p_since,
--           then one line per change, then the totals
-- Parameter: p_since, the start moment (default: the start of today)
-- ===========================================
procedure audit_report (p_since in timestamp default trunc(systimestamp)) is
-- outer cursor: the distinct enrollments with audit rows since p_since
-- the audit row has the student and the course, so a deleted enrollment can still be reported
cursor c_enr is
select distinct a.enrollment_id, a.student_id, a.course_id
from enrollment_audit a
where a.changed_at >= p_since
order by a.enrollment_id;

-- inner cursor with a parameter: the audit rows of one enrollment, in the order they happened
cursor c_audit (p_enrollment_id number) is
select action, old_status, new_status, old_score, new_score,
old_grade, new_grade, changed_by, changed_at
from enrollment_audit
where enrollment_id = p_enrollment_id
and changed_at >= p_since
order by audit_id;

v_enr c_enr%rowtype;
v_code courses.course_code%type;
v_enrollments number := 0;
v_inserts number := 0;
v_updates number := 0;
v_deletes number := 0;
begin
dbms_output.put_line('===== Audit report since ' || to_char(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' =====');

open c_enr;
loop
fetch c_enr into v_enr;
exit when c_enr%notfound;

-- the course code, or ? when the course does not exist
begin
select course_code into v_code from courses where course_id = v_enr.course_id;
exception
when no_data_found then
v_code := '?';
end;

dbms_output.put_line('Enrollment ' || v_enr.enrollment_id || ' | '
|| reg_util_pkg.student_name(v_enr.student_id) || ' | ' || v_code);
v_enrollments := v_enrollments + 1;

for r in c_audit(v_enr.enrollment_id) loop
dbms_output.put_line('  ' || r.action
|| ' | status ' || nvl(r.old_status, '-') || ' -> ' || nvl(r.new_status, '-')
|| ' | score ' || nvl(to_char(r.old_score), '-') || ' -> ' || nvl(to_char(r.new_score), '-')
|| ' | grade ' || nvl(r.old_grade, '-') || ' -> ' || nvl(r.new_grade, '-')
|| ' | by ' || r.changed_by || ' at ' || to_char(r.changed_at, 'HH24:MI:SS'));

-- count each kind of change with a case
v_inserts := v_inserts + case when r.action = 'I' then 1 else 0 end;
v_updates := v_updates + case when r.action = 'U' then 1 else 0 end;
v_deletes := v_deletes + case when r.action = 'D' then 1 else 0 end;
end loop;
end loop;
close c_enr;

if v_enrollments = 0 then
dbms_output.put_line('No audit rows since ' || to_char(p_since, 'YYYY-MM-DD HH24:MI:SS'));
else
dbms_output.put_line('TOTAL: ' || v_enrollments || ' enrollments, ' || v_inserts || ' inserts, '
|| v_updates || ' updates, ' || v_deletes || ' deletes');
end if;
end audit_report;

end report_pkg;
/


-- ===========================================
-- TEST 4.1: audit_report on a few plain sql changes, then rollback
-- ===========================================
-- a new enrollment with a score (insert and update)
insert into enrollments (enrollment_id, student_id, course_id)
values (enrollment_seq.nextval, 1010, 103);

update enrollments
set score = 87.3
where enrollment_id = (select max(enrollment_id) from enrollments where student_id = 1010 and course_id = 103);

-- the grade of enrollment 16 is repaired by the trigger (B becomes C)
update enrollments set score = 78.5 where enrollment_id = 16;

-- the cascade drops the Active enrollment of student 1049
update students set status = 'Suspended' where student_id = 1049;

-- a delete
delete from enrollments where enrollment_id = 75;

begin
report_pkg.audit_report;
end;
/

-- the same report with a start moment in the future: nothing is reported
begin
report_pkg.audit_report(systimestamp + interval '1' day);
end;
/

rollback;

-- proof: the audit rows are gone with the rollback
select count(*) as audit_rows_now from enrollment_audit;