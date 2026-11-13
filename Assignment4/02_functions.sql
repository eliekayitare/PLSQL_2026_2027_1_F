
-- =========================================================
-- Function: fn_letter_grade
-- Purpose: Converts a student's score into a letter grade.
-- Parameter: p_score IN NUMBER
-- Return: VARCHAR2 (A, B, C, D, F, or NULL)
-- Rules: R6 - Letter grades are based on score thresholds.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace function fn_letter_grade( p_score in number)
return varchar2 is
begin
if p_score is null then return null;
elsif p_score >= 90 then return 'A';
elsif p_score >= 80 then return 'B';
elsif p_score >= 70 then return 'C';
elsif p_score >= 60 then return 'D';
else return 'F';
end if;
end fn_letter_grade;
/

-- TEST 1: fn_letter_grade

select
fn_letter_grade(95) as grade_95,
fn_letter_grade(85) as grade_85,
fn_letter_grade(75) as grade_75,
fn_letter_grade(65) as grade_65,
fn_letter_grade(45) as grade_45,
fn_letter_grade(null) as grade_null
from dual;


-- =========================================================
-- Function: fn_student_name
-- Purpose: Returns a student's full name using their ID.
-- Parameter: p_student_id IN NUMBER
-- Return: VARCHAR2 (student's full name or Unknown student)
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace function fn_student_name(p_student_id in number)
return varchar2 is
v_full_name varchar2(101);
begin
select first_name || ' ' || last_name into v_full_name
from students
where student_id = p_student_id;

return v_full_name;
exception
when no_data_found then return 'Unknown student';
end fn_student_name;
/

-- TEST 2: fn_student_name

select
fn_student_name(1050) as existing_student,
fn_student_name(9999) as missing_student
from dual;



-- =========================================================
-- Function: fn_seats_left
-- Purpose: Returns the number of available seats in a course.
-- Parameter: p_course_id IN NUMBER
-- Return: NUMBER (available seats, or NULL if course missing)
-- Rules: R3 - Course capacity must not be exceeded.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace function fn_seats_left(p_course_id in number)
return number is
v_max_students courses.max_students%type;
v_active_count number;
begin
select max_students into v_max_students
from courses
where course_id = p_course_id;
select count(*) into v_active_count
from enrollments
where course_id = p_course_id and status = 'Active';

return v_max_students - v_active_count;
exception
when no_data_found then return null;
end fn_seats_left;
/

-- TEST 3: fn_seats_left

select
fn_seats_left(101) as seats_left,
fn_seats_left(9999) as missing_course
from dual;



-- =========================================================
-- Function: fn_student_average
-- Purpose: Calculates a student's average graded score.
-- Parameter: p_student_id IN NUMBER
-- Return: NUMBER (average rounded to 2 decimal places)
-- Rules: R7 - Letter grades are based on score thresholds.
-- Author  : Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace function fn_student_average(p_student_id in number)
return number is
v_average number;
begin
select round(avg(score), 2) into v_average
from enrollments
where student_id = p_student_id and score is not null;
return v_average;
end fn_student_average;
/

-- TEST 4: fn_student_average

select
fn_student_average(1050) as student_average,
fn_student_average(9999) as no_grades_average
from dual;


-- =========================================================
-- Function: fn_can_enroll
-- Purpose: Checks whether a student can enroll in a course.
-- Parameters:
--   p_student_id IN NUMBER
--   p_course_id IN NUMBER
-- Return: VARCHAR2 (OK or the first failure reason)
-- Rules:
--   R1 - Only Active students can enroll.
--   R2 - A student cannot enroll in the same course twice.
--   R3 - Course capacity must not be exceeded.
--   R4 - 500-level courses require a GPA of at least 3.0.
-- Author: Umuhire Sangwa Thania | ID: 29314
-- =========================================================

create or replace function fn_can_enroll(p_student_id in number, p_course_id in number)
return varchar2 is
v_student_count number;
v_course_count number;
v_existing_count number;

v_student_status students.status%type;
v_student_gpa students.gpa%type;
v_course_code courses.course_code%type;
begin
-- Check 1: Does the student exist?
select count(*) into v_student_count
from students
where student_id = p_student_id;

if v_student_count = 0 then return 'STUDENT NOT FOUND';
end if;
-- Check 2: Is the student Active?
select status, gpa into v_student_status, v_student_gpa
from students
where student_id = p_student_id;

if v_student_status <> 'Active' or v_student_status is null then
return 'STUDENT NOT ACTIVE';
end if;

-- Check 3: Does the course exist?
select count(*) into v_course_count
from courses
where course_id = p_course_id;

if v_course_count = 0 then return 'COURSE NOT FOUND';
end if;

select course_code into v_course_code
from courses
where course_id = p_course_id;
-- Check 4: Is the student already enrolled?
select count(*) into v_existing_count
from enrollments
where student_id = p_student_id and course_id = p_course_id;

if v_existing_count > 0 then return 'ALREADY ENROLLED';
end if;
-- Check 5: Is the course full?
if fn_seats_left(p_course_id) <= 0 then return 'COURSE FULL';
end if;
-- Check 6: Does a 500-level course require a higher GPA?
if to_number(regexp_substr(v_course_code, '[0-9]+'))
between 500 and 599
and nvl(v_student_gpa, 0) < 3.0 then return 'GPA TOO LOW';
end if;

-- All checks passed.
return 'OK';
end fn_can_enroll;
/

-- TEST 5: fn_can_enroll

select
fn_can_enroll(1010, 103) as valid_enrollment,
fn_can_enroll(9999, 101) as missing_student,
fn_can_enroll(1010, 9999) as missing_course,
fn_can_enroll(1010, 110) as low_gpa,
fn_can_enroll(1001, 110) as eligible_500_level,
fn_can_enroll(1049, 104) as duplicate_enrollment
from dual;
