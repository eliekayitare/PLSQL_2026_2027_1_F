
-- ==============================================================================
-- FUNCTION: fn_letter_grade
-- Purpose: converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns: VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules : R6
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace function fn_letter_grade(p_score number) return varchar2 is
begin
if p_score is null then
return null;
elsif p_score >= 90 then
return 'A';
elsif p_score >= 80 then
return 'B';
elsif p_score >= 70 then
return 'C';
elsif p_score >= 60 then
return 'D';
else
return 'F';
end if;
end fn_letter_grade;
/
select score, fn_letter_grade(score) as letter from enrollments;

-- ==============================================================================
-- FUNCTION: fn_student_name
-- Purpose: returns full student name or 'Unknown student' if ID does not exist
-- Params : p_student_id IN NUMBER
-- Returns: VARCHAR2
-- Rules : None
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace function fn_student_name(p_student_id number) return varchar2 is
v_name varchar2(100);
begin
select first_name || ' ' || last_name into v_name from students where student_id = p_student_id;
return v_name;
exception
when no_data_found then
return 'Unknown student';
end fn_student_name;
/

select student_id, first_name, last_name, fn_student_name(student_id) as full_name from students;
-- ==============================================================================
-- FUNCTION: fn_seats_left
-- Purpose: calculates remaining active seats in a course
-- Params : p_course_id IN NUMBER
-- Returns: NUMBER
-- Rules : R3
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace function fn_seats_left(p_course_id number) return number is
v_max number;
v_active number;
begin
select max_students into v_max from courses where course_id = p_course_id;
select count(*) into v_active from enrollments where course_id = p_course_id and status = 'Active';
return v_max - v_active;
exception
when no_data_found then
return null;
end fn_seats_left;
/
select course_code, course_name, fn_seats_left(course_id) as seats_remaining from courses
-- ==============================================================================
-- FUNCTION: fn_student_average
-- Purpose: computes student average score across graded courses
-- Params : p_student_id IN NUMBER
-- Returns: NUMBER
-- Rules : R7
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace function fn_student_average(p_student_id number) return number is
v_avg number;
begin
select round(avg(score), 2) into v_avg from enrollments where student_id = p_student_id and score is not null;
return v_avg;
exception
when no_data_found then
return null;
end fn_student_average;
/

select student_id, first_name, last_name, fn_student_average(student_id) as avg_score from students
-- ==============================================================================
-- FUNCTION: fn_can_enroll
-- Purpose: validates enrollment preconditions against rules R1 to R4
-- Params : p_student_id IN NUMBER, p_course_id IN NUMBER
-- Returns: VARCHAR2
-- Rules : R1, R2, R3, R4
-- Author : MARARA Ishimwe  ID: 20251SEN045
-- ==============================================================================
create or replace function fn_can_enroll(p_student_id number, p_course_id number) return varchar2 is
v_status students.status%type;
v_dummy number;
v_seats number;
v_gpa students.gpa%type;
v_course_code courses.course_code%type;
begin
begin
select status, gpa into v_status, v_gpa from students where student_id = p_student_id;
exception
when no_data_found then
return 'STUDENT NOT FOUND';
end;
if v_status != 'Active' then
return 'STUDENT NOT ACTIVE';
end if;
begin
select course_code into v_course_code from courses where course_id = p_course_id;
exception
when no_data_found then
return 'COURSE NOT FOUND';
end;
begin
select 1 into v_dummy from enrollments where student_id = p_student_id and course_id = p_course_id and status = 'Active';
return 'ALREADY ENROLLED';
exception
when no_data_found then
null;
end;
v_seats := fn_seats_left(p_course_id);
if v_seats is not null and v_seats <= 0 then
return 'COURSE FULL';
end if;
if substr(v_course_code, instr(v_course_code, ' ') + 1, 1) = '5' or substr(v_course_code, 3, 1) = '5' then
if v_gpa < 3.0 then
return 'GPA TOO LOW';
end if;
end if;
return 'OK';
end fn_can_enroll;
/

select s.student_id, c.course_id, fn_can_enroll(s.student_id, c.course_id) as enrollment_status from students s, courses c