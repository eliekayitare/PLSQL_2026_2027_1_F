-- Run after 03_reg_util_pkg.sql
-- Before running: check that COURSES has a column called semester (desc courses)
set serveroutput on size unlimited

-- ===========================================
-- PACKAGE : registrar_pkg (specification)
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public : enroll_student (2 versions), record_score,
--          recalculate_gpa, print_session_summary,
--          reset_session
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package registrar_pkg is
  procedure enroll_student (p_student_id in number,
                            p_course_id  in number,
                            p_message    out varchar2);

  procedure enroll_student (p_student_id   in number,
                            p_course_code  in varchar2,
                            p_message      out varchar2);

  procedure record_score (p_enrollment_id in number,
                          p_score         in number,
                          p_message       out varchar2);

  procedure recalculate_gpa (p_student_id in number,
                             p_old_gpa    out number,
                             p_new_gpa    out number);

  procedure print_session_summary;

  procedure reset_session;
end registrar_pkg;
/

-- ===========================================
-- PACKAGE BODY : registrar_pkg
-- Purpose : implementation; the private routines can_enroll and log_action are only here, so nobody can call them
-- Rules : R1, R2, R3, R4, R5, R6, R7, R8, R9 (no COMMIT or ROLLBACK anywhere)
-- Author : Guy Nkubana | ID: 29056
-- ===========================================
create or replace package body registrar_pkg is

  -- private session state: counters for the current session and the values read at load time
  g_enrolled        number := 0;
  g_rejected        number := 0;
  g_scores_saved    number := 0;
  g_scores_rejected number := 0;
  g_gpa_updates     number := 0;
  g_session_start   timestamp;
  g_semester        courses.semester%type;

  -- ---------------------------------------------------------
  -- log_action (PRIVATE): writes one row to REGISTRAR_LOG (R8, R9)
  -- Params : p_action IN, p_student_id IN, p_course_id IN (default NULL), p_details IN (default NULL)
  -- Private because only this package should decide what is logged; the table must not be filled by hand.
  -- ---------------------------------------------------------
  procedure log_action (
    p_action     in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,
    p_course_id  in registrar_log.course_id%type default null,
    p_details    in registrar_log.details%type default null
  ) is
  begin
    insert into registrar_log (log_id, action, student_id, course_id, details)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id, substr(p_details, 1, 400));
  end log_action;

  -- ---------------------------------------------------------
  -- can_enroll (PRIVATE): returns 'OK' or the first failing rule (R1, R2, R3, R4)
  -- Params : p_student_id IN, p_course_id IN
  -- Private because it is a step of enroll_student; calling it alone would give an answer without enrolling anyone.
  -- ---------------------------------------------------------
  function can_enroll (
    p_student_id in students.student_id%type,
    p_course_id  in courses.course_id%type
  ) return varchar2 is
    v_status   students.status%type;
    v_gpa      students.gpa%type;
    v_code     courses.course_code%type;
    v_existing number;
  begin
    -- 1. the student must exist
    begin
      select status, gpa into v_status, v_gpa
      from students
      where student_id = p_student_id;
    exception
      when no_data_found then
        return 'STUDENT NOT FOUND';
    end;

    -- 2. R1: only Active students
    if nvl(v_status, 'x') <> reg_constants_pkg.c_student_active then
      return 'STUDENT NOT ACTIVE';
    end if;

    -- 3. the course must exist
    begin
      select course_code into v_code
      from courses
      where course_id = p_course_id;
    exception
      when no_data_found then
        return 'COURSE NOT FOUND';
    end;

    -- 4. R2: no second enrollment in the same course
    select count(*) into v_existing
    from enrollments
    where student_id = p_student_id and course_id = p_course_id;
    if v_existing > 0 then
      return 'ALREADY ENROLLED';
    end if;

    -- 5. R3: seats come from reg_util_pkg, not recalculated here
    if reg_util_pkg.seats_left(p_course_id) <= 0 then
      return 'COURSE FULL';
    end if;

    -- 6. R4: 500-level courses need the minimum GPA
    if regexp_substr(v_code, '[0-9]') = reg_constants_pkg.c_advanced_digit
       and nvl(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 then
      return 'GPA TOO LOW';
    end if;

    return 'OK';
  end can_enroll;

  -- ---------------------------------------------------------
  -- enroll_student (by course ID): enrolls if can_enroll says OK, otherwise logs the rejection (R1-R4, R8)
  -- Params : p_student_id IN, p_course_id IN, p_message OUT
  -- ---------------------------------------------------------
  procedure enroll_student (p_student_id in number,
                            p_course_id  in number,
                            p_message    out varchar2) is
    v_result varchar2(50);
    v_code   courses.course_code%type;
  begin
    v_result := can_enroll(p_student_id, p_course_id);

    if v_result = 'OK' then
      insert into enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
      values (enrollment_seq.nextval, p_student_id, p_course_id, sysdate, reg_constants_pkg.c_enrollment_active);

      select course_code into v_code from courses where course_id = p_course_id;

      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, 'Enrolled in ' || v_code);
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) || ' in ' || v_code ||
                   ' (' || g_semester || ')';
      g_enrolled := g_enrolled + 1;
    else
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, v_result);
      p_message := 'Rejected: ' || v_result;
      g_rejected := g_rejected + 1;
    end if;
  exception
    when dup_val_on_index then
      -- safety net in case a unique constraint catches a duplicate that slipped past can_enroll
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, 'ALREADY ENROLLED');
      p_message := 'Rejected: ALREADY ENROLLED';
      g_rejected := g_rejected + 1;
  end enroll_student;

  -- ---------------------------------------------------------
  -- enroll_student (by course code): finds the course ID, then calls the ID version so the logic exists once
  -- Params : p_student_id IN, p_course_code IN, p_message OUT
  -- ---------------------------------------------------------
  procedure enroll_student (p_student_id  in number,
                            p_course_code in varchar2,
                            p_message     out varchar2) is
    v_course_id courses.course_id%type;
  begin
    select course_id into v_course_id
    from courses
    where course_code = p_course_code;

    enroll_student(p_student_id, v_course_id, p_message);
  exception
    when no_data_found then
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, null,
                 'COURSE NOT FOUND: ' || p_course_code);
      p_message := 'Rejected: COURSE NOT FOUND';
      g_rejected := g_rejected + 1;
  end enroll_student;

  -- ---------------------------------------------------------
  -- record_score: validates, rounds and stores a score and its grade (R5, R6, R8)
  -- Params : p_enrollment_id IN, p_score IN, p_message OUT
  -- ---------------------------------------------------------
  procedure record_score (p_enrollment_id in number,
                          p_score         in number,
                          p_message       out varchar2) is
    v_student_id enrollments.student_id%type;
    v_course_id  enrollments.course_id%type;
    v_old_score  enrollments.score%type;
    v_new_score  number;
    v_grade      enrollments.grade%type;
  begin
    -- look the enrollment up only to get the student, course and old score for the log
    begin
      select student_id, course_id, score into v_student_id, v_course_id, v_old_score
      from enrollments
      where enrollment_id = p_enrollment_id;
    exception
      when no_data_found then
        null;   -- a missing enrollment is reported through sql%rowcount below
    end;

    -- R5: the score must be inside the allowed range
    if p_score is null
       or p_score < reg_constants_pkg.c_score_min
       or p_score > reg_constants_pkg.c_score_max then
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ': score ' || p_score || ' outside range');
      p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_score_min ||
                   ' and ' || reg_constants_pkg.c_score_max;
      g_scores_rejected := g_scores_rejected + 1;
      return;
    end if;

    v_new_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_new_score);

    update enrollments
    set score = v_new_score, grade = v_grade
    where enrollment_id = p_enrollment_id;

    if sql%rowcount = 0 then
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ' not found');
      p_message := 'Rejected: enrollment not found';
      g_scores_rejected := g_scores_rejected + 1;
    else
      log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ': old score ' ||
                 nvl(to_char(v_old_score), 'none') || ', new score ' || v_new_score);
      p_message := 'Score saved: ' || rtrim(to_char(v_new_score, 'FM990.9'), '.') || ' (' || v_grade || ')';
      g_scores_saved := g_scores_saved + 1;
    end if;
  end record_score;

  -- ---------------------------------------------------------
  -- recalculate_gpa: GPA from the graded scores (R7, R8)
  -- Params : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- ---------------------------------------------------------
  procedure recalculate_gpa (p_student_id in number,
                             p_old_gpa    out number,
                             p_new_gpa    out number) is
    v_avg number;
    v_gpa students.gpa%type;
  begin
    select gpa into p_old_gpa from students where student_id = p_student_id;

    select avg(score) into v_avg
    from enrollments
    where student_id = p_student_id and score is not null;

    -- nothing graded: leave the GPA alone and give the current value back in both parameters
    if v_avg is null then
      p_new_gpa := p_old_gpa;
      return;
    end if;

    -- R7: average / divisor, 2 decimals, never above the maximum
    v_gpa := least(round(v_avg / reg_constants_pkg.c_gpa_divisor, 2), reg_constants_pkg.c_gpa_max);

    if p_old_gpa is null or v_gpa <> p_old_gpa then
      update students set gpa = v_gpa where student_id = p_student_id;
      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, null,
                 'GPA ' || nvl(to_char(p_old_gpa), 'none') || ' -> ' || v_gpa);
      g_gpa_updates := g_gpa_updates + 1;
    end if;
    p_new_gpa := v_gpa;
  exception
    when no_data_found then
      p_old_gpa := null;
      p_new_gpa := null;
  end recalculate_gpa;

  -- ---------------------------------------------------------
  -- print_session_summary: prints the counters and the session start time (nothing is written to the database)
  -- ---------------------------------------------------------
  procedure print_session_summary is
  begin
    dbms_output.put_line('===== Session summary =====');
    dbms_output.put_line('Session started: ' || to_char(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    dbms_output.put_line('Enrolled: ' || g_enrolled);
    dbms_output.put_line('Rejected: ' || g_rejected);
    dbms_output.put_line('Scores saved: ' || g_scores_saved);
    dbms_output.put_line('Scores rejected: ' || g_scores_rejected);
    dbms_output.put_line('GPA updates: ' || g_gpa_updates);
    dbms_output.put_line('===========================');
  end print_session_summary;

  -- ---------------------------------------------------------
  -- reset_session: sets all counters back to zero
  -- ---------------------------------------------------------
  procedure reset_session is
  begin
    g_enrolled := 0;
    g_rejected := 0;
    g_scores_saved := 0;
    g_scores_rejected := 0;
    g_gpa_updates := 0;
  end reset_session;

-- initialization section: runs once, the first time the package is used in a session
begin
  g_session_start := systimestamp;
  select max(semester) into g_semester from courses;
  g_semester := nvl(g_semester, 'Unknown');
  dbms_output.put_line('registrar_pkg loaded for ' || g_semester);
end registrar_pkg;
/

-- quick check of the compile status
select object_name, object_type, status
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;
