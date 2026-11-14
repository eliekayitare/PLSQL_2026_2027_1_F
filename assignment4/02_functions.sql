-- =====================================================================
-- Assignment 4 - Phase 1: Helper functions
-- Author : isingizwe hugue christopher   ID:28541
-- =====================================================================
set serveroutput on

/* ===============================================
FUNCTION: fn_letter_grade
Purpose: converts a score to a letter grade
Params : p_score IN NUMBER
Returns: VARCHAR2 (A-F), or NULL when p_score is NULL
Rules  : R6
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace function fn_letter_grade (
  p_score in number
) return varchar2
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
end fn_letter_grade;
/



/* ===============================================
FUNCTION: fn_student_name
Purpose: returns the first and last name of a student
Params : p_student_id IN students.student_id%TYPE
Returns: VARCHAR2 ('First Last'), or 'Unknown student' if the ID does not exist
Rules  : none (helper)
Author :isingizwe hugue christopher   ID:28541
=============================================== */
create or replace function fn_student_name (
  p_student_id in students.student_id%type
) return varchar2
is
  v_first students.first_name%type;
  v_last  students.last_name%type;
begin
  select first_name, last_name
  into   v_first, v_last
  from   students
  where  student_id = p_student_id;

  return v_first || ' ' || v_last;
exception
  when no_data_found then
    return 'Unknown student';
end fn_student_name;
/




/* ===============================================
FUNCTION: fn_seats_left
Purpose: seats still available in a course
Params : p_course_id IN courses.course_id%TYPE
Returns: NUMBER (max_students minus Active enrollments),
         or NULL if the course does not exist
Rules  : R3
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace function fn_seats_left (
  p_course_id in courses.course_id%type
) return number
is
  v_max    courses.max_students%type;
  v_active number;
begin
  select max_students
  into   v_max
  from   courses
  where  course_id = p_course_id;

  select count(*)
  into   v_active
  from   enrollments
  where  course_id = p_course_id
  and    status    = 'Active';

  return v_max - v_active;
exception
  when no_data_found then
    return null;
end fn_seats_left;
/





/* ===============================================
FUNCTION: fn_student_average
Purpose: average of a student's graded scores
Params : p_student_id IN students.student_id%TYPE
Returns: NUMBER (2 decimal places), or NULL if nothing is graded
Rules  : R7 (input of the GPA calculation)
Author :isingizwe hugue christopher   ID:28541
=============================================== */
create or replace function fn_student_average (
  p_student_id in students.student_id%type
) return number
is
  v_avg number;
begin
  select round(avg(score), 2)
  into   v_avg
  from   enrollments
  where  student_id = p_student_id
  and    score is not null;

  return v_avg;
end fn_student_average;
/





/* ===============================================
FUNCTION: fn_can_enroll
Purpose: decides whether a student may enroll in a course
Params : p_student_id IN students.student_id%TYPE
         p_course_id  IN courses.course_id%TYPE
Returns: VARCHAR2: 'OK' or the first failing rule, checked in order:
         'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
         'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
Rules  : R1, R2, R3, R4
Author : isingizwe hugue christopher   ID:28541
=============================================== */
create or replace function fn_can_enroll (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type
) return varchar2
is
  v_status   students.status%type;
  v_gpa      students.gpa%type;
  v_code     courses.course_code%type;
  v_existing number;
  v_seats    number;
begin
  begin
    select status, gpa
    into   v_status, v_gpa
    from   students
    where  student_id = p_student_id;
  exception
    when no_data_found then
      return 'STUDENT NOT FOUND';
  end;

  if v_status is null or v_status <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;

  begin
    select course_code
    into   v_code
    from   courses
    where  course_id = p_course_id;
  exception
    when no_data_found then
      return 'COURSE NOT FOUND';
  end;

  select count(*)
  into   v_existing
  from   enrollments
  where  student_id = p_student_id
  and    course_id  = p_course_id;

  if v_existing > 0 then
    return 'ALREADY ENROLLED';
  end if;

  v_seats := fn_seats_left(p_course_id);
  if v_seats is not null and v_seats <= 0 then
    return 'COURSE FULL';
  end if;

  if to_number(regexp_substr(v_code, '[0-9]')) = 5
     and nvl(v_gpa, 0) < 3.0 then
    return 'GPA TOO LOW';
  end if;

  return 'OK';
end fn_can_enroll;
/


-- ---------- Proof: every function called from SQL on real rows ----------
select enrollment_id, score, fn_letter_grade(score) as letter
from   enrollments
order by enrollment_id;

select student_id, fn_student_name(student_id) as full_name
from   students
order by student_id;

select course_code, max_students, fn_seats_left(course_id) as seats_left
from   courses
order by course_code;

select student_id, fn_student_average(student_id) as avg_score
from   students
order by student_id;

select student_id, fn_can_enroll(student_id, 101) as verdict
from   students
order by student_id;

select fn_can_enroll(1001, 101) as t2_dup,
       fn_can_enroll(9999, 101) as t6_no_student,
       fn_can_enroll(1030, 999) as t7_no_course,
       fn_student_name(99999)   as unknown_name,
       fn_letter_grade(null)    as null_grade
from   dual;

select fn_letter_grade(89.99) as b, fn_letter_grade(90) as a, fn_letter_grade(59.5) as f
from   dual;

