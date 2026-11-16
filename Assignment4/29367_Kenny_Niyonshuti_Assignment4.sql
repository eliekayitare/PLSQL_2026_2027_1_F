-- ============================================================
-- INSY 8311 - Assignment 4: AUCA Registrar Module
-- Phase 0: Setup and SQL baseline
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ============================================================
   SET SERVEROUTPUT ON

-- ------------------------------------------------------------
-- 0.1 The log table and its sequence
-- ------------------------------------------------------------
create table registrar_log (
   log_id     number primary key,
   action     varchar2(30) not null,
   student_id number,
   course_id  number,
   details    varchar2(400),
   logged_by  varchar2(30) default user,
   logged_at  date default sysdate,
   constraint chk_registrar_log_action
      check ( action in ( 'ENROLL',
                          'ENROLL_REJECTED',
                          'SCORE',
                          'SCORE_REJECTED',
                          'GPA_UPDATE' ) )
);

create sequence registrar_log_seq start with 1 increment by 1;

-- ------------------------------------------------------------
-- 0.2 SQL baseline
-- ------------------------------------------------------------

-- Capacity overview (courses without enrollments must appear)
select c.course_code,
       c.course_name,
       c.max_students,
       count(e.enrollment_id) as active_enrollments,
       c.max_students - count(e.enrollment_id) as seats_left,
       round(
          count(e.enrollment_id) / c.max_students * 100,
          1
       ) as fill_rate_pct
  from courses c
  left join enrollments e
on e.course_id = c.course_id
   and e.status = 'Active'
 group by c.course_id,
          c.course_code,
          c.course_name,
          c.max_students
 order by fill_rate_pct desc;

-- GPA check: stored GPA differs by more than 0.5 from the R7 GPA
select s.student_id,
       s.first_name
       || ' '
       || s.last_name as student_name,
       s.gpa as stored_gpa,
       round(
          least(
             avg(e.score) / 25,
             4
          ),
          2
       ) as rule_r7_gpa
  from students s
  join enrollments e
on e.student_id = s.student_id
 where e.score is not null
 group by s.student_id,
          s.first_name,
          s.last_name,
          s.gpa
having abs(nvl(
   s.gpa,
   0
) - round(
   least(
      avg(e.score) / 25,
      4
   ),
   2
)) > 0.5
 order by s.student_id;


select s.student_id,
       s.first_name
       || ' '
       || s.last_name as student_name,
       (
          select count(*)
            from enrollments e2
           where e2.student_id = s.student_id
             and e2.score is null
       ) as ungraded_courses
  from students s
 where exists (
   select 1
     from enrollments e
    where e.student_id = s.student_id
      and e.score is null
)
 order by s.student_id;

-- ============================================================
-- INSY 8311 - Assignment 4: AUCA Registrar Module
-- Phase 1: Helper functions
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- ============================================================
   SET SERVEROUTPUT ON

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace function fn_letter_grade (
   p_score in number
) return varchar2 is
begin
   if p_score is null then
      return null;
   end if;
   return
      case
         when p_score >= 90 then
            'A'
         when p_score >= 80 then
            'B'
         when p_score >= 70 then
            'C'
         when p_score >= 60 then
            'D'
         else
            'F'
      end;
end fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 'First Last', or 'Unknown student' if the ID does not exist
-- Rules   : none (supports R8 messages)
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace function fn_student_name (
   p_student_id in students.student_id%type
) return varchar2 is
   v_name varchar2(200);
begin
   select first_name
          || ' '
          || last_name
     into v_name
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
-- Purpose : seats still available in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - Active enrollments; NULL if course does not exist
-- Rules   : R3
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace function fn_seats_left (
   p_course_id in courses.course_id%type
) return number is
   v_max    courses.max_students%type;
   v_active number;
begin
   select max_students
     into v_max
     from courses
    where course_id = p_course_id;

   select count(*)
     into v_active
     from enrollments
    where course_id = p_course_id
      and status = 'Active';

   return v_max - v_active;
exception
   when no_data_found then
      return null;
end fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals); NULL if the student has nothing graded
-- Rules   : R7 (input of the GPA calculation)
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace function fn_student_average (
   p_student_id in students.student_id%type
) return number is
   v_avg number;
begin
   select round(
      avg(score),
      2
   )
     into v_avg
     from enrollments
    where student_id = p_student_id
      and score is not null;

   return v_avg;   -- AVG over zero rows is NULL
end fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule, in this order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace function fn_can_enroll (
   p_student_id in students.student_id%type,
   p_course_id  in courses.course_id%type
) return varchar2 is
   v_status  students.status%type;
   v_gpa     students.gpa%type;
   v_code    courses.course_code%type;
   v_already number;
begin
    -- student exists?
   begin
      select status,
             gpa
        into
         v_status,
         v_gpa
        from students
       where student_id = p_student_id;
   exception
      when no_data_found then
         return 'STUDENT NOT FOUND';
   end;

    -- R1
   if v_status is null
   or v_status <> 'Active' then
      return 'STUDENT NOT ACTIVE';
   end if;

    -- course exists?
   begin
      select course_code
        into v_code
        from courses
       where course_id = p_course_id;
   exception
      when no_data_found then
         return 'COURSE NOT FOUND';
   end;

    -- R2
   select count(*)
     into v_already
     from enrollments
    where student_id = p_student_id
      and course_id = p_course_id;

   if v_already > 0 then
      return 'ALREADY ENROLLED';
   end if;

    -- R3
   if fn_seats_left(p_course_id) <= 0 then
      return 'COURSE FULL';
   end if;

    -- R4: first digit of the number in the course code is 5
   if
      regexp_substr(
         v_code,
         '[0-9]'
      ) = '5'
      and nvl(
         v_gpa,
         0
      ) < 3.0
   then
      return 'GPA TOO LOW';
   end if;

   return 'OK';
end fn_can_enroll;
/

-- ------------------------------------------------------------
-- Proof that every function works inside SQL
-- ------------------------------------------------------------
select c.course_code,
       fn_seats_left(c.course_id) as seats_left,
       fn_student_name(s.student_id) as student_name,
       fn_student_average(s.student_id) as avg_score,
       fn_letter_grade(e.score) as letter,
       fn_can_enroll(
          s.student_id,
          c.course_id
       ) as can_enroll
  from enrollments e
  join students s
on s.student_id = e.student_id
  join courses c
on c.course_id = e.course_id
 where rownum <= 10;



-- ============================================================
-- INSY 8311 - Assignment 4: AUCA Registrar Module
-- Phase 2: Core procedures
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- No COMMIT / ROLLBACK inside any procedure (R9)
-- ============================================================
   SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE   DEFAULT NULL
-- Rules   : R8
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_log_action (
   p_action     in registrar_log.action%type,
   p_student_id in registrar_log.student_id%type,
   p_course_id  in registrar_log.course_id%type default null,
   p_details    in registrar_log.details%type default null
) is
begin
   insert into registrar_log (
      log_id,
      action,
      student_id,
      course_id,
      details,
      logged_by,
      logged_at
   ) values
      ( registrar_log_seq.nextval,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        user,
        sysdate );
end pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER  (value in, rounded value out)
-- Rules   : R5
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_round_score (
   p_score in out number
) is
begin
   p_score := round(p_score * 2) / 2;
end pr_round_score;
/

-- Short test block (task 2.2)
declare
   v_score number := 87.3;
begin
   pr_round_score(v_score);
   dbms_output.put_line('87.3 after pr_round_score = ' || v_score);
end;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student if fn_can_enroll says 'OK', otherwise logs the rejection
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2  ('Enrolled: ...' or 'Rejected: ...')
-- Rules   : R1, R2, R3, R4 (through fn_can_enroll), R8
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_enroll_student (
   p_student_id in students.student_id%type,
   p_course_id  in courses.course_id%type,
   p_message    out varchar2
) is
   v_answer varchar2(50);
   v_code   courses.course_code%type;
begin
   v_answer := fn_can_enroll(
      p_student_id,
      p_course_id
   );
   if v_answer = 'OK' then
      insert into enrollments (
         enrollment_id,
         student_id,
         course_id,
         enrollment_date,
         status,
         grade,
         score
      ) values
         ( enrollment_seq.nextval,
           p_student_id,
           p_course_id,
           sysdate,
           'Active',
           null,
           null );

      select course_code
        into v_code
        from courses
       where course_id = p_course_id;

      pr_log_action(
         'ENROLL',
         p_student_id,
         p_course_id,
         'Enrolled in ' || v_code
      );
      p_message := 'Enrolled: '
                   || fn_student_name(p_student_id)
                   || ' in '
                   || v_code;
   else
      pr_log_action(
         'ENROLL_REJECTED',
         p_student_id,
         p_course_id,
         v_answer
      );
      p_message := 'Rejected: ' || v_answer;
   end if;
end pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score and its letter grade
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  enrollments.score%TYPE
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_record_score (
   p_enrollment_id in enrollments.enrollment_id%type,
   p_score         in enrollments.score%type,
   p_message       out varchar2
) is
   v_score      enrollments.score%type;
   v_old_score  enrollments.score%type;
   v_student_id enrollments.student_id%type;
   v_course_id  enrollments.course_id%type;
begin
    -- who/what is this enrollment (stays NULL if it does not exist)
   begin
      select student_id,
             course_id,
             score
        into
         v_student_id,
         v_course_id,
         v_old_score
        from enrollments
       where enrollment_id = p_enrollment_id;
   exception
      when no_data_found then
         null;
   end;

    -- R5: range check
   if p_score is null
   or p_score < 0
   or p_score > 100 then
      pr_log_action(
         'SCORE_REJECTED',
         v_student_id,
         v_course_id,
         'Enrollment '
         || p_enrollment_id
         || ': invalid score '
         || p_score
      );
      p_message := 'Rejected: score must be between 0 and 100';
      return;
   end if;

   v_score := p_score;
   pr_round_score(v_score);
   update enrollments
      set score = v_score,
          grade = fn_letter_grade(v_score)
    where enrollment_id = p_enrollment_id;

   if sql%rowcount = 0 then
      pr_log_action(
         'SCORE_REJECTED',
         null,
         null,
         'Enrollment '
         || p_enrollment_id
         || ' not found'
      );
      p_message := 'Rejected: enrollment not found';
   else
      pr_log_action(
         'SCORE',
         v_student_id,
         v_course_id,
         'Enrollment '
         || p_enrollment_id
         || ': old score '
         || nvl(
            to_char(v_old_score),
            'none'
         )
         || ', new score '
         || v_score
      );
      p_message := 'Score saved: '
                   || v_score
                   || ' ('
                   || fn_letter_grade(v_score)
                   || ')';
   end if;
end pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates a student's GPA from graded scores
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7, R8
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_recalculate_gpa (
   p_student_id in students.student_id%type,
   p_old_gpa    out students.gpa%type,
   p_new_gpa    out students.gpa%type
) is
   v_current students.gpa%type;
   v_avg     number;
   v_new     students.gpa%type;
begin
   begin
      select gpa
        into v_current
        from students
       where student_id = p_student_id;
   exception
      when no_data_found then
         p_old_gpa := null;
         p_new_gpa := null;
         return;
   end;

   v_avg := fn_student_average(p_student_id);
   if v_avg is null then
      p_old_gpa := v_current;
      p_new_gpa := v_current;
      return;
   end if;

   v_new := least(
      round(
         v_avg / 25,
         2
      ),
      4.00
   );
   p_old_gpa := v_current;
   p_new_gpa := v_new;
   if v_current is null
   or v_current <> v_new then
      update students
         set
         gpa = v_new
       where student_id = p_student_id;
      pr_log_action(
         'GPA_UPDATE',
         p_student_id,
         null,
         'GPA '
         || nvl(
            to_char(v_current),
            'none'
         )
         || ' -> '
         || v_new
      );
   end if;
end pr_recalculate_gpa;
/


-- ============================================================
-- INSY 8311 - Assignment 4: AUCA Registrar Module
-- Phase 3: Batch processing and reports with cursors
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- No COMMIT / ROLLBACK inside any procedure (R9)
-- ============================================================
   SET SERVEROUTPUT ON

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates the GPA of every Active student with enough graded courses
-- Params  : p_min_graded IN  NUMBER DEFAULT 1   (minimum graded courses)
--           p_changed    OUT NUMBER             (GPAs that changed)
--           p_unchanged  OUT NUMBER             (GPAs that stayed the same)
-- Rules   : R7, R8 (through pr_recalculate_gpa)
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_recalculate_all_gpas (
   p_min_graded in number default 1,
   p_changed    out number,
   p_unchanged  out number
) is
   v_old students.gpa%type;
   v_new students.gpa%type;
