-- =========================================
-- SCRIPT  : 02_functions.sql
-- Purpose : five read-only helper functions
-- Author  : Shania Nyakare | ID: 29700
-- =========================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_letter_grade (p_score in number) return varchar2 is
begin
  return case
    when p_score is null then null
    when p_score >= 90 then 'A'
    when p_score >= 80 then 'B'
    when p_score >= 70 then 'C'
    when p_score >= 60 then 'D'
    else 'F'
  end;
end fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, 'Unknown student' if ID does not exist
-- Rules   : none
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_student_name (p_student_id in students.student_id%type) return varchar2 is
  v_name varchar2(100);
begin
  select first_name || ' ' || last_name into v_name
  from students
  where student_id = p_student_id;

  return v_name;
exception
  when no_data_found then
    return 'Unknown student';
end fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students - Active enrollments), NULL if course missing
-- Rules   : R3
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_seats_left (p_course_id in courses.course_id%type) return number is
  v_max  courses.max_students%type;
  v_used number;
begin
  begin
    select max_students into v_max
    from courses
    where course_id = p_course_id;
  exception
    when no_data_found then
      return null;
  end;

  select count(*) into v_used
  from enrollments
  where course_id = p_course_id and status = 'Active';

  return v_max - v_used;
end fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of the student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals), NULL if nothing is graded
-- Rules   : R7
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_student_average (p_student_id in students.student_id%type) return number is
  v_avg number;
begin
  select round(avg(score), 2) into v_avg
  from enrollments
  where student_id = p_student_id and score is not null;

  return v_avg;
end fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks enrollment rules in a fixed order
-- Params  : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK' or the first failed rule
-- Rules   : R1, R2, R3, R4
-- Author  : Shania Nyakare | ID: 29700
-- ===========================================
create or replace function fn_can_enroll (
  p_student_id in students.student_id%type,
  p_course_id  in courses.course_id%type
) return varchar2 is
  v_status students.status%type;
  v_gpa    students.gpa%type;
  v_code   courses.course_code%type;
  v_count  number;
begin
  begin
    select status, gpa into v_status, v_gpa
    from students
    where student_id = p_student_id;
  exception
    when no_data_found then
      return 'STUDENT NOT FOUND';
  end;

  if v_status <> 'Active' then
    return 'STUDENT NOT ACTIVE';
  end if;

  begin
    select course_code into v_code
    from courses
    where course_id = p_course_id;
  exception
    when no_data_found then
      return 'COURSE NOT FOUND';
  end;

  select count(*) into v_count
  from enrollments
  where student_id = p_student_id and course_id = p_course_id;

  if v_count > 0 then
    return 'ALREADY ENROLLED';
  end if;

  if fn_seats_left(p_course_id) <= 0 then
    return 'COURSE FULL';
  end if;

  if substr(regexp_substr(v_code, '[0-9]+'), 1, 1) = '5' and v_gpa < 3.0 then
    return 'GPA TOO LOW';
  end if;

  return 'OK';
end fn_can_enroll;
/
