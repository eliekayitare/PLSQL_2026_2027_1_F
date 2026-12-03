-- PHASE 4:report_pkg, Reports and Tuition
  
create or replace package report_pkg as 
function tuition_for_student( p_student_id in students.student_id%TYPE ) return number;
function tuition_for_credits( p_credits in number ) return number;
procedure student_transcript( p_student_id in students.student_id%type);
procedure course_report( p_department in varchar2 default null);
PROCEDURE audit_report(p_report_date IN DATE);
end report_pkg;
/

create or replace package body report_pkg as

-- 1. Tuition based on credits
function tuition_for_credits( p_credits in number ) return number is
begin
return NVL(p_credits, 0) *
reg_constants_pkg.c_tuition_per_credit;
end tuition_for_credits;

-- 2. Tuition for a student (Active enrollments only)
function tuition_for_student( p_student_id in students.student_id%type) return number
is v_total_credits number := 0;
begin
select nvl(sum(c.credits), 0) into v_total_credits from enrollments e join courses c on c.course_id = e.course_id
where e.student_id = p_student_id and e.status = reg_constants_pkg.c_enrollments_active;

return tuition_for_credits(v_total_credits);
end tuition_for_student;


-- 3. Student transcript
procedure student_transcript( p_student_id IN students.student_id%type ) is
v_name varchar2(200);
v_gpa students.gpa%type;
v_total_credits number := 0;

cursor c_transcript is
select c.course_code, c.course_name, c.credits, e.score
from enrollments e join courses c
on c.course_id = e.course_id where e.student_id = p_student_id
order by c.course_code;

begin
select first_name || ' ' || last_name, gpa into v_name, v_gpa from students
where student_id = p_student_id;

dbms_output.put_line('STUDENT TRANSCRIPT');
dbms_output.put_line('Student: ' || v_name);

for r in c_transcript loop
dbms_output.put_line(r.course_code || ' - ' || r.course_name || ' | Credits: ' || r.credits ||
' | Score: ' || NVL(TO_CHAR(r.score), 'Not graded') || ' | Grade: ' || NVL(reg_util_pkg.letter_grade(r.score), 'Not graded') );
v_total_credits := v_total_credits + r.credits;
end loop;

dbms_output.put_line('GPA: ' || NVL(TO_CHAR(v_gpa), 'N/A'));
dbms_output.put_line('Total credits: ' || v_total_credits);
dbms_output.put_line( 'Tuition: ' || reg_util_pkg.format_rwf( tuition_for_student(p_student_id)) );

exception
when no_data_found then
dbms_output.put_line('Student not found.');
end student_transcript;

-- 4. Course report
procedure course_report( p_department in varchar2 default null) is
cursor c_courses(p_dept varchar2) is
select course_id, course_code, course_name, department from courses where p_dept is null or department = p_dept
order by course_code;

cursor c_enrollments(p_course_id courses.course_id%type) is
select score from enrollments where course_id = p_course_id;

v_course courses%ROWTYPE;
v_a number;
v_b number;
v_c number;
v_d number;
v_f number;
v_ungraded number;
v_grade varchar2(1);

begin
dbms_output.put_line('COURSE REPORT');
dbms_output.put_line( 'Department: ' || NVL(p_department, 'All Departments') );

open c_courses(p_department);
loop
fetch c_courses into
v_course.course_id,
v_course.course_code,
v_course.course_name,
v_course.department;

exit when c_courses%NOTFOUND;
v_a := 0;
v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;
v_ungraded := 0;

dbms_output.put_line('--------------------------------');
dbms_output.put_line( v_course.course_code || ' - ' || v_course.course_name);
dbms_output.put_line( 'Seats left: ' || reg_util_pkg.seats_left(v_course.course_id));

for e in c_enrollments(v_course.course_id) loop
v_grade := reg_util_pkg.letter_grade(e.score);

if e.score is null then
v_ungraded := v_ungraded + 1;
elsif v_grade = 'A' then
v_a := v_a + 1;
elsif v_grade = 'B' then
v_b := v_b + 1;
elsif v_grade = 'C' then
v_c := v_c + 1;
elsif v_grade = 'D' then
v_d := v_d + 1;
elsif v_grade = 'F' then
v_f := v_f + 1;
end if;
end loop;

dbms_output.put_line( 'Grades: A=' || v_a || ', B=' || v_b || ', C=' || v_c || ', D=' || v_d || ', F=' || v_f ||', Ungraded=' || v_ungraded);
end loop;

close c_courses;
exception
when others then
if c_courses%ISOPEN then
close c_courses;
end if;
raise;
end course_report;
-- 5. Audit report
PROCEDURE audit_report(p_report_date IN DATE) IS

    v_inserted NUMBER := 0;
    v_updated NUMBER := 0;
    v_deleted NUMBER := 0;

BEGIN
SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)INTO v_inserted, v_updated, v_deleted
FROM enrollment_audit WHERE TRUNC(changed_at) = TRUNC(p_report_date);
DBMS_OUTPUT.PUT_LINE('========== AUDIT REPORT ==========');
DBMS_OUTPUT.PUT_LINE('Report Date: ' || TO_CHAR(p_report_date, 'DD-MON-YYYY'));
DBMS_OUTPUT.PUT_LINE('Insertions: ' || v_inserted);
DBMS_OUTPUT.PUT_LINE('Updates: ' || v_updated);
DBMS_OUTPUT.PUT_LINE('Deletions: ' || v_deleted);
DBMS_OUTPUT.PUT_LINE('Total Audit Records: ' ||(v_inserted + v_updated + v_deleted));
DBMS_OUTPUT.PUT_LINE('==================================');

END audit_report;

end report_pkg;
/
  
-- verify package valid
SET SERVEROUTPUT ON;

begin
report_pkg.student_transcript(1001);
report_pkg.course_report('Computer Science');
end;
/
   
   ROLLBACK;
