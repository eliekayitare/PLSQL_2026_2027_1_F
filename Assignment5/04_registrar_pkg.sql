-- =====================================================================
-- ASSIGNMENT 5 - REGISTRAR MODULE 2.0
-- Phase 3: registrar_pkg (private routines, state, initialization)
-- Student: Nyange Arnold | ID: 23094
-- File   : 04_registrar_pkg.sql
-- =====================================================================

set serveroutput on
set define off

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary, reset_session
-- Author  : Nyange Arnold | ID: 23094
-- ===========================================
create or replace package registrar_pkg is

   -- -------------------------------------------
   -- PURPOSE : enroll by course id (R1-R4, R8)
   -- PARAMS  : p_student_id IN NUMBER, p_course_id IN NUMBER,
   --           p_message OUT VARCHAR2
   -- RULES   : R1, R2, R3, R4, R8
   -- -------------------------------------------
   procedure enroll_student(p_student_id in  number,
                            p_course_id  in  number,
                            p_message    out varchar2);

   -- -------------------------------------------
   -- PURPOSE : enroll by course code, then call the id version
   -- PARAMS  : p_student_id IN NUMBER, p_course_code IN VARCHAR2,
   --           p_message OUT VARCHAR2
   -- RULES   : R1, R2, R3, R4, R8
   -- -------------------------------------------
   procedure enroll_student(p_student_id  in  number,
                            p_course_code in  varchar2,
                            p_message     out varchar2);

   -- -------------------------------------------
   -- PURPOSE : store a rounded score and letter grade (R5, R6, R8)
   -- PARAMS  : p_enrollment_id IN NUMBER, p_score IN NUMBER,
   --           p_message OUT VARCHAR2
   -- RULES   : R5, R6, R8
   -- -------------------------------------------
   procedure record_score(p_enrollment_id in  number,
                          p_score         in  number,
                          p_message       out varchar2);

   -- -------------------------------------------
   -- PURPOSE : recalculate one student's GPA (R7, R8)
   -- PARAMS  : p_student_id IN NUMBER, p_old_gpa OUT NUMBER,
   --           p_new_gpa OUT NUMBER
   -- RULES   : R7, R8
   -- -------------------------------------------
   procedure recalculate_gpa(p_student_id in  number,
                             p_old_gpa    out number,
                             p_new_gpa    out number);

   -- -------------------------------------------
   -- PURPOSE : print the counters kept for this session
   -- PARAMS  : none
   -- RULES   : none, read-only report of package state
   -- -------------------------------------------
   procedure print_session_summary;

   -- -------------------------------------------
   -- PURPOSE : reset the session counters to zero
   -- PARAMS  : none
   -- RULES   : none
   -- -------------------------------------------
   procedure reset_session;
end registrar_pkg;
/

