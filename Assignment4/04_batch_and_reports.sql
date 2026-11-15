
-- ==============================================================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose: batch recalculates GPAs for active students meeting minimum graded courses threshold
-- Params : p_min_graded IN NUMBER DEFAULT 1, p_changed OUT NUMBER, p_unchanged OUT NUMBER
-- Rules : R7, R8
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_recalculate_all_gpas(p_min_graded in number default 1, p_changed out number, p_unchanged out number) is
v_old number;
v_new number;
v_graded_count number;
begin
p_changed := 0;
p_unchanged := 0;
for r in (select student_id from students where status = 'Active') loop
select count(*) into v_graded_count from enrollments where student_id = r.student_id and score is not null;
if v_graded_count >= p_min_graded then
pr_recalculate_gpa(r.student_id, v_old, v_new);
if v_old != v_new then
p_changed := p_changed + 1;
else
p_unchanged := p_unchanged + 1;
end if;
end if;
end loop;
end pr_recalculate_all_gpas;
/
set serveroutput on;
declare
v_changed number;
v_unchanged number;
begin
-- Example A: Calling with default parameters (p_min_graded = 1)
pr_recalculate_all_gpas(
p_changed => v_changed,
p_unchanged => v_unchanged
);
dbms_output.put_line('Default (min graded 1) - Changed: ' || v_changed || ', Unchanged: ' || v_unchanged);

-- Example B: Calling using named notation (p_min_graded => 3)
pr_recalculate_all_gpas(
p_min_graded => 3,
p_changed => v_changed,
p_unchanged => v_unchanged
);
dbms_output.put_line('Named notation (min graded 3) - Changed: ' || v_changed || ', Unchanged: ' || v_unchanged);
end;
/

-- ==============================================================================
-- PROCEDURE: pr_course_report
-- Purpose: generates course enrollment and grade distribution reports by department
-- Params : p_department IN VARCHAR2 DEFAULT NULL
-- Rules : R3, R6
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace procedure pr_course_report(p_department in varchar2 default null) is
cursor c_courses is select course_id, course_code, course_name, instructor from courses where p_department is null or department = p_department;
cursor c_enrollments(cp_course_id number) is select score from enrollments where course_id = cp_course_id and status = 'Active';
v_seats number;
v_graded_count number;
v_score_sum number;
v_avg_score number;
v_a number;
v_b number;
v_c number;
v_d number;
v_f number;
v_total_courses number := 0;
begin
dbms_output.put_line('========================================');
dbms_output.put_line('          COURSE REPORT                 ');
dbms_output.put_line('========================================');
for r_c in c_courses loop
v_seats := fn_seats_left(r_c.course_id);
v_graded_count := 0;
v_score_sum := 0;
v_a := 0;
v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;
for r_e in c_enrollments(r_c.course_id) loop
if r_e.score is not null then
v_graded_count := v_graded_count + 1;
v_score_sum := v_score_sum + r_e.score;
if r_e.score >= 90 then v_a := v_a + 1;
elsif r_e.score >= 80 then v_b := v_b + 1;
elsif r_e.score >= 70 then v_c := v_c + 1;
elsif r_e.score >= 60 then v_d := v_d + 1;
else v_f := v_f + 1;
end if;
end if;
end loop;
if v_graded_count > 0 then
v_avg_score := round(v_score_sum / v_graded_count, 2);
else
v_avg_score := null;
end if;
v_total_courses := v_total_courses + 1;

-- Print course report summary line
dbms_output.put_line('Course: ' || r_c.course_code || ' - ' || r_c.course_name);
dbms_output.put_line('Instructor: ' || r_c.instructor || ' | Seats Left: ' || v_seats);
dbms_output.put_line('Avg Score: ' || nvl(to_char(v_avg_score), 'N/A') || ' | Graded Students: ' || v_graded_count);
dbms_output.put_line('Grades -> A:' || v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f);
dbms_output.put_line('----------------------------------------');
end loop;
dbms_output.put_line('Total Courses Reported: ' || v_total_courses);
end pr_course_report;
/
set serveroutput on;
begin
  pr_course_report('Computer Science');
end;
/