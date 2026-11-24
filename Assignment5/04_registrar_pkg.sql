-- ==========================================
-- package:registrar_pkg
-- purpose:enrollment, scores and gpa (r1-r9). rebuilds the assignment 4
-- registrar module as a package with a small public interface,
-- private helper routines and session counters
-- Name:Musabwa Kagisha Jemuel
-- Id:20251SEN172 
-- ==========================================
create or replace package registrar_pkg as

  procedure enroll_student(p_student_id in  number,
                           p_course_id  in  number,
                           p_message    out varchar2);

  procedure enroll_student(p_student_id  in  number,
                           p_course_code in  varchar2,
                           p_message     out varchar2);

  procedure record_score(p_enrollment_id in  number,
                         p_score         in  number,
                         p_message       out varchar2);

  procedure recalculate_gpa(p_student_id in  number,
                            p_old_gpa    out number,
                            p_new_gpa    out number);

  procedure print_session_summary;

  procedure reset_session;

end registrar_pkg;
/
show errors package registrar_pkg

create or replace package body registrar_pkg as

  -- ---------------------------------------------------------------
  -- private constants 
  -- ---------------------------------------------------------------
  c_ok               constant varchar2(2)  := 'OK';
  c_student_nf       constant varchar2(30) := 'STUDENT NOT FOUND';
  c_student_inactive constant varchar2(30) := 'STUDENT NOT ACTIVE';
  c_course_nf        constant varchar2(30) := 'COURSE NOT FOUND';
  c_already          constant varchar2(30) := 'ALREADY ENROLLED';
  c_course_full      constant varchar2(30) := 'COURSE FULL';
  c_gpa_low          constant varchar2(30) := 'GPA TOO LOW';

  -- ---------------------------------------------------------------
  -- private session state
  -- ---------------------------------------------------------------
  g_students_enrolled pls_integer := 0;
  g_enroll_rejected   pls_integer := 0;
  g_scores_saved      pls_integer := 0;
  g_scores_rejected   pls_integer := 0;
  g_gpa_updates       pls_integer := 0;
  g_session_start     timestamp;
  g_semester          courses.semester%type;

  -- ------------------------------------------------------------
  -- procedure:log_action (private)
  -- purpose:writes one row to registrar_log for every enrollment, rejected
  -- enrollment, score change, rejected score and gpa change
  -- rules:r8 
  -- ------------------------------------------------------------
  procedure log_action(p_action     in varchar2,
                       p_student_id in number,
                       p_course_id  in number,
                       p_details    in varchar2) is
  begin
    insert into registrar_log (log_id, action, student_id, course_id, details)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
            substr(p_details, 1, 400));
  end log_action;

  -- ------------------------------------------------------------
  -- function:can_enroll
  -- purpose:returns 'OK' or the first rule that the enrollment breaks
  -- rules:r1,r2,r3,r4
  -- ------------------------------------------------------------
  function can_enroll(p_student_id in number,
                      p_course_id  in number) return varchar2 is
    v_status students.status%type;
    v_gpa    students.gpa%type;
    v_code   courses.course_code%type;
    v_seats  number;
    v_count  pls_integer;
    v_level  number;
  begin
    begin
      select status, gpa
      into   v_status, v_gpa
      from   students
      where  student_id = p_student_id;
    exception
      when no_data_found then
        return c_student_nf;
    end;

    if v_status is null or v_status <> reg_constants_pkg.c_student_active then
      return c_student_inactive;
    end if;

    v_seats := reg_util_pkg.seats_left(p_course_id);
    if v_seats is null then
      return c_course_nf;
    end if;

    select count(*)
    into   v_count
    from   enrollments
    where  student_id = p_student_id
    and    course_id  = p_course_id;
    if v_count > 0 then
      return c_already;
    end if;

    if v_seats <= 0 then
      return c_course_full;
    end if;

    select course_code into v_code from courses where course_id = p_course_id;
    v_level := floor(to_number(regexp_substr(v_code, '[0-9]+')) / 100) * 100;
    if v_level = reg_constants_pkg.c_advanced_level
       and nvl(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 then
      return c_gpa_low;
    end if;

    return c_ok;
  end can_enroll;

  -- ------------------------------------------------------------
  -- procedure:reject_enrollment 
  -- purpose:logs a rejected enrollment, counts it and builds the message
  -- rules:r8,r9
  -- ------------------------------------------------------------
  procedure reject_enrollment(p_student_id in  number,
                              p_course_id  in  number,
                              p_reason     in  varchar2,
                              p_message    out varchar2) is
  begin
    log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_reason);
    g_enroll_rejected := g_enroll_rejected + 1;
    p_message := 'Rejected: ' || p_reason;
  end reject_enrollment;

  -- ------------------------------------------------------------
  -- procedure:enroll_student (by course id)
  -- purpose:enrolls a student in a course; the only place where enrolling is done
  -- rules:r1,r2,r3,r4,r8,r9
  -- ------------------------------------------------------------
  procedure enroll_student(p_student_id in  number,
                           p_course_id  in  number,
                           p_message    out varchar2) is
    v_check  varchar2(30);
    v_code   courses.course_code%type;
    v_new_id enrollments.enrollment_id%type;
  begin
    v_check := can_enroll(p_student_id, p_course_id);

    if v_check <> c_ok then
      reject_enrollment(p_student_id, p_course_id, v_check, p_message);
    else
      select course_code into v_code from courses where course_id = p_course_id;
      select nvl(max(enrollment_id), 0) + 1 into v_new_id from enrollments;

      insert into enrollments (enrollment_id, student_id, course_id, status)
      values (v_new_id, p_student_id, p_course_id, reg_constants_pkg.c_enroll_active);

      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                 'enrolled in ' || v_code || ' (' || g_semester || ')');
      g_students_enrolled := g_students_enrolled + 1;
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
    end if;
  end enroll_student;

  -- ------------------------------------------------------------
  -- procedure:enroll_student
  -- purpose:finds the course id from the code and then calls the id version,
  -- so that the enrollment logic exists only once
  -- rules:r8,r9
  -- ------------------------------------------------------------
  procedure enroll_student(p_student_id  in  number,
                           p_course_code in  varchar2,
                           p_message     out varchar2) is
    v_course_id courses.course_id%type;
  begin
    begin
      select course_id
      into   v_course_id
      from   courses
      where  upper(course_code) = upper(trim(p_course_code));
    exception
      when no_data_found then
        reject_enrollment(p_student_id, null, c_course_nf, p_message);
        return;
    end;

    enroll_student(p_student_id, v_course_id, p_message);
  end enroll_student;

  -- ------------------------------------------------------------
  -- procedure: record_score
  -- purpose  : checks a score, rounds it, stores it with its letter grade
  -- rules:r5,r6,r8,r9
  -- ------------------------------------------------------------
  procedure record_score(p_enrollment_id in  number,
                         p_score         in  number,
                         p_message       out varchar2) is
    v_student enrollments.student_id%type;
    v_course  enrollments.course_id%type;
    v_old     enrollments.score%type;
    v_score   number;
    v_grade   varchar2(2);
  begin
    begin
      select student_id, course_id, score
      into   v_student, v_course, v_old
      from   enrollments
      where  enrollment_id = p_enrollment_id;
    exception
      when no_data_found then
        log_action(reg_constants_pkg.c_act_score_rejected, null, null,
                   'enrollment ' || p_enrollment_id || ' not found');
        g_scores_rejected := g_scores_rejected + 1;
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        return;
    end;

    if p_score is null
       or p_score < reg_constants_pkg.c_score_min
       or p_score > reg_constants_pkg.c_score_max then
      log_action(reg_constants_pkg.c_act_score_rejected, v_student, v_course,
                 'score ' || nvl(to_char(p_score), 'null') || ' rejected');
      g_scores_rejected := g_scores_rejected + 1;
      p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_score_min
                   || ' and ' || reg_constants_pkg.c_score_max;
      return;
    end if;

    v_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_score);

    update enrollments
    set    score = v_score,
           grade = v_grade
    where  enrollment_id = p_enrollment_id;

    log_action(reg_constants_pkg.c_act_score, v_student, v_course,
               'score ' || nvl(to_char(v_old), 'null') || ' -> ' || v_score
               || ' (' || v_grade || ')');
    g_scores_saved := g_scores_saved + 1;
    p_message := 'Score saved: ' || to_char(v_score, 'fm990.0') || ' (' || v_grade || ')';
  end record_score;

  -- ------------------------------------------------------------
  -- procedure:recalculate_gpa
  -- purpose:recalculates the gpa of a student from the graded scores and stores it
  -- rules:r7,r8,r9
  -- ------------------------------------------------------------
  procedure recalculate_gpa(p_student_id in  number,
                            p_old_gpa    out number,
                            p_new_gpa    out number) is
    v_graded pls_integer;
    v_avg    number;
    v_new    number;
  begin
    begin
      select gpa into p_old_gpa from students where student_id = p_student_id;
    exception
      when no_data_found then
        p_old_gpa := null;
        p_new_gpa := null;
        return;
    end;

    select count(score), avg(score)
    into   v_graded, v_avg
    from   enrollments
    where  student_id = p_student_id
    and    score is not null;

    if v_graded = 0 then
      p_new_gpa := p_old_gpa;
      return;
    end if;

    v_new := least(round(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                   reg_constants_pkg.c_gpa_max);

    update students set gpa = v_new where student_id = p_student_id;

    log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, null,
               'gpa ' || nvl(to_char(p_old_gpa), 'null') || ' -> ' || v_new);
    g_gpa_updates := g_gpa_updates + 1;
    p_new_gpa := v_new;
  end recalculate_gpa;

  -- ------------------------------------------------------------
  -- procedure:print_session_summary
  -- purpose:prints the session counters and the time the session started
  -- ------------------------------------------------------------
  procedure print_session_summary is
  begin
    dbms_output.put_line('session started   : '
                         || to_char(g_session_start, 'yyyy-mm-dd hh24:mi:ss'));
    dbms_output.put_line('enrolled          : ' || g_students_enrolled);
    dbms_output.put_line('rejected          : ' || g_enroll_rejected);
    dbms_output.put_line('scores saved      : ' || g_scores_saved);
    dbms_output.put_line('scores rejected   : ' || g_scores_rejected);
    dbms_output.put_line('gpa updates       : ' || g_gpa_updates);
  end print_session_summary;

  -- ------------------------------------------------------------
  -- procedure:reset_session
  -- purpose:sets all session counters back to zero (the start time is kept)
  -- ------------------------------------------------------------
  procedure reset_session is
  begin
    g_students_enrolled := 0;
    g_enroll_rejected   := 0;
    g_scores_saved      := 0;
    g_scores_rejected   := 0;
    g_gpa_updates       := 0;
  end reset_session;

begin
  g_session_start := systimestamp;

  begin
    select max(semester) into g_semester from courses;
  exception
    when others then
      g_semester := null;
  end;

  dbms_output.put_line('registrar_pkg loaded for ' || g_semester);
end registrar_pkg;
/
show errors package body registrar_pkg