-- ===========================================
-- PACKAGE BODY: registrar_pkg
-- ===========================================
create or replace package body registrar_pkg is

   v_enrolled        number := 0;
   v_rejected        number := 0;
   v_scores_saved    number := 0;
   v_scores_rejected number := 0;
   v_gpa_updated     number := 0;
   v_started_at      timestamp with time zone;
   v_semester        courses.semester%type;

   -- -------------------------------------------
   -- PURPOSE : check the enrollment rules in the required order
   -- PARAMS  : p_student_id IN NUMBER, p_course_id IN NUMBER
   -- RULES   : R1, R2, R3, R4; private on purpose, callers use
   --           enroll_student so the log and counters stay in step
   -- -------------------------------------------
   function can_enroll(p_student_id in number,
                       p_course_id  in number) return varchar2 is
      v_status  students.status%type;
      v_gpa     students.gpa%type;
      v_count   number;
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

      if v_status <> reg_constants_pkg.c_status_active then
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

      if reg_util_pkg.seats_left(p_course_id) <= 0 then
         return 'COURSE FULL';
      end if;

      select course_code
        into v_code
        from courses
       where course_id = p_course_id;

      v_digits := regexp_replace(v_code, '[^0-9]', '');

      if substr(v_digits, 1, 1) = reg_constants_pkg.c_level_500
         and (v_gpa is null or v_gpa < reg_constants_pkg.c_min_gpa_500) then
         return 'GPA TOO LOW';
      end if;

      return 'OK';
   end can_enroll;

   -- -------------------------------------------
   -- PURPOSE : write one audit row to REGISTRAR_LOG
   -- PARAMS  : p_action, p_student_id, p_course_id, p_details
   -- RULES   : R8; private so no caller can bypass the audit trail
   -- -------------------------------------------
   procedure log_action(p_action     in varchar2,
                        p_student_id in number,
                        p_course_id  in number,
                        p_details    in varchar2) is
   begin
      insert into registrar_log (log_id, action, student_id,
                                 course_id, details)
      values (registrar_log_seq.nextval, p_action, p_student_id,
              p_course_id, p_details);
   end log_action;

   -- -------------------------------------------
   -- PURPOSE : enroll by course id (R1-R4, R8)
   -- PARAMS  : p_student_id IN, p_course_id IN, p_message OUT
   -- RULES   : R1, R2, R3, R4, R8
   -- -------------------------------------------
   procedure enroll_student(p_student_id in  number,
                            p_course_id  in  number,
                            p_message    out varchar2) is
      v_answer varchar2(40);
      v_code   courses.course_code%type;
   begin
      v_answer := can_enroll(p_student_id, p_course_id);

      if v_answer = 'OK' then
         insert into enrollments (enrollment_id, student_id, course_id,
                                  enrollment_date, status)
         values (enrollment_seq.nextval, p_student_id, p_course_id,
                 sysdate, reg_constants_pkg.c_status_active);

         select course_code
           into v_code
           from courses
          where course_id = p_course_id;

         log_action(reg_constants_pkg.c_action_enroll,
                    p_student_id, p_course_id, 'Enrolled in ' || v_code);
         v_enrolled := v_enrolled + 1;
         p_message := 'Enrolled: '
                      || reg_util_pkg.student_name(p_student_id)
                      || ' in ' || v_code || ' (' || v_semester || ')';
      else
         log_action(reg_constants_pkg.c_action_enroll_rejected,
                    p_student_id, p_course_id, v_answer);
         v_rejected := v_rejected + 1;
         p_message := 'Rejected: ' || v_answer;
      end if;
   end enroll_student;

   -- -------------------------------------------
   -- PURPOSE : enroll by course code, then call the id version
   -- PARAMS  : p_student_id IN, p_course_code IN, p_message OUT
   -- RULES   : R1, R2, R3, R4, R8
   -- -------------------------------------------
   procedure enroll_student(p_student_id  in  number,
                            p_course_code in  varchar2,
                            p_message     out varchar2) is
      v_id courses.course_id%type;
   begin
      begin
         select course_id
           into v_id
           from courses
          where course_code = p_course_code;
      exception
         when no_data_found then
            log_action(reg_constants_pkg.c_action_enroll_rejected,
                       p_student_id, null, 'COURSE NOT FOUND');
            v_rejected := v_rejected + 1;
            p_message := 'Rejected: COURSE NOT FOUND';
            return;
      end;

      enroll_student(p_student_id, v_id, p_message);
   end enroll_student;

   -- -------------------------------------------
   -- PURPOSE : store a rounded score and letter grade (R5, R6, R8)
   -- PARAMS  : p_enrollment_id IN, p_score IN, p_message OUT
   -- RULES   : R5, R6, R8
   -- -------------------------------------------
   procedure record_score(p_enrollment_id in  number,
                          p_score         in  number,
                          p_message       out varchar2) is
      v_new_score enrollments.score%type;
      v_student   enrollments.student_id%type;
      v_course    enrollments.course_id%type;
   begin
      begin
         select student_id, course_id
           into v_student, v_course
           from enrollments
          where enrollment_id = p_enrollment_id;
      exception
         when no_data_found then
            v_student := null;
            v_course  := null;
      end;

      if p_score < reg_constants_pkg.c_score_min
         or p_score > reg_constants_pkg.c_score_max then
         log_action(reg_constants_pkg.c_action_score_rejected,
                    v_student, v_course,
                    'score ' || p_score || ' out of range');
         v_scores_rejected := v_scores_rejected + 1;
         p_message := 'Rejected: score out of range';
         return;
      end if;

      v_new_score := reg_util_pkg.round_score(p_score);

      update enrollments
         set score = v_new_score,
             grade = reg_util_pkg.letter_grade(v_new_score)
       where enrollment_id = p_enrollment_id;

      if sql%rowcount = 0 then
         log_action(reg_constants_pkg.c_action_score_rejected,
                    v_student, v_course,
                    'enrollment ' || p_enrollment_id || ' not found');
         v_scores_rejected := v_scores_rejected + 1;
         p_message := 'Rejected: enrollment not found';
      else
         log_action(reg_constants_pkg.c_action_score,
                    v_student, v_course,
                    'new score ' || v_new_score);
         v_scores_saved := v_scores_saved + 1;
         p_message := 'Score saved: ' || v_new_score
                      || ' (' || reg_util_pkg.letter_grade(v_new_score) || ')';
      end if;
   end record_score;

   -- -------------------------------------------
   -- PURPOSE : recalculate one student's GPA (R7, R8)
   -- PARAMS  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
   -- RULES   : R7, R8
   -- -------------------------------------------
   procedure recalculate_gpa(p_student_id in  number,
                             p_old_gpa    out number,
                             p_new_gpa    out number) is
      v_avg number;
   begin
      select gpa
        into p_old_gpa
        from students
       where student_id = p_student_id;

      select round(avg(score), 2)
        into v_avg
        from enrollments
       where student_id = p_student_id
         and score is not null;

      if v_avg is null then
         p_new_gpa := p_old_gpa;
      else
         p_new_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                            reg_constants_pkg.c_gpa_max);

         if p_old_gpa is null or p_new_gpa <> p_old_gpa then
            update students
               set gpa = p_new_gpa
             where student_id = p_student_id;

            log_action(reg_constants_pkg.c_action_gpa_update,
                       p_student_id, null,
                       'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
            v_gpa_updated := v_gpa_updated + 1;
         end if;
      end if;
   end recalculate_gpa;

   -- -------------------------------------------
   -- PURPOSE : print the counters kept for this session
   -- PARAMS  : none
   -- RULES   : none
   -- -------------------------------------------
   procedure print_session_summary is
   begin
      dbms_output.put_line('===== SESSION SUMMARY =====');
      dbms_output.put_line('Session started : ' || v_started_at);
      dbms_output.put_line('Enrolled        : ' || v_enrolled);
      dbms_output.put_line('Rejected        : ' || v_rejected);
      dbms_output.put_line('Scores saved    : ' || v_scores_saved);
      dbms_output.put_line('Scores rejected : ' || v_scores_rejected);
      dbms_output.put_line('GPA updates     : ' || v_gpa_updated);
   end print_session_summary;

   -- -------------------------------------------
   -- PURPOSE : reset the session counters to zero
   -- PARAMS  : none
   -- RULES   : none
   -- -------------------------------------------
   procedure reset_session is
   begin
      v_enrolled        := 0;
      v_rejected        := 0;
      v_scores_saved    := 0;
      v_scores_rejected := 0;
      v_gpa_updated     := 0;
   end reset_session;

-- Initialization: runs once when the package is first loaded in a session.
begin
   v_started_at := systimestamp;
   select max(semester)
     into v_semester
     from courses;

   dbms_output.put_line('registrar_pkg loaded for ' || v_semester);
end registrar_pkg;
/
