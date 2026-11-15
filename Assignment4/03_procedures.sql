-- =====================================================================
-- ASSIGNMENT 4 - REGISTRAR MODULE
-- Phase 2: Core Procedures
-- Student: Nyange Arnold | ID: 23094
-- File   : 03_procedures.sql
-- =====================================================================

set serveroutput on
set define off

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one audit row to REGISTRAR_LOG
-- Params  : p_action     IN varchar2 (must be a valid action value)
--           p_student_id IN number
--           p_course_id  IN number DEFAULT NULL
--           p_details    IN varchar2 DEFAULT NULL
-- Returns : none
-- Rules   : R8
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_log_action (
   p_action     in registrar_log.action%type,
   p_student_id in students.student_id%type,
   p_course_id  in courses.course_id%type default null,
   p_details    in registrar_log.details%type default null)
is
begin
   insert into registrar_log (log_id, action, student_id, course_id, details)
   values (registrar_log_seq.nextval, p_action, p_student_id,
           p_course_id, p_details);
end;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER (rounded into the same parameter)
-- Returns : none
-- Rules   : R5
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_round_score (p_score in out number)
is
begin
   p_score := round(p_score * 2) / 2;
end;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course after checking the rules
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
--           p_message    OUT VARCHAR2 (result message)
-- Returns : none
-- Rules   : R1, R2, R3, R4, R8
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_enroll_student (
   p_student_id in students.student_id%type,
   p_course_id  in courses.course_id%type,
   p_message    out varchar2)
is
   v_answer varchar2(40);
   v_code   courses.course_code%type;
begin
   v_answer := fn_can_enroll(p_student_id, p_course_id);

   if v_answer = 'OK' then
      insert into enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, status)
      values (enrollment_seq.nextval, p_student_id, p_course_id,
              sysdate, 'Active');

      select course_code
        into v_code
        from courses
       where course_id = p_course_id;

      pr_log_action('ENROLL', p_student_id, p_course_id,
                    'Enrolled in ' || v_code);

      p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                   || ' in ' || v_code;
   else
      pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_answer);
      p_message := 'Rejected: ' || v_answer;
   end if;
end;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : stores a rounded score and its letter grade for an enrollment
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE
--           p_score         IN NUMBER
--           p_message       OUT VARCHAR2 (result message)
-- Returns : none
-- Rules   : R5, R6, R8
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_record_score (
   p_enrollment_id in enrollments.enrollment_id%type,
   p_score         in number,
   p_message       out varchar2)
is
   v_new_score enrollments.score%type;
   v_old_score enrollments.score%type;
   v_student   enrollments.student_id%type;
   v_course    enrollments.course_id%type;
begin
   begin
      select student_id, course_id, score
        into v_student, v_course, v_old_score
        from enrollments
       where enrollment_id = p_enrollment_id;
   exception
      when no_data_found then
         v_student   := null;
         v_course    := null;
         v_old_score := null;
   end;

   if p_score < 0 or p_score > 100 then
      pr_log_action('SCORE_REJECTED', v_student, v_course,
                    'score ' || p_score || ' out of range 0-100');
      p_message := 'Rejected: score out of range';
      return;
   end if;

   v_new_score := p_score;
   pr_round_score(v_new_score);

   update enrollments
      set score = v_new_score,
          grade = fn_letter_grade(v_new_score)
    where enrollment_id = p_enrollment_id;

   if sql%rowcount = 0 then
      pr_log_action('SCORE_REJECTED', v_student, v_course,
                    'enrollment ' || p_enrollment_id || ' not found');
      p_message := 'Rejected: enrollment not found';
   else
      pr_log_action('SCORE', v_student, v_course,
                    'old ' || v_old_score || ' -> new ' || v_new_score);
      p_message := 'Score saved: ' || v_new_score
                   || ' (' || fn_letter_grade(v_new_score) || ')';
   end if;
end;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates and stores one student's GPA from rule R7
-- Params  : p_student_id IN students.student_id%TYPE
--           p_old_gpa    OUT NUMBER (GPA before the call)
--           p_new_gpa    OUT NUMBER (GPA after the call)
-- Returns : none
-- Rules   : R7, R8
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace procedure pr_recalculate_gpa (
   p_student_id in students.student_id%type,
   p_old_gpa    out number,
   p_new_gpa    out number)
is
   v_avg number;
begin
   select gpa
     into p_old_gpa
     from students
    where student_id = p_student_id;

   v_avg := fn_student_average(p_student_id);

   if v_avg is null then
      p_new_gpa := p_old_gpa;
   else
      p_new_gpa := least(round(v_avg / 25, 2), 4.00);

      if p_old_gpa is null or p_new_gpa <> p_old_gpa then
         update students
            set gpa = p_new_gpa
          where student_id = p_student_id;

         pr_log_action('GPA_UPDATE', p_student_id, null,
                       'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
      end if;
   end if;
end;
/

-- ===========================================
-- TEST 1: pr_round_score turns 87.3 into 87.5
-- ===========================================
prompt ===== TEST pr_round_score =====
declare
   v_score number := 87.3;
begin
   dbms_output.put_line('Before the call: ' || v_score);
   pr_round_score(v_score);
   dbms_output.put_line('After the call : ' || v_score);
end;
/

-- ===========================================
-- TEST 2: enroll, reject, score and GPA procedures together
-- (rolled back at the end so the baseline data is unchanged)
-- ===========================================
prompt ===== TEST pr_enroll_student / pr_record_score / pr_recalculate_gpa =====
declare
   v_message varchar2(200);
   v_old     number;
   v_new     number;
   v_eid     enrollments.enrollment_id%type;
begin
   pr_enroll_student(1010, 103, v_message);
   dbms_output.put_line(v_message);

   pr_enroll_student(1001, 101, v_message);
   dbms_output.put_line(v_message);

   select enrollment_id
     into v_eid
     from enrollments
    where student_id = 1010
      and course_id  = 103;

   pr_record_score(v_eid, 87.3, v_message);
   dbms_output.put_line(v_message);

   pr_record_score(5, 105, v_message);
   dbms_output.put_line(v_message);

   pr_record_score(9999, 80, v_message);
   dbms_output.put_line(v_message);

   pr_recalculate_gpa(1010, v_old, v_new);
   dbms_output.put_line('GPA 1010: ' || v_old || ' -> ' || v_new);
end;
/

prompt ===== TEST: log rows produced by the test above =====
select action, count(*) as rows_logged
from registrar_log
group by action
order by action;

rollback;