begin
   p_changed := 0;
   p_unchanged := 0;
   for r in (
      select s.student_id
        from students s
       where s.status = 'Active'
         and (
         select count(*)
           from enrollments e
          where e.student_id = s.student_id
            and e.score is not null
      ) >= p_min_graded
       order by s.student_id
   ) loop
      pr_recalculate_gpa(
         r.student_id,
         v_old,
         v_new
      );
      if nvl(
         v_old,
         -1
      ) <> nvl(
         v_new,
         -1
      ) then
         p_changed := p_changed + 1;
      else
         p_unchanged := p_unchanged + 1;
      end if;
   end loop;
end pr_recalculate_all_gpas;
/


-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a per-course report (seats, graded count, average, A-F
--           distribution) and a department total
-- Params  : p_department IN VARCHAR2 DEFAULT NULL  (NULL = all departments)
-- Rules   : R3 (fn_seats_left), R6 (fn_letter_grade)
-- Author  : Kenny NIYONNSHUTI | ID: 29367
-- ===========================================
create or replace procedure pr_course_report (
   p_department in varchar2 default null
) is

   cursor c_courses is
   select c.course_id,
          c.course_code,
          c.course_name,
          to_char(c.instructor) as instructor
     from courses c
    where p_department is null
       or c.department = p_department
    order by c.course_code;


   cursor c_enr (
      p_course_id courses.course_id%type
   ) is
   select score
     from enrollments
    where course_id = p_course_id;

   v_course      c_courses%rowtype;
   v_enr         c_enr%rowtype;
   v_graded      number;
   v_sum         number;
   v_a           number;
   v_b           number;
   v_c           number;
   v_d           number;
   v_f           number;
   v_tot_courses number := 0;
   v_tot_graded  number := 0;
   v_tot_sum     number := 0;
begin
   dbms_output.put_line('=== COURSE REPORT: '
                        || nvl(
      p_department,
      'All departments'
   ) || ' ===');
   open c_courses;
   loop
      fetch c_courses into v_course;
      exit when c_courses%notfound;
      v_graded := 0;
      v_sum := 0;
      v_a := 0;
      v_b := 0;
      v_c := 0;
      v_d := 0;
      v_f := 0;
      open c_enr(v_course.course_id);
      loop
         fetch c_enr into v_enr;
         exit when c_enr%notfound;
         if v_enr.score is not null then
            v_graded := v_graded + 1;
            v_sum := v_sum + v_enr.score;
            case fn_letter_grade(v_enr.score)
               when 'A' then
                  v_a := v_a + 1;
               when 'B' then
                  v_b := v_b + 1;
               when 'C' then
                  v_c := v_c + 1;
               when 'D' then
                  v_d := v_d + 1;
               else
                  v_f := v_f + 1;
            end case;
         end if;
      end loop;
      close c_enr;
      dbms_output.put_line(v_course.course_code
                           || ' - '
                           || v_course.course_name
                           || ' | Instructor: '
                           || nvl(
         v_course.instructor,
         'n/a'
      )
                           || ' | Seats left: '
                           || fn_seats_left(v_course.course_id)
                           || ' | Graded: '
                           || v_graded
                           || ' | Avg: '
                           || nvl(
         to_char(round(
            v_sum / nullif(
               v_graded,
               0
            ),
            2
         )),
         'n/a'
      )
                           || ' | A='
                           || v_a
                           || ' B='
                           || v_b
                           || ' C='
                           || v_c
                           || ' D='
                           || v_d
                           || ' F=' || v_f);

      v_tot_courses := v_tot_courses + 1;
      v_tot_graded := v_tot_graded + v_graded;
      v_tot_sum := v_tot_sum + v_sum;
   end loop;
   close c_courses;
   dbms_output.put_line('TOTAL | Courses: '
                        || v_tot_courses
                        || ' | Graded: '
                        || v_tot_graded
                        || ' | Avg: ' || nvl(
      to_char(round(
         v_tot_sum / nullif(
            v_tot_graded,
            0
         ),
         2
      )),
      'n/a'
   ));
end pr_course_report;
/

-- ------------------------------------------------------------
-- Tests (everything is rolled back at the end)
-- ------------------------------------------------------------
declare
   v_changed   number;
   v_unchanged number;
