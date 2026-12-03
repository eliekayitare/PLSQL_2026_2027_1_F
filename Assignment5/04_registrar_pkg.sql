-- ===========================================
-- PACKAGE : registrar_pkg   (Phase 3)
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, course_level,
--           session counters, g_started, g_semester
-- Uses    : reg_constants_pkg, reg_util_pkg
-- Author  : Rwigamba Irakoze Corban | 20251SEN254
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

  PROCEDURE enroll_student(p_student_id IN  NUMBER,p_course_id  IN  NUMBER,p_message    OUT VARCHAR2);

  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
p_course_code IN  VARCHAR2, p_message     OUT VARCHAR2);

  PROCEDURE record_score(p_enrollment_id IN  NUMBER,p_score IN  NUMBER, p_message       OUT VARCHAR2);

  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER);

  PROCEDURE print_session_summary;

  PROCEDURE reset_session;

END registrar_pkg;
/
SHOW ERRORS PACKAGE registrar_pkg

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  -- ---------- private session state (one copy per session) ----------
  g_enrolled        PLS_INTEGER := 0;
  g_rejected        PLS_INTEGER := 0;
  g_scores_saved    PLS_INTEGER := 0;
  g_scores_rejected PLS_INTEGER := 0;
  g_gpa_updates     PLS_INTEGER := 0;
  g_started         TIMESTAMP WITH TIME ZONE;
  g_semester        courses.semester%TYPE;

  -- -------------------------------------------
  -- log_action (private)
  -- Purpose : write one row to REGISTRAR_LOG
  -- Params  : p_action, p_student_id, p_course_id, p_details (all IN)
  -- Rules   : R8; no COMMIT (R9), so the caller's ROLLBACK removes it
  -- -------------------------------------------
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

  -- -------------------------------------------
  -- course_level (private)
  -- Purpose : level of a course from its code ('CS501' -> 500)
  -- Params  : p_course_code IN
  -- Rules   : used for R4
  -- -------------------------------------------
  FUNCTION course_level(p_course_code IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    RETURN TRUNC(TO_NUMBER(REGEXP_SUBSTR(p_course_code, '[0-9]+')) / 100) * 100;
  END course_level;

  -- -------------------------------------------
  -- can_enroll (private)
  -- Purpose : check every enrollment rule
  -- Params  : p_student_id IN, p_course_id IN
  -- Returns : 'OK' or the first failing rule, in this order:
  --           STUDENT NOT FOUND, STUDENT NOT ACTIVE (R1),
  --           COURSE NOT FOUND, ALREADY ENROLLED (R2),
  --           COURSE FULL (R3), GPA TOO LOW (R4)
  -- -------------------------------------------
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM   students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;

    IF NVL(v_status, '?') <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code
      FROM   courses WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;
    IF v_count > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    IF course_level(v_code) = reg_constants_pkg.c_level_500
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  -- -------------------------------------------
  -- enroll_student (version 1, by course ID)
  -- Purpose : enroll a student after checking every rule
  -- Params  : p_student_id IN, p_course_id IN, p_message OUT
  -- Rules   : R1-R4 (through can_enroll), R8 log, R9 no commit
  -- -------------------------------------------
  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_check VARCHAR2(30);
    v_code  courses.course_code%TYPE;
  BEGIN
    v_check := can_enroll(p_student_id, p_course_id);

    IF v_check <> 'OK' THEN
      p_message  := 'Rejected: ' || v_check;
      g_rejected := g_rejected + 1;
      log_action(reg_constants_pkg.c_act_enroll_rejected,
                 p_student_id, p_course_id, p_message);
      RETURN;
    END IF;

    SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;

    INSERT INTO enrollments (enrollment_id, student_id, course_id,
                             enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
            SYSDATE, reg_constants_pkg.c_enroll_active);

    p_message  := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                  || ' in ' || v_code || ' (' || g_semester || ')';
    g_enrolled := g_enrolled + 1;
    log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
  END enroll_student;

  -- -------------------------------------------
  -- enroll_student (version 2, by course code)
  -- Purpose : find the course_id from the code, then call version 1
  -- Params  : p_student_id IN, p_course_code IN, p_message OUT
  -- Rules   : COURSE NOT FOUND if the code does not exist; R1-R4 via v1
  -- -------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_code IN  VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_course_id
    FROM   courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));

    enroll_student(p_student_id, v_course_id, p_message);   -- version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_message  := 'Rejected: COURSE NOT FOUND';
      g_rejected := g_rejected + 1;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                 p_message || ' (' || p_course_code || ')');
  END enroll_student;

  -- -------------------------------------------
  -- record_score
  -- Purpose : save a score and its letter grade
  -- Params  : p_enrollment_id IN, p_score IN, p_message OUT
  -- Rules   : R5 range and rounding, R6 grade, R8 log, R9
  -- -------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                         p_score         IN  NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_score      NUMBER;
    v_grade      VARCHAR2(1);
  BEGIN
    BEGIN
      SELECT student_id, course_id, score
      INTO   v_student_id, v_course_id, v_old_score
      FROM   enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: ENROLLMENT ' || p_enrollment_id || ' NOT FOUND';
        g_scores_rejected := g_scores_rejected + 1;
        log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL, p_message);
        RETURN;
    END;

    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL')
                   || ' is outside ' || reg_constants_pkg.c_score_min
                   || '-' || reg_constants_pkg.c_score_max || ', score unchanged';
      g_scores_rejected := g_scores_rejected + 1;
      log_action(reg_constants_pkg.c_act_score_rejected,
                 v_student_id, v_course_id, p_message);
      RETURN;
    END IF;

    v_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_score);

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
    g_scores_saved := g_scores_saved + 1;
    log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
               'Enrollment ' || p_enrollment_id || ': '
               || NVL(TO_CHAR(v_old_score), 'none') || ' -> ' || v_score
               || ' (' || v_grade || ')');
  END record_score;

  -- -------------------------------------------
  -- recalculate_gpa
  -- Purpose : recalculate and store a student's GPA
  -- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- Rules   : R7 (avg score / 25, 2 decimals, max 4.00, only when at
  --           least one course is graded), R8 log, R9
  -- -------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_graded NUMBER;
    v_avg    NUMBER;
  BEGIN
    BEGIN
      SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
        RETURN;
    END;

    SELECT COUNT(score), AVG(score)
    INTO   v_graded, v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    IF v_graded = 0 THEN
      p_new_gpa := p_old_gpa;           -- nothing graded: GPA unchanged
      RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
                             reg_constants_pkg.c_gpa_decimals),
                       reg_constants_pkg.c_gpa_max);

    IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
      UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
      g_gpa_updates := g_gpa_updates + 1;
      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'none')
                 || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
    END IF;
  END recalculate_gpa;

  -- -------------------------------------------
  -- print_session_summary
  -- Purpose : print what happened in this session (nothing is written)
  -- -------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Registrar session summary ---');
    DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_started, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_semester);
    DBMS_OUTPUT.PUT_LINE('Enrolled ' || g_enrolled
                         || ', Rejected ' || g_rejected
                         || ', Scores saved ' || g_scores_saved
                         || ', Scores rejected ' || g_scores_rejected
                         || ', GPA updates ' || g_gpa_updates);
  END print_session_summary;

  -- -------------------------------------------
  -- reset_session
  -- Purpose : set every session counter back to zero
  -- -------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled        := 0;
    g_rejected        := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;
  END reset_session;

-- -------------------------------------------
-- Initialization section: runs once per session, the first time
-- anything in the package is used
-- -------------------------------------------
BEGIN
  g_started := SYSTIMESTAMP;

BEGIN
    SELECT semester INTO g_semester
    FROM  (SELECT semester
           FROM   courses
           WHERE  semester IS NOT NULL
           GROUP  BY semester
           ORDER  BY COUNT(*) DESC, semester DESC)
    WHERE  ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN g_semester := 'unknown semester';
  END;

  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS PACKAGE BODY registrar_pkg

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REGISTRAR_PKG';

-- -------------------------------------------
-- README question 2 test: run this block twice, then reconnect and run
-- it again. Watch when 'registrar_pkg loaded for ...' appears.
-- -------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  registrar_pkg.print_session_summary;
END;
/
