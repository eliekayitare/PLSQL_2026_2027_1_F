SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary, reset_session
-- Private : can_enroll, log_action, the five session counters,
--           g_semester and g_session_start
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================================
CREATE OR REPLACE PACKAGE registrar_pkg AS

  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_id   IN  NUMBER,
                           p_message     OUT VARCHAR2);

  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_code IN  VARCHAR2,
                           p_message     OUT VARCHAR2);

  PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                         p_score         IN  NUMBER,
                         p_message       OUT VARCHAR2);

  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER);

  PROCEDURE print_session_summary;

  PROCEDURE reset_session;

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

  -- Session state. Package variables live for the whole session,
  -- not for one call and not for one transaction.
  g_enrolled        PLS_INTEGER := 0;
  g_rejected        PLS_INTEGER := 0;
  g_scores_saved    PLS_INTEGER := 0;
  g_scores_rejected PLS_INTEGER := 0;
  g_gpa_updated     PLS_INTEGER := 0;
  g_session_start   TIMESTAMP WITH TIME ZONE;
  g_semester        courses.semester%TYPE;

  -- =========================================================
  -- FUNCTION: can_enroll  (PRIVATE)
  -- Purpose : return 'OK' or the first broken rule
  -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
  -- Returns : VARCHAR2 reason, in the required order
  -- Rules   : R1, R2, R3, R4; uses reg_util_pkg.seats_left
  -- =========================================================
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status   students.status%TYPE;
    v_gpa      students.gpa%TYPE;
    v_code     courses.course_code%TYPE;
    v_enrolled PLS_INTEGER;
  BEGIN
    BEGIN
      SELECT status, gpa
      INTO   v_status, v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN reg_constants_pkg.c_reason_student_not_found;
    END;

    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_status_active THEN
      RETURN reg_constants_pkg.c_reason_student_not_active;
    END IF;

    BEGIN
      SELECT course_code
      INTO   v_code
      FROM   courses
      WHERE  course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN reg_constants_pkg.c_reason_course_not_found;
    END;

    SELECT COUNT(*)
    INTO   v_enrolled
    FROM   enrollments
    WHERE  student_id = p_student_id
      AND  course_id = p_course_id;

    IF v_enrolled > 0 THEN
      RETURN reg_constants_pkg.c_reason_already_enrolled;
    END IF;

    IF NVL(reg_util_pkg.seats_left(p_course_id),
           reg_constants_pkg.c_zero) <= reg_constants_pkg.c_zero THEN
      RETURN reg_constants_pkg.c_reason_course_full;
    END IF;

    IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) =
         reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, reg_constants_pkg.c_default_gpa) <
           reg_constants_pkg.c_min_gpa_500 THEN
      RETURN reg_constants_pkg.c_reason_gpa_too_low;
    END IF;

    RETURN reg_constants_pkg.c_ok;
  END can_enroll;

  -- =========================================================
  -- PROCEDURE: log_action  (PRIVATE)
  -- Purpose : write exactly one REGISTRAR_LOG row
  -- Params  : p_action, p_student_id, p_course_id, p_details
  -- Returns : none
  -- Rules   : R8; the only INSERT into REGISTRAR_LOG in the module
  -- =========================================================
  PROCEDURE log_action(p_action     IN registrar_log.action%TYPE,
                       p_student_id IN registrar_log.student_id%TYPE,
                       p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
                       p_details    IN registrar_log.details%TYPE DEFAULT NULL) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
  END log_action;

  -- =========================================================
  -- PROCEDURE: enroll_student (ID version)
  -- Purpose : enroll a student when all rules pass, else reject
  -- Params  : p_student_id IN, p_course_id IN, p_message OUT
  -- Returns : message through p_message
  -- Rules   : R1-R4, R8, R9; counts one enrolled or one rejected
  -- =========================================================
  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_decision VARCHAR2(30);
    v_name     VARCHAR2(120);
    v_code     courses.course_code%TYPE;
  BEGIN
    v_decision := can_enroll(p_student_id, p_course_id);

    IF v_decision = reg_constants_pkg.c_ok THEN
      v_name := reg_util_pkg.student_name(p_student_id);

      SELECT course_code
      INTO   v_code
      FROM   courses
      WHERE  course_id = p_course_id;

      INSERT INTO enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE,
              reg_constants_pkg.c_enrollment_status_active);

      log_action(reg_constants_pkg.c_action_enroll, p_student_id, p_course_id,
                 v_name || ' enrolled in ' || v_code);

      p_message := 'Enrolled: ' || v_name || ' in ' || v_code ||
                   ' (' || g_semester || ')';
      g_enrolled := g_enrolled + 1;
    ELSE
      log_action(reg_constants_pkg.c_action_enroll_rejected,
                 p_student_id, p_course_id, v_decision);
      p_message := 'Rejected: ' || v_decision;
      g_rejected := g_rejected + 1;
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      log_action(reg_constants_pkg.c_action_enroll_rejected,
                 p_student_id, p_course_id, SUBSTR(SQLERRM, 1, 400));
      p_message := 'Rejected: ' || SUBSTR(SQLERRM, 1, 200);
      g_rejected := g_rejected + 1;
  END enroll_student;

  -- =========================================================
  -- PROCEDURE: enroll_student (course-code version)
  -- Purpose : accept the code printed on the paper form
  -- Params  : p_student_id IN, p_course_code IN, p_message OUT
  -- Returns : message through p_message
  -- Rules   : R1-R4, R8, R9; converts the code to an ID and then
  --           calls the ID version so the logic exists only once
  -- =========================================================
  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_code IN  VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id
      INTO   v_course_id
      FROM   courses
      WHERE  course_code = p_course_code;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_course_id := NULL;
    END;

    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  -- =========================================================
  -- PROCEDURE: record_score
  -- Purpose : store a valid score and its letter grade
  -- Params  : p_enrollment_id IN, p_score IN, p_message OUT
  -- Returns : message through p_message
  -- Rules   : R5, R6, R8, R9; counts one saved or one rejected
  -- =========================================================
  PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                         p_score         IN  NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;
  BEGIN
    SELECT (SELECT student_id FROM enrollments WHERE enrollment_id = p_enrollment_id),
           (SELECT course_id  FROM enrollments WHERE enrollment_id = p_enrollment_id),
           (SELECT score      FROM enrollments WHERE enrollment_id = p_enrollment_id)
    INTO   v_student_id, v_course_id, v_old_score
    FROM   dual;

    IF p_score IS NULL OR
       p_score < reg_constants_pkg.c_min_score OR
       p_score > reg_constants_pkg.c_max_score THEN
      log_action(reg_constants_pkg.c_action_score_rejected,
                 v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ': attempted score ' ||
                 NVL(TO_CHAR(p_score), 'NULL') || ' is outside ' ||
                 reg_constants_pkg.c_min_score || '-' ||
                 reg_constants_pkg.c_max_score);
      p_message := 'Rejected: score must be between ' ||
                   reg_constants_pkg.c_min_score || ' and ' ||
                   reg_constants_pkg.c_max_score;
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END IF;

    v_new_score := reg_util_pkg.round_score(p_score);
    v_grade     := reg_util_pkg.letter_grade(v_new_score);

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
      log_action(reg_constants_pkg.c_action_score_rejected,
                 v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ' not found; attempted score ' ||
                 v_new_score);
      p_message := 'Rejected: enrollment not found';
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END IF;

    log_action(reg_constants_pkg.c_action_score, v_student_id, v_course_id,
               'Enrollment ' || p_enrollment_id || ': old score ' ||
               NVL(TO_CHAR(v_old_score), 'none') || ' -> new score ' ||
               v_new_score || ' (' || v_grade || ')');

    p_message := 'Score saved: ' || v_new_score || ' (' || v_grade || ')';
    g_scores_saved := g_scores_saved + 1;
  END record_score;

  -- =========================================================
  -- PROCEDURE: recalculate_gpa
  -- Purpose : recalculate one GPA from the graded scores
  -- Params  : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- Returns : old and new GPA through the OUT parameters
  -- Rules   : R7, R8, R9; counts one GPA update only when the
  --           stored value really changes
  -- =========================================================
  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_old_gpa students.gpa%TYPE;
    v_average NUMBER;
    v_new_gpa students.gpa%TYPE;
  BEGIN
    BEGIN
      SELECT gpa
      INTO   v_old_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
        RETURN;
    END;

    p_old_gpa := v_old_gpa;

    SELECT AVG(score)
    INTO   v_average
    FROM   enrollments
    WHERE  student_id = p_student_id
      AND  score IS NOT NULL;

    IF v_average IS NULL THEN
      p_new_gpa := v_old_gpa;
      RETURN;
    END IF;

    v_new_gpa := ROUND(LEAST(v_average / reg_constants_pkg.c_gpa_divisor,
                             reg_constants_pkg.c_max_gpa), 2);
    p_new_gpa := v_new_gpa;

    IF v_old_gpa IS NULL OR v_new_gpa <> v_old_gpa THEN
      UPDATE students
      SET    gpa = v_new_gpa
      WHERE  student_id = p_student_id;

      log_action(reg_constants_pkg.c_action_gpa_update, p_student_id, NULL,
                 'GPA ' || NVL(TO_CHAR(v_old_gpa), 'none') ||
                 ' -> ' || v_new_gpa);
      g_gpa_updated := g_gpa_updated + 1;
    END IF;
  END recalculate_gpa;

  -- =========================================================
  -- PROCEDURE: print_session_summary
  -- Purpose : print the session counters without writing to DB
  -- Params  : none
  -- Returns : none (DBMS_OUTPUT only)
  -- Rules   : R9 - no COMMIT, ROLLBACK or DML
  -- =========================================================
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== registrar_pkg session summary ===');
    DBMS_OUTPUT.PUT_LINE('Session started     : ' ||
                         TO_CHAR(g_session_start,
                                 'YYYY-MM-DD HH24:MI:SS.FF3 TZH:TZM'));
    DBMS_OUTPUT.PUT_LINE('Students enrolled   : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved        : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected     : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates         : ' || g_gpa_updated);
  END print_session_summary;

  -- =========================================================
  -- PROCEDURE: reset_session
  -- Purpose : set all five session counters back to zero
  -- Params  : none
  -- Returns : none
  -- Rules   : R9 - changes package memory only, never the tables
  -- =========================================================
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled        := 0;
    g_rejected        := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updated     := 0;
  END reset_session;

  -- Initialization section: runs once per database session, the
  -- first time anything in registrar_pkg is referenced.
  BEGIN
    g_session_start := SYSTIMESTAMP;

    BEGIN
      SELECT semester
      INTO   g_semester
      FROM   courses
      WHERE  course_id = (SELECT MIN(course_id) FROM courses);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        g_semester := reg_constants_pkg.c_unknown_semester;
    END;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
