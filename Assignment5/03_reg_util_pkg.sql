-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 2: reg_util_pkg (shared functions and overloading)
-- Student: Nyange Arnold | ID: 23094
-- File   : 03_reg_util_pkg.sql
-- =====================================================================

set serveroutput on
set define off
set linesize 200
set pagesize 100

column student_id format 9999
column student_name format a22
column name_from_parts format a22
column letter_grade format a12
column seats_by_id format 9999
column seats_by_code format 9999
column formatted_fee format a18

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : read-only helper functions shared by the other packages
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace package reg_util_pkg is

   -- -------------------------------------------
   -- PURPOSE : score to letter grade (R6), NULL stays NULL
   -- PARAMS  : p_score IN NUMBER
   -- RULES   : R6, uses reg_constants_pkg boundaries
   -- -------------------------------------------
   function letter_grade(p_score in number) return varchar2;

   -- -------------------------------------------
   -- PURPOSE : round a score to the nearest 0.5 (R5)
   -- PARAMS  : p_score IN NUMBER
   -- RULES   : R5, uses reg_constants_pkg.c_round_step
   -- -------------------------------------------
   function round_score(p_score in number) return number;

   -- -------------------------------------------
   -- PURPOSE : full name of a student, by id
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : none, returns 'Unknown student' when not found
   -- -------------------------------------------
   function student_name(p_student_id in number) return varchar2;

   -- -------------------------------------------
   -- PURPOSE : full name built from two name parts
   -- PARAMS  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
   -- RULES   : none, trims and converts to proper case
   -- -------------------------------------------
   function student_name(p_first_name in varchar2,
                         p_last_name  in varchar2) return varchar2;

   -- -------------------------------------------
   -- PURPOSE : free seats in a course, by course id (R3)
   -- PARAMS  : p_course_id IN NUMBER
   -- RULES   : R3, NULL when the course does not exist
   -- -------------------------------------------
   function seats_left(p_course_id in number) return number;

   -- -------------------------------------------
   -- PURPOSE : free seats in a course, by course code (R3)
   -- PARAMS  : p_course_code IN VARCHAR2
   -- RULES   : R3, calls the course_id version
   -- -------------------------------------------
   function seats_left(p_course_code in varchar2) return number;

   -- -------------------------------------------
   -- PURPOSE : format an amount as 'RWF 1,500,000'
   -- PARAMS  : p_amount IN NUMBER
   -- RULES   : R10, uses reg_constants_pkg.c_currency
   -- -------------------------------------------
   function format_rwf(p_amount in number) return varchar2;
end reg_util_pkg;
/

-- ===========================================
-- PACKAGE BODY: reg_util_pkg
-- ===========================================
create or replace package body reg_util_pkg is

   -- -------------------------------------------
   -- PURPOSE : score to letter grade (R6)
   -- PARAMS  : p_score IN NUMBER
   -- RULES   : R6
   -- -------------------------------------------
   function letter_grade(p_score in number) return varchar2 is
   begin
      if p_score is null then
         return null;
      end if;

      return case
                when p_score >= reg_constants_pkg.c_grade_a then 'A'
                when p_score >= reg_constants_pkg.c_grade_b then 'B'
                when p_score >= reg_constants_pkg.c_grade_c then 'C'
                when p_score >= reg_constants_pkg.c_grade_d then 'D'
                else 'F'
             end;
   end letter_grade;

   -- -------------------------------------------
   -- PURPOSE : round a score to the nearest 0.5 (R5)
   -- PARAMS  : p_score IN NUMBER
   -- RULES   : R5
   -- -------------------------------------------
   function round_score(p_score in number) return number is
   begin
      if p_score is null then
         return null;
      end if;

      return round(p_score / reg_constants_pkg.c_round_step)
             * reg_constants_pkg.c_round_step;
   end round_score;

   -- -------------------------------------------
   -- PURPOSE : full name of a student, by id
   -- PARAMS  : p_student_id IN NUMBER
   -- RULES   : none
   -- -------------------------------------------
   function student_name(p_student_id in number) return varchar2 is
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
   end student_name;

   -- -------------------------------------------
   -- PURPOSE : full name built from two name parts
   -- PARAMS  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
   -- RULES   : none
   -- -------------------------------------------
   function student_name(p_first_name in varchar2,
                         p_last_name  in varchar2) return varchar2 is
   begin
      return trim(initcap(trim(nvl(p_first_name, ' '))) || ' '
               || initcap(trim(nvl(p_last_name, ' '))));
   end student_name;

   -- -------------------------------------------
   -- PURPOSE : free seats by course id (R3)
   -- PARAMS  : p_course_id IN NUMBER
   -- RULES   : R3
   -- -------------------------------------------
   function seats_left(p_course_id in number) return number is
      v_seats number;
   begin
      select c.max_students
             - (select count(*)
                  from enrollments e
                 where e.course_id = c.course_id
                   and e.status = reg_constants_pkg.c_status_active)
        into v_seats
        from courses c
       where c.course_id = p_course_id;

      return v_seats;
   exception
      when no_data_found then
         return null;
   end seats_left;

   -- -------------------------------------------
   -- PURPOSE : free seats by course code (R3)
   -- PARAMS  : p_course_code IN VARCHAR2
   -- RULES   : R3, calls the course_id version
   -- -------------------------------------------
   function seats_left(p_course_code in varchar2) return number is
      v_id courses.course_id%type;
   begin
      select course_id
        into v_id
        from courses
       where course_code = p_course_code;

      return seats_left(v_id);
   exception
      when no_data_found then
         return null;
   end seats_left;

   -- -------------------------------------------
   -- PURPOSE : format an amount as 'RWF 1,500,000'
   -- PARAMS  : p_amount IN NUMBER
   -- RULES   : R10
   -- -------------------------------------------
   function format_rwf(p_amount in number) return varchar2 is
   begin
      return reg_constants_pkg.c_currency || ' '
             || to_char(nvl(p_amount, 0), 'FM999G999G999G990');
   end format_rwf;
end reg_util_pkg;
/

-- Oracle chooses the version by the number and type of the arguments:
-- student_name(1010) uses the NUMBER version, and
-- student_name('jack', 'anderson') uses the two-VARCHAR2 version.
-- Two versions that both took one NUMBER would have the same signature,
-- so Oracle could not tell them apart and would reject the second one.

-- Proof: every public function is called from one SQL statement.
prompt ===== PHASE 2: EVERY FUNCTION CALLED FROM SQL =====
select e.student_id,
       reg_util_pkg.student_name(e.student_id) as student_name,
       reg_util_pkg.student_name(s.first_name, s.last_name) as name_from_parts,
       reg_util_pkg.letter_grade(e.score) as letter_grade,
       reg_util_pkg.round_score(e.score) as rounded_score,
       reg_util_pkg.seats_left(e.course_id) as seats_by_id,
       reg_util_pkg.seats_left(c.course_code) as seats_by_code,
       reg_util_pkg.format_rwf(150000) as formatted_fee
from enrollments e
join students s on s.student_id = e.student_id
join courses c on c.course_id = e.course_id
where rownum <= 5;
