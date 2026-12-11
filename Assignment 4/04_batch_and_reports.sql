/*
task 3.1: recalculate gpa for all active students
*/
-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates GPAs for eligible active students
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed OUT NUMBER,
--           p_unchanged OUT NUMBER
-- Returns : None (counts through OUT parameters)
-- Rules   : R7, R8
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

create or replace procedure pr_recalculate_all_gpas (
p_min_graded in number default 1,
p_changed out number,
p_unchanged out number
)
is
cursor c_students is
select s.student_id,
 count(e.score) as graded_count
from students s
left join enrollments e
on s.student_id = e.student_id
 where upper(trim(s.status)) = 'ACTIVE'
group by s.student_id;
v_old_gpa students.gpa%type;
v_new_gpa students.gpa%type;
begin
p_changed := 0;
p_unchanged := 0;
for r in c_students loop
if r.graded_count >= p_min_graded then
 pr_recalculate_gpa(
 r.student_id,
 v_old_gpa,
 v_new_gpa
    );
if nvl(v_old_gpa, -1) <> nvl(v_new_gpa, -1) then
p_changed := p_changed + 1;
else
 p_unchanged := p_unchanged + 1;
end if;
 end if;
end loop;
end;
/

set serveroutput on;

declare
v_changed number;
v_unchanged number;
begin
-- test 1: use default minimum
 pr_recalculate_all_gpas(
p_changed => v_changed,
p_unchanged => v_unchanged
);
dbms_output.put_line('Default minimum:');
dbms_output.put_line('Changed: ' || v_changed);
dbms_output.put_line('Unchanged: ' || v_unchanged);
    -- test 2: minimum of 3 graded courses
pr_recalculate_all_gpas(
p_min_graded => 3,
 p_changed => v_changed,
p_unchanged => v_unchanged
);

 dbms_output.put_line('Minimum graded courses = 3:');
dbms_output.put_line('Changed: ' || v_changed);
dbms_output.put_line('Unchanged: ' || v_unchanged);
end;
/



--3.2

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : displays course details, grades and department totals
-- Params  : p_department IN VARCHAR2 DEFAULT NULL
-- Returns : None (report through DBMS_OUTPUT)
-- Rules   : R3, R6
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================


CREATE OR REPLACE PROCEDURE pr_course_report (
 p_department IN VARCHAR2 DEFAULT NULL
)
IS
CURSOR c_courses IS
SELECT course_id, course_code, course_name,
instructor, department
FROM courses
WHERE p_department IS NULL
 OR UPPER(department) = UPPER(p_department)
ORDER BY course_code;

CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
SELECT score, grade
FROM enrollments
WHERE course_id = p_course_id;
 v_course_id courses.course_id%TYPE;
v_course_code courses.course_code%TYPE;
v_course_name courses.course_name%TYPE;
v_instructor courses.instructor%TYPE;
v_course_department courses.department%TYPE;
v_score enrollments.score%TYPE;
v_grade enrollments.grade%TYPE;
 v_seats NUMBER;
 v_graded NUMBER;
v_total_score NUMBER;
v_average NUMBER;

v_a NUMBER;
v_b NUMBER;
v_c NUMBER;
 v_d NUMBER;
v_f NUMBER;
 v_courses_total NUMBER := 0;
v_graded_total NUMBER := 0;
v_score_total NUMBER := 0;
 v_total_a NUMBER := 0;
v_total_b NUMBER := 0;
v_total_c NUMBER := 0;
v_total_d NUMBER := 0;
 v_total_f NUMBER := 0;
BEGIN
 DBMS_OUTPUT.PUT_LINE('======================================');
DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
 DBMS_OUTPUT.PUT_LINE('Department: ' || NVL(p_department, 'ALL DEPARTMENTS'));
DBMS_OUTPUT.PUT_LINE('======================================');

OPEN c_courses;
 LOOP
 FETCH c_courses INTO
 v_course_id, v_course_code, v_course_name,
v_instructor, v_course_department;
EXIT WHEN c_courses%NOTFOUND;
 v_courses_total := v_courses_total + 1;
v_graded := 0;
 v_total_score := 0;
v_a := 0;
 v_b := 0;
v_c := 0;
v_d := 0;
v_f := 0;
 v_seats := fn_seats_left(v_course_id);
OPEN c_enrollments(v_course_id);
LOOP
FETCH c_enrollments INTO v_score, v_grade;
EXIT WHEN c_enrollments%NOTFOUND;
IF v_score IS NOT NULL THEN
 v_graded := v_graded + 1;
v_total_score := v_total_score + v_score;
CASE v_grade
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
 WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
WHEN 'F' THEN v_f := v_f + 1;
 END CASE;
END IF;
END LOOP;
 CLOSE c_enrollments;
IF v_graded > 0 THEN
v_average := ROUND(v_total_score / v_graded, 2);
ELSE
v_average := NULL;
END IF;
v_graded_total := v_graded_total + v_graded;
v_score_total := v_score_total + v_total_score;
v_total_a := v_total_a + v_a;
v_total_b := v_total_b + v_b;
v_total_c := v_total_c + v_c;
v_total_d := v_total_d + v_d;
v_total_f := v_total_f + v_f;

DBMS_OUTPUT.PUT_LINE('--------------------------------------');
DBMS_OUTPUT.PUT_LINE('Course: ' || v_course_code || ' - ' || v_course_name);
DBMS_OUTPUT.PUT_LINE('Instructor: ' || v_instructor);
DBMS_OUTPUT.PUT_LINE('Seats left: ' || NVL(TO_CHAR(v_seats), 'N/A'));
DBMS_OUTPUT.PUT_LINE('Number graded: ' || v_graded);
DBMS_OUTPUT.PUT_LINE('Average score: ' || NVL(TO_CHAR(v_average), 'N/A'));
DBMS_OUTPUT.PUT_LINE(
'Grades: A=' || v_a ||
', B=' || v_b ||
', C=' || v_c ||
', D=' || v_d ||
', F=' || v_f
        );
 END LOOP;
CLOSE c_courses;

DBMS_OUTPUT.PUT_LINE('======================================');
DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL');
DBMS_OUTPUT.PUT_LINE('Total courses: ' || v_courses_total);
 DBMS_OUTPUT.PUT_LINE('Total graded: ' || v_graded_total);

IF v_graded_total > 0 THEN
DBMS_OUTPUT.PUT_LINE(
'Overall average: ' ||
 ROUND(v_score_total / v_graded_total, 2)
 );
ELSE
DBMS_OUTPUT.PUT_LINE('Overall average: N/A');
 END IF;
    DBMS_OUTPUT.PUT_LINE(
 'Grades: A=' || v_total_a ||
', B=' || v_total_b ||
', C=' || v_total_c ||
 ', D=' || v_total_d ||
 ', F=' || v_total_f
    );

    DBMS_OUTPUT.PUT_LINE('==================================');

END pr_course_report;
/

SET SERVEROUTPUT ON;
BEGIN
pr_course_report('Computer Science');
 pr_course_report(p_department => 'English');
pr_course_report();
END;
/
