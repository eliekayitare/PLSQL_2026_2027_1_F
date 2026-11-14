-- ===========================================
-- FUNCTION:fn_letter_grade
-- Purpose : Gives a letter grade based on the student's score.
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL if the score is NULL
-- Rules   : R6
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
--Phase 1: Helper Functions
-- function1: fn_letter_grade
set SERVEROUTPUT on;
create or replace function fn_letter_grade(p_score in  NUMBER) return varchar2 is 
begin
if p_score is  null then
return null;
elsif p_score>=90 then
return'A';
elsif p_score>=80 then
return 'B';
elsif p_score>=70 then
return 'C';
elsif p_score>=60 then
return 'D';
else
return 'F';
end if;
end;
/
---test for fn_letter_grade
SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE('Score 95: ' || fn_letter_grade(95));
    DBMS_OUTPUT.PUT_LINE('Score 85: ' || fn_letter_grade(85));
    DBMS_OUTPUT.PUT_LINE('Score 75: ' || fn_letter_grade(75));
    DBMS_OUTPUT.PUT_LINE('Score 65: ' || fn_letter_grade(65));
    DBMS_OUTPUT.PUT_LINE('Score 50: ' || fn_letter_grade(50));
    DBMS_OUTPUT.PUT_LINE('Score NULL: ' || NVL(fn_letter_grade(NULL), 'NULL'));
END;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : Gets the full name of a student using their ID.
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 (student's full name or 'Unknown student')
-- Rules   : None
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
-- function2:fn_student_name 
create or replace function fn_student_name(p_student_id in students.student_id%type ) return  VARCHAR2 is
v_first_name students.first_name%type;
v_last_name students.last_name%type;
begin
select first_name,last_name into v_first_name,v_last_name from students where student_id=p_student_id;
return v_first_name||' '||v_last_name ;
EXCEPTION when  NO_DATA_FOUND THEN
return'Unknown student';
end;
/

-- Testing fn_student_name
SELECT
    fn_student_name(1005) AS student_name,
    fn_student_name(9999) AS unknown_student
FROM dual;


-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : Calculates the number of seats left in a course.
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (seats left), or NULL if the course does not exist
-- Rules   : R3
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
---function3:fn_seats_left
create or replace function fn_seats_left(p_course_id in courses.course_id%type)return NUMBER is
v_max_students courses.max_students%type;
v_number_of_active number;
v_result number;
begin
select max_students into v_max_students  from courses where course_id=p_course_id;
select count(*)  into v_number_of_active from enrollments where course_id=p_course_id and status='Active';
v_result:=v_max_students - v_number_of_active;
return v_result;
EXCEPTION when  NO_DATA_FOUND THEN
return null;
end;
/

---Testing fn_seats_left
SELECT
    fn_seats_left(101) AS course_101,
    fn_seats_left(102) AS course_102,
    fn_seats_left(9999) AS invalid_course
FROM dual;


-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : Calculates the average score of a student's graded courses.
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (average score), or NULL if no course is graded
-- Rules   : R7
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
---function4:fn_student_average 
create or replace function fn_student_average (p_student_id in students.student_id%type)return NUMBER  is
v_average number;
begin
select round(avg(score),2) into v_average from enrollments where student_id=p_student_id and score is not null;
return v_average;
end;
/

SET SERVEROUTPUT ON;
---testing for fn_student_average
BEGIN
DBMS_OUTPUT.PUT_LINE('Student 1001 Average: ' || NVL(TO_CHAR(fn_student_average(1001)), 'NULL') );
DBMS_OUTPUT.PUT_LINE('Student 1002 Average: ' || NVL(TO_CHAR(fn_student_average(1002)), 'NULL'));
DBMS_OUTPUT.PUT_LINE('Student 9999 Average: ' || NVL(TO_CHAR(fn_student_average(9999)), 'NULL'));
END;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : Checks if a student is allowed to enroll in a course.
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 ('OK' or the reason enrollment is rejected)
-- Rules   : R1, R2, R3, R4
-- Author  : Nurssah Ufitinema | ID: 29584
-- ===========================================
---function5:fn_can_enroll
create or replace function fn_can_enroll(p_student_id in students.student_id%type,p_course_id
in courses.course_id%type) return varchar2 is
v_status students.status%type;
v_course_code courses.course_code%type;
v_gpa students.gpa%type;
v_enrolled number;
begin
begin
select status,gpa into v_status, v_gpa  from students where student_id=p_student_id;
EXCEPTION when  NO_DATA_FOUND THEN
return'STUDENT NOT FOUND';
end;
begin
if  v_status is null or v_status!='Active' then
return'STUDENT NOT ACTIVE';
end if;
end;
begin
select course_code into v_course_code from courses where course_id=p_course_id;
EXCEPTION when  NO_DATA_FOUND THEN
return 'COURSE NOT FOUND';
end;
begin
select count(*) into v_enrolled  from enrollments where course_id=p_course_id and student_id=p_student_id;
if v_enrolled >0 then
return 'ALREADY ENROLLED';
end if;
end;
begin
if fn_seats_left(p_course_id)<=0 then
return'COURSE FULL';
end if;
end;
begin
if REGEXP_LIKE(v_course_code,'^[A-Z]+5') and (v_gpa is null or v_gpa<3.0)then
return 'GPA TOO LOW';
end if;
return 'OK';
end;
end;
/

SET SERVEROUTPUT ON;
----testing for fn_can_enroll function
BEGIN
DBMS_OUTPUT.PUT_LINE('Active student: ' || fn_can_enroll(1001, 101));
DBMS_OUTPUT.PUT_LINE('Student not found: ' || fn_can_enroll(9999, 101));
DBMS_OUTPUT.PUT_LINE('Course not found: ' || fn_can_enroll(1001, 9999));
END;
/

select enrollments.enrollment_id,fn_student_name(enrollments.student_id) as student_name,
fn_student_average(enrollments.student_id) as student_average,
fn_letter_grade(enrollments.score) as letter_grade,
fn_seats_left(enrollments.course_id) as seats_left,
fn_can_enroll(enrollments.student_id,enrollments.course_id) as can_enroll from enrollments;







