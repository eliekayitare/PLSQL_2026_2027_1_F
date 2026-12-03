----==========================================================
----FILE   : 05_report_pkg_audit.sql
----Phase  : 4 (Audit report in report_pkg)
----Author : Nurssah Ufitinema | ID: 29584
----Run    : after 01 to 04
----==========================================================
SET SERVEROUTPUT ON;
----===========================================
----PACKAGE : report_pkg (specification)
----Purpose : tuition and student/course reports, and the new audit_report
----Phase : 4
----Rules : R7 (audit report)
----Author : Nurssah Ufitinema | ID: 29584
----===========================================
create or replace package report_pkg as
    function tuition_for_student(p_student_id number) return number;
    function tuition_for_credits(p_credits number) return number;
    procedure student_transcript(p_student_id number);
    procedure course_report(p_department varchar2 default null);
---- new: audit rows since p_since (default: today)
    procedure audit_report(p_since in timestamp default trunc(systimestamp));
end report_pkg;
/
----===========================================
----PACKAGE : report_pkg (body)
----Purpose : Assignment 5 procedures (same logic) and the new audit_report
----Phase : 4
----Rules : R7 (audit report)
----Author : Nurssah Ufitinema | ID: 29584
---===========================================
create or replace package body report_pkg as
function tuition_for_credits(p_credits number) return number is
begin
return p_credits * reg_constants_pkg.c_tuition_per_credit;
end tuition_for_credits;
function tuition_for_student(p_student_id number) return number is
v_credits number;
begin
select nvl(sum(courses.credits), 0) into v_credits
from students join enrollments on students.student_id = enrollments.student_id
join courses on enrollments.course_id = courses.course_id
where students.student_id = p_student_id and students.status = reg_constants_pkg.c_active_status
---- credits of the Active enrollments of an Active student
and enrollments.status = reg_constants_pkg.c_active_status;
return tuition_for_credits(v_credits);
end tuition_for_student;
procedure student_transcript(p_student_id number) is
v_name varchar2(100);
v_gpa number;
v_total_credits number := 0;
begin
select first_name || ' ' || last_name, gpa into v_name, v_gpa from students where student_id = p_student_id;
dbms_output.put_line('================================');
dbms_output.put_line('STUDENT TRANSCRIPT');
dbms_output.put_line('Student: ' || v_name);
dbms_output.put_line('Student ID: ' || p_student_id);
dbms_output.put_line('================================');
for r in (select courses.course_code, courses.course_name, courses.credits, enrollments.score, enrollments.grade
from enrollments join courses on enrollments.course_id = courses.course_id
where enrollments.student_id = p_student_id and enrollments.status = reg_constants_pkg.c_active_status
---- one line for each active course
order by courses.course_code) loop
dbms_output.put_line(r.course_code || ' - ' || r.course_name || ' | Credits: ' || r.credits ||
' | Score: ' || nvl(to_char(r.score), 'Not graded') || ' | Grade: ' || nvl(r.grade, 'Not graded'));
v_total_credits := v_total_credits + r.credits;
end loop;
dbms_output.put_line('--------------------------------');
dbms_output.put_line('GPA: ' || nvl(to_char(v_gpa), 'Not available'));
dbms_output.put_line('Total Credits: ' || v_total_credits);
dbms_output.put_line('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
dbms_output.put_line('================================');
exception
when no_data_found then dbms_output.put_line('Student not found: ' || p_student_id);
end student_transcript;
procedure course_report(p_department varchar2 default null) is
---- courses of the selected department
cursor c_courses is
select course_id, course_code, course_name, credits, department from courses
where p_department is null or upper(department) = upper(p_department) order by course_code;
---- all enrollments of one course
cursor c_enrollments(p_course_id number) is
select score from enrollments where course_id = p_course_id;
v_course c_courses%rowtype;
v_seats_left number;
v_a number;
v_b number;
v_c number;
v_d number;
v_f number;
v_ungraded number;
v_course_count number := 0;
begin
dbms_output.put_line('================================');
dbms_output.put_line('COURSE REPORT');
dbms_output.put_line('Department: ' || nvl(p_department, 'All Departments'));
dbms_output.put_line('================================');
open c_courses;
loop
fetch c_courses into v_course;
exit when c_courses%notfound;
v_course_count := v_course_count + 1;
---- reset the grade counters for each course
v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;
v_seats_left := reg_util_pkg.seats_left(v_course.course_id);
dbms_output.put_line('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
dbms_output.put_line('Credits: ' || v_course.credits);
dbms_output.put_line('Seats Left: ' || v_seats_left);
---- count the grades of this course
for r in c_enrollments(v_course.course_id) loop
if r.score is null then
v_ungraded := v_ungraded + 1;
else
case reg_util_pkg.letter_grade(r.score)
when 'A' then v_a := v_a + 1;
when 'B' then v_b := v_b + 1;
when 'C' then v_c := v_c + 1;
when 'D' then v_d := v_d + 1;
when 'F' then v_f := v_f + 1;
end case;
end if;
end loop;
dbms_output.put_line('Grade Distribution:');
dbms_output.put_line('A: ' || v_a);
dbms_output.put_line('B: ' || v_b);
dbms_output.put_line('C: ' || v_c);
dbms_output.put_line('D: ' || v_d);
dbms_output.put_line('F: ' || v_f);
dbms_output.put_line('Ungraded: ' || v_ungraded);
dbms_output.put_line('-------------------------------');
end loop;
close c_courses;
if v_course_count = 0 then dbms_output.put_line('No courses found.'); end if;
dbms_output.put_line('Total Courses: ' || v_course_count);
dbms_output.put_line('================================');
end course_report;
procedure audit_report(p_since in timestamp default trunc(systimestamp)) is
---- outer cursor: each enrollment with audit rows since p_since
cursor c_enrollments is
select enrollment_audit.enrollment_id,
max(students.first_name || ' ' || students.last_name) as student_name,
max(courses.course_code) as course_code
from enrollment_audit
left join students on students.student_id = enrollment_audit.student_id
left join courses on courses.course_id = enrollment_audit.course_id
where enrollment_audit.changed_at >= p_since
group by enrollment_audit.enrollment_id order by enrollment_audit.enrollment_id;
---- inner cursor with a parameter: the changes of one enrollment
cursor c_changes(p_enrollment_id number) is
select enrollment_audit.action, enrollment_audit.old_status, enrollment_audit.new_status,
enrollment_audit.old_score, enrollment_audit.new_score, enrollment_audit.old_grade,
enrollment_audit.new_grade, enrollment_audit.changed_by, enrollment_audit.changed_at
from enrollment_audit
where enrollment_audit.enrollment_id = p_enrollment_id and enrollment_audit.changed_at >= p_since
---- audit_id gives the order they happened
order by enrollment_audit.audit_id;
v_enrollment c_enrollments%rowtype;
v_enrollment_count number := 0;
v_inserts number := 0;
v_updates number := 0;
v_deletes number := 0;
begin
dbms_output.put_line('AUDIT REPORT since ' || to_char(p_since, 'DD-MON-YYYY HH24:MI:SS'));
---- explicit outer cursor: OPEN, FETCH, CLOSE
open c_enrollments;
loop
fetch c_enrollments into v_enrollment;
exit when c_enrollments%notfound;
v_enrollment_count := v_enrollment_count + 1;
dbms_output.put_line('Enrollment ' || v_enrollment.enrollment_id || ' | ' ||
nvl(v_enrollment.student_name, 'Unknown student') || ' | ' || nvl(v_enrollment.course_code, 'Unknown course'));
---- cursor FOR loop over the inner cursor
for r_change in c_changes(v_enrollment.enrollment_id) loop
dbms_output.put_line('  ' || r_change.action ||
' | status ' || nvl(r_change.old_status, 'NULL') || ' -> ' || nvl(r_change.new_status, 'NULL') ||
' | score ' || nvl(to_char(r_change.old_score), 'NULL') || ' -> ' || nvl(to_char(r_change.new_score), 'NULL') ||
' | grade ' || nvl(r_change.old_grade, 'NULL') || ' -> ' || nvl(r_change.new_grade, 'NULL') ||
' | by ' || r_change.changed_by || ' at ' || to_char(r_change.changed_at, 'HH24:MI:SS'));
---- CASE counts the inserts, updates and deletes
case r_change.action
when 'I' then v_inserts := v_inserts + 1;
when 'U' then v_updates := v_updates + 1;
when 'D' then v_deletes := v_deletes + 1;
else null;
end case;
end loop;
end loop;
close c_enrollments;
if v_enrollment_count = 0 then dbms_output.put_line('No audit rows found.'); end if;
dbms_output.put_line('Enrollments reported: ' || v_enrollment_count);
dbms_output.put_line('Inserts: ' || v_inserts || ' | Updates: ' || v_updates || ' | Deletes: ' || v_deletes);
end audit_report;
end report_pkg;
/
----both must be VALID
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'REPORT_PKG' ORDER BY object_type;
----===========================================
----TESTS for Phase 4 (all changes are undone with ROLLBACK at the end)
----===========================================
----Test 4.1: the old functions still work
SELECT report_pkg.tuition_for_student(1001) AS tuition_student_1001 FROM dual;
----Test 4.2: make some changes (insert, update, delete), then print the audit report
DECLARE
v_id NUMBER;
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 4.2: audit report with default p_since ---');
v_id := enrollment_seq.NEXTVAL;
---- one insert
INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1005, 103);
---- one update on the new enrollment
UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;
---- one update on an old enrollment
UPDATE enrollments SET score = score WHERE enrollment_id = 16;
---- one delete
DELETE FROM enrollments WHERE enrollment_id = v_id;
---- default p_since is the start of today
report_pkg.audit_report;
DBMS_OUTPUT.PUT_LINE('Expected: 2 enrollments, Inserts: 1 | Updates: 2 | Deletes: 1');
END;
/
----Test 4.3: a time in the future finds nothing
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Test 4.3: p_since in the future ---');
report_pkg.audit_report(SYSTIMESTAMP + INTERVAL '1' DAY);
END;
/
----undo every test change
ROLLBACK;