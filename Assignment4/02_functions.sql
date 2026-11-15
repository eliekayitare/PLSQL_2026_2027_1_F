-- =====================================================================
-- ASSIGNMENT 4 - REGISTRAR MODULE
-- Phase 1: Helper Functions
-- Student: Nyange Arnold | ID: 23094
-- File   : 02_functions.sql
-- =====================================================================

set serveroutput on
set define off

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace function fn_letter_grade (p_score in number)
return varchar2
is
begin
   if p_score is null then
      return null;
   end if;

   return case
             when p_score >= 90 then 'A'
             when p_score >= 80 then 'B'
             when p_score >= 70 then 'C'
             when p_score >= 60 then 'D'
             else 'F'
          end;
end;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' when the id does not exist
-- Rules   : none (support function)
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace function fn_student_name (p_student_id in students.student_id%type)
return varchar2
is
   v_name varchar2(101);
begin
   select first_name || ' ' || last_name
     into v_name
     from students
    where student_id = p_student_id;

   return v_name;
exception
   when no_data_found then
      return 'Unknown student';
end;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : returns the number of seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments), or NULL
--           when the course does not exist
-- Rules   : R3
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%type)
return number
is
   v_seats number;
begin
   select c.max_students
          - (select count(*)
               from enrollments e
              where e.course_id = c.course_id
                and e.status = 'Active')
     into v_seats
     from courses c
    where c.course_id = p_course_id;

   return v_seats;
exception
   when no_data_found then
      return null;
end;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : returns the average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals, or NULL when nothing is graded
-- Rules   : R7 (input for the GPA calculation)
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace function fn_student_average (p_student_id in students.student_id%type)
return number
is
   v_avg number;
begin
   select round(avg(score), 2)
     into v_avg
     from enrollments
    where student_id = p_student_id
      and score is not null;

   return v_avg;
end;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks the enrollment rules for a student and a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : 'OK' or the first rule that fails, in this order:
--           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
--           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- Rules   : R1, R2, R3, R4
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace function fn_can_enroll (
   p_student_id in students.student_id%type,
   p_course_id  in courses.course_id%type)
return varchar2
is
   v_status  students.status%type;
   v_gpa     students.gpa%type;
   v_count   number;
   v_seats   number;
   v_code    courses.course_code%type;
   v_digits  varchar2(10);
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

   if v_status <> 'Active' then
      return 'STUDENT NOT ACTIVE';
   end if;

   select count(*)
     into v_count
     from courses
    where course_id = p_course_id;

   if v_count = 0 then
      return 'COURSE NOT FOUND';
   end if;

   select count(*)
     into v_count
     from enrollments
    where student_id = p_student_id
      and course_id = p_course_id;

   if v_count > 0 then
      return 'ALREADY ENROLLED';
   end if;

   v_seats := fn_seats_left(p_course_id);

   if v_seats is null or v_seats <= 0 then
      return 'COURSE FULL';
   end if;

   select course_code
     into v_code
     from courses
    where course_id = p_course_id;

   v_digits := regexp_replace(v_code, '[^0-9]', '');

   if substr(v_digits, 1, 1) = '5' then
      if v_gpa is null or v_gpa < 3 then
         return 'GPA TOO LOW';
      end if;
   end if;

   return 'OK';
end;
/

-- ===========================================
-- PROOF QUERY: calls all five functions on real rows
-- ===========================================
prompt ===== PHASE 1: FUNCTIONS CALLED FROM SQL =====
select c.course_code,
       fn_seats_left(c.course_id) as seats_left,
       fn_student_name(s.student_id) as student_name,
       fn_letter_grade(e.score) as letter_grade,
       fn_student_average(s.student_id) as avg_score,
       fn_can_enroll(s.student_id, c.course_id) as can_enroll
from enrollments e
join students s on s.student_id = e.student_id
join courses  c on c.course_id  = e.course_id
where rownum <= 10;
