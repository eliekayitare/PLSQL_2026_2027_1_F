-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : UTAMURIZA UWASE Sandrine | ID: 24803
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

CREATE OR REPLACE PACKAGE registrar_pkg AS
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2);
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2);
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2);
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER);
  PROCEDURE print_session_summary;
  PROCEDURE reset_session;
END registrar_pkg;
/
SHOW ERRORS PACKAGE registrar_pkg

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

  -- Private session state (counters and start time)
  g_enrolled      NUMBER := 0;
  g_enroll_reject NUMBER := 0;
  g_scores_saved  NUMBER := 0;
  g_scores_reject NUMBER := 0;
  g_gpa_updates   NUMBER := 0;
  g_session_start TIMESTAMP;
  g_semester      courses.semester%TYPE;

  -- -------------------------------------------
  -- Routine : log_action (PRIVATE)
  -- Purpose : writes one row to REGISTRAR_LOG, no COMMIT
  -- Params  : p_action, p_student_id, p_course_id, p_details (all IN)
  -- Rules   : R8, R9
  -- -------------------------------------------
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
            p_course_id, SUBSTR(p_details, 1, 400));
  END log_action;

  -- -------------------------------------------
  -- Routine : can_enroll (PRIVATE)
  -- Purpose : returns 'OK' or the first failing rule, in the required order
  -- Params  : p_student_id IN, p_course_id IN
  -- Rules   : R1, R2, R3, R4
  -- -------------------------------------------
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_dup    NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
        FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code
        FROM courses WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*) INTO v_dup
      FROM enrollments
     WHERE student_id = p_student_id AND course_id = p_course_id;
    IF v_dup > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    IF SUBSTR(v_code, -3, 1) = '5'
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  -- -------------------------------------------
  -- Routine : enroll_student (by course ID)
  -- Purpose : checks the rules, inserts the enrollment, logs, updates counters
  -- Params  : p_student_id IN, p_course_id IN, p_message OUT
  -- Rules   : R1-R4, R8, R9
  -- -------------------------------------------
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(30);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
      SELECT course_code INTO v_code
        FROM courses WHERE course_id = p_course_id;

      INSERT INTO enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, status)
      SELECT NVL(MAX(enrollment_id), 0) + 1, p_student_id, p_course_id,
             SYSDATE, reg_constants_pkg.c_enrollment_active
        FROM enrollments;

      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
      g_enrolled := g_enrolled + 1;
    ELSE
      p_message := 'Rejected: ' || v_result;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
      g_enroll_reject := g_enroll_reject + 1;
    END IF;
  END enroll_student;

  -- -------------------------------------------
  -- Routine : enroll_student (by course code)
  -- Purpose : finds the course ID, then calls the ID version (logic exists once)
  -- Params  : p_student_id IN, p_course_code IN, p_message OUT
  -- Rules   : same as the ID version
  -- -------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id
        FROM courses
       WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL, p_message);
        g_enroll_reject := g_enroll_reject + 1;
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  -- -------------------------------------------
  -- Routine : record_score
  -- Purpose : validates the range, rounds, stores score and grade, logs
  -- Params  : p_enrollment_id IN, p_score IN, p_message OUT
  -- Rules   : R5, R6, R8, R9
  -- -------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_rounded    NUMBER;
    v_grade      VARCHAR2(2);
  BEGIN
    BEGIN
      SELECT student_id, course_id INTO v_student_id, v_course_id
        FROM enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL, p_message);
        g_scores_reject := g_scores_reject + 1;
        RETURN;
    END;

    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: SCORE OUT OF RANGE';
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id, p_message);
      g_scores_reject := g_scores_reject + 1;
      RETURN;
    END IF;

    v_rounded := reg_util_pkg.round_score(p_score);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);

    UPDATE enrollments
       SET score = v_rounded, grade = v_grade
     WHERE enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || v_rounded || ' (' || v_grade || ')';
    log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id, p_message);
    g_scores_saved := g_scores_saved + 1;
  END record_score;

  -- -------------------------------------------
  -- Routine : recalculate_gpa
  -- Purpose : GPA = average graded score / divisor, capped, 2 decimals;
  --           only when at least one score exists
  -- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- Rules   : R7, R8, R9
  -- -------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg    NUMBER;
    v_graded NUMBER;
  BEGIN
    SELECT gpa INTO p_old_gpa
      FROM students WHERE student_id = p_student_id;

    SELECT AVG(score), COUNT(score) INTO v_avg, v_graded
      FROM enrollments WHERE student_id = p_student_id;

    IF v_graded = 0 THEN
      p_new_gpa := p_old_gpa;
      RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                       reg_constants_pkg.c_gpa_max);

    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;

    log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
               'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
    g_gpa_updates := g_gpa_updates + 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
  END recalculate_gpa;

  -- -------------------------------------------
  -- Routine : print_session_summary
  -- Purpose : prints the session counters and the session start time
  -- Params  : none
  -- Rules   : reads package state only, writes nothing to the database
  -- -------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Session started: '
      || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Enrolled ' || g_enrolled
      || ', Rejected ' || g_enroll_reject
      || ', Scores saved ' || g_scores_saved
      || ', Scores rejected ' || g_scores_reject
      || ', GPA updates ' || g_gpa_updates);
  END print_session_summary;

  -- -------------------------------------------
  -- Routine : reset_session
  -- Purpose : sets every session counter back to zero
  -- Params  : none
  -- Rules   : none
  -- -------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled      := 0;
    g_enroll_reject := 0;
    g_scores_saved  := 0;
    g_scores_reject := 0;
    g_gpa_updates   := 0;
  END reset_session;

BEGIN
  -- Initialization: runs once per session, on the first use of the package
  g_session_start := SYSTIMESTAMP;
  SELECT MAX(semester) INTO g_semester FROM courses;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS PACKAGE BODY registrar_pkg

-- Status check: PACKAGE and PACKAGE BODY must both be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG'
ORDER BY object_type;