begin
   pr_recalculate_all_gpas(
      p_changed   => v_changed,
      p_unchanged => v_unchanged
   );
   dbms_output.put_line('Default (min 1)  -> changed: '
                        || v_changed
                        || ', unchanged: ' || v_unchanged);
   rollback;
   pr_recalculate_all_gpas(
      p_min_graded => 3,
      p_changed    => v_changed,
      p_unchanged  => v_unchanged
   );
   dbms_output.put_line('Named (min 3)    -> changed: '
                        || v_changed
                        || ', unchanged: ' || v_unchanged);
   rollback;
end;
/

begin
   pr_course_report('Computer Science');
   pr_course_report(p_department => 'English');
   pr_course_report;
end;
/

rollback;



-- ============================================================
-- INSY 8311 - Assignment 4: AUCA Registrar Module
-- Phase 4: Registration Day integration test
-- Student: Kenny NIYONNSHUTI | ID: 29367
-- One transaction, ends with ROLLBACK (re-runnable)
-- ============================================================
   SET SERVEROUTPUT ON


rollback;

declare
   v_msg     varchar2(200);
   v_enr_id  enrollments.enrollment_id%type;
   v_old_gpa students.gpa%type;
   v_new_gpa students.gpa%type;
begin
   dbms_output.put_line('--- Step 1: test conditions ---');
   update students
      set
      status = 'Suspended'
    where student_id = 1049;
   update courses
      set
      max_students = 3
    where course_id = 115;


   dbms_output.put_line('--- Step 2: enrollment requests ---');
   for r in (
      select 'T1' as test_id,
             1010 as student_id,
             103 as course_id
        from dual
      union all
      select 'T2',
             1001,
             101
        from dual
      union all
      select 'T3',
             1016,
             110
        from dual
      union all
      select 'T4',
             1049,
             104
        from dual
      union all
      select 'T5',
             1020,
             115
        from dual
      union all
      select 'T6',
             9999,
             101
        from dual
      union all
      select 'T7',
             1030,
             999
        from dual
       order by 1
   ) loop
      pr_enroll_student(
         r.student_id,
         r.course_id,
         v_msg
      );
      dbms_output.put_line(r.test_id
                           || ' ('
                           || r.student_id
                           || ' in '
                           || r.course_id
                           || '): ' || v_msg);
   end loop;


   dbms_output.put_line('--- Step 3: scores ---');
   select enrollment_id
     into v_enr_id
     from enrollments
    where student_id = 1010
      and course_id = 103;

   pr_record_score(
      v_enr_id,
      87.3,
      v_msg
   );
   dbms_output.put_line('T8  (1010 in 103): ' || v_msg);
   pr_record_score(
      3,
      91.2,
      v_msg
   );
   dbms_output.put_line('T9  (enrollment 3): ' || v_msg);
   pr_record_score(
      5,
      105,
      v_msg
   );
   dbms_output.put_line('T10 (enrollment 5): ' || v_msg);
   pr_record_score(
      9999,
      80,
      v_msg
   );
   dbms_output.put_line('T11 (enrollment 9999): ' || v_msg);
   dbms_output.put_line('--- Step 4: GPA ---');
   pr_recalculate_gpa(
      1001,
      v_old_gpa,
      v_new_gpa
   );
   dbms_output.put_line('T12 (1001): '
                        || to_char(
      v_old_gpa,
      'FM0.00'
   )
                        || ' -> ' || to_char(
      v_new_gpa,
      'FM0.00'
   ));

   pr_recalculate_gpa(
      1010,
      v_old_gpa,
      v_new_gpa
   );
   dbms_output.put_line('T13 (1010): '
                        || to_char(
      v_old_gpa,
      'FM0.00'
   )
                        || ' -> ' || to_char(
      v_new_gpa,
      'FM0.00'
   ));


   dbms_output.put_line('--- Step 5: report ---');
   pr_course_report('Computer Science');
end;
/


select action,
       count(*) as rows_logged
  from registrar_log
 group by action
 order by action;

-- All functions and procedures must be VALID
select object_name,
       object_type,
       status
  from user_objects
 where object_type in ( 'FUNCTION',
                        'PROCEDURE' )
   and ( object_name like 'FN\_%' escape '\'
    or object_name like 'PR\_%' escape '\' )
 order by object_type,
          object_name;


rollback;


select count(*) as enrollments_after_rollback
  from enrollments;   -- expected 75
select count(*) as log_rows_after_rollback
  from registrar_log; -- expected 0