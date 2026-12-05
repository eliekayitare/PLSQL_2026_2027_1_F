-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores, GPA and session counters (R1-R9)
-- Public  : enroll_student (2), record_score, recalculate_gpa,
--           print_session_summary, reset_session
-- Author  : Kenny Niyonshuti | ID: 29367
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
  PROCEDURE enroll_student(p_student_id IN NUMBER,p_course_id IN NUMBER,p_message OUT VARCHAR2);
  PROCEDURE enroll_student(p_student_id IN NUMBER,p_course_code IN VARCHAR2,p_message OUT VARCHAR2);
  PROCEDURE record_score(p_enrollment_id IN NUMBER,p_score IN NUMBER,p_message OUT VARCHAR2);
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,p_old_gpa OUT NUMBER,p_new_gpa OUT NUMBER);
  PROCEDURE print_session_summary;
  PROCEDURE reset_session;
END registrar_pkg;
/
CREATE OR REPLACE PACKAGE BODY registrar_pkg IS
  v_enrolled NUMBER := 0; v_enroll_rejected NUMBER := 0;
  v_scores_saved NUMBER := 0; v_scores_rejected NUMBER := 0;
  v_gpas_updated NUMBER := 0;
  v_started TIMESTAMP WITH TIME ZONE;
  v_semester courses.semester%TYPE;

  -- Purpose: check first failing eligibility rule; student/course IDs IN; R1-R4.
  FUNCTION can_enroll(p_student_id IN NUMBER,p_course_id IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE; v_gpa students.gpa%TYPE;
    v_code courses.course_code%TYPE; v_existing NUMBER;
  BEGIN
    BEGIN
      SELECT status,gpa INTO v_status,v_gpa FROM students WHERE student_id=p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND'; END;
    IF v_status IS NULL OR v_status<>reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;
    BEGIN
      SELECT course_code INTO v_code FROM courses WHERE course_id=p_course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND'; END;
    SELECT COUNT(*) INTO v_existing FROM enrollments
      WHERE student_id=p_student_id AND course_id=p_course_id;
    IF v_existing>0 THEN RETURN 'ALREADY ENROLLED'; END IF;
    IF reg_util_pkg.seats_left(p_course_id)<=0 THEN RETURN 'COURSE FULL'; END IF;
    IF REGEXP_SUBSTR(v_code,'[[:digit:]]')=reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa,0)<reg_constants_pkg.c_advanced_gpa_min THEN
      RETURN 'GPA TOO LOW';
    END IF;
    RETURN 'OK';
  END;

  -- Purpose: write one audit row; action, student, course, details IN; R8.
  PROCEDURE log_action(p_action IN VARCHAR2,p_student_id IN NUMBER,
                       p_course_id IN NUMBER,p_details IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log(log_id,action,student_id,course_id,details)
    VALUES(registrar_log_seq.NEXTVAL,p_action,p_student_id,p_course_id,SUBSTR(p_details,1,400));
  END;

  -- Purpose: enroll by ID or log rejection; student/course IN, message OUT; R1-R4,R8.
  PROCEDURE enroll_student(p_student_id IN NUMBER,p_course_id IN NUMBER,p_message OUT VARCHAR2) IS
    v_reason VARCHAR2(50); v_code courses.course_code%TYPE;
    v_sem courses.semester%TYPE;
  BEGIN
    v_reason:=can_enroll(p_student_id,p_course_id);
    IF v_reason='OK' THEN
      SELECT course_code,semester INTO v_code,v_sem FROM courses WHERE course_id=p_course_id;
      INSERT INTO enrollments(enrollment_id,student_id,course_id,enrollment_date,status,grade,score)
      VALUES(enrollment_seq.NEXTVAL,p_student_id,p_course_id,SYSDATE,
             reg_constants_pkg.c_enrollment_active,NULL,NULL);
      p_message:='Enrolled: '||reg_util_pkg.student_name(p_student_id)||
                 ' in '||v_code||' ('||v_sem||')';
      log_action(reg_constants_pkg.c_action_enroll,p_student_id,p_course_id,p_message);
      v_enrolled:=v_enrolled+1;
    ELSE
      p_message:='Rejected: '||v_reason;
      log_action(reg_constants_pkg.c_action_enroll_rejected,p_student_id,p_course_id,v_reason);
      v_enroll_rejected:=v_enroll_rejected+1;
    END IF;
  END;

  -- Purpose: resolve code then delegate to ID overload; student/code IN, message OUT; R1-R4,R8.
  PROCEDURE enroll_student(p_student_id IN NUMBER,p_course_code IN VARCHAR2,p_message OUT VARCHAR2) IS
    v_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_id FROM courses WHERE course_code=p_course_code;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      p_message:='Rejected: COURSE NOT FOUND';
      log_action(reg_constants_pkg.c_action_enroll_rejected,p_student_id,NULL,p_course_code);
      v_enroll_rejected:=v_enroll_rejected+1;
      RETURN;
    END;
    enroll_student(p_student_id,v_id,p_message);
  END;

  -- Purpose: validate and save rounded score; enrollment/score IN, message OUT; R5,R6,R8.
  PROCEDURE record_score(p_enrollment_id IN NUMBER,p_score IN NUMBER,p_message OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE; v_course_id enrollments.course_id%TYPE;
    v_old enrollments.score%TYPE; v_rounded NUMBER;
  BEGIN
    BEGIN
      SELECT student_id,course_id,score INTO v_student_id,v_course_id,v_old
      FROM enrollments WHERE enrollment_id=p_enrollment_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      p_message:='Rejected: enrollment not found';
      log_action(reg_constants_pkg.c_action_score_rejected,NULL,NULL,p_message);
      v_scores_rejected:=v_scores_rejected+1; RETURN;
    END;
    IF p_score IS NULL OR p_score<reg_constants_pkg.c_score_min
       OR p_score>reg_constants_pkg.c_score_max THEN
      p_message:='Rejected: score must be between 0 and 100';
      log_action(reg_constants_pkg.c_action_score_rejected,v_student_id,v_course_id,p_message);
      v_scores_rejected:=v_scores_rejected+1; RETURN;
    END IF;
    v_rounded:=reg_util_pkg.round_score(p_score);
    UPDATE enrollments SET score=v_rounded,grade=reg_util_pkg.letter_grade(v_rounded)
    WHERE enrollment_id=p_enrollment_id;
    p_message:='Score saved: '||TO_CHAR(v_rounded,'FM990D0')||
               ' ('||reg_util_pkg.letter_grade(v_rounded)||')';
    log_action(reg_constants_pkg.c_action_score,v_student_id,v_course_id,
               'Enrollment '||p_enrollment_id||': '||NVL(TO_CHAR(v_old),'none')||' -> '||v_rounded);
    v_scores_saved:=v_scores_saved+1;
  END;

  -- Purpose: update GPA only with graded scores; student IN, old/new GPA OUT; R7,R8.
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,p_old_gpa OUT NUMBER,p_new_gpa OUT NUMBER) IS
    v_avg NUMBER;
  BEGIN
    p_old_gpa:=NULL; p_new_gpa:=NULL;
    BEGIN
      SELECT gpa INTO p_old_gpa FROM students WHERE student_id=p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN; END;
    SELECT AVG(score) INTO v_avg FROM enrollments
      WHERE student_id=p_student_id AND score IS NOT NULL;
    IF v_avg IS NULL THEN p_new_gpa:=p_old_gpa; RETURN; END IF;
    p_new_gpa:=LEAST(ROUND(v_avg/reg_constants_pkg.c_gpa_divisor,2),
                     reg_constants_pkg.c_gpa_max);
    IF p_old_gpa IS NULL OR p_old_gpa<>p_new_gpa THEN
      UPDATE students SET gpa=p_new_gpa WHERE student_id=p_student_id;
      log_action(reg_constants_pkg.c_action_gpa_update,p_student_id,NULL,
                 'GPA '||NVL(TO_CHAR(p_old_gpa),'none')||' -> '||p_new_gpa);
      v_gpas_updated:=v_gpas_updated+1;
    END IF;
  END;

  -- Purpose: print session-only metrics; no parameters; no data change.
  PROCEDURE print_session_summary IS
  BEGIN
    dbms_output.put_line('Session started: '||TO_CHAR(v_started,'YYYY-MM-DD HH24:MI:SS TZH:TZM'));
    dbms_output.put_line('Semester: '||NVL(v_semester,'unknown'));
    dbms_output.put_line('Enrolled: '||v_enrolled||'; Rejected: '||v_enroll_rejected||
      '; Scores saved: '||v_scores_saved||'; Scores rejected: '||v_scores_rejected||
      '; GPA updates: '||v_gpas_updated);
  END;

  -- Purpose: zero the five session counters; no parameters; no data change.
  PROCEDURE reset_session IS
  BEGIN
    v_enrolled:=0; v_enroll_rejected:=0; v_scores_saved:=0;
    v_scores_rejected:=0; v_gpas_updated:=0;
  END;
BEGIN
  v_started:=SYSTIMESTAMP;
  SELECT MIN(semester) INTO v_semester FROM courses;
  dbms_output.put_line('registrar_pkg loaded for '||NVL(v_semester,'unknown'));
END registrar_pkg;
/
SHOW ERRORS PACKAGE BODY registrar_pkg
