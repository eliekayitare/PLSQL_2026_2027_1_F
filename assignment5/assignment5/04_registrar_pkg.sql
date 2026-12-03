-- =====================================================================
-- PACKAGE: registrar_pkg
-- Purpose: enrollment, scores and GPA (R1-R9)
-- Public : enroll_student (2 versions), record_score,
--          recalculate_gpa, print_session_summary,
--          reset_session
-- Author : isingizwe hugue christopher ID: 28541
-- =====================================================================
CREATE OR REPLACE PACKAGE registrar_pkg AS

  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2);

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

  ---------------------------------------------------------------------
  -- PRIVATE session state (invisible outside the package; lives for
  -- the duration of the database session)
  ---------------------------------------------------------------------
  g_enrolled        PLS_INTEGER := 0;   -- students enrolled
  g_rejected        PLS_INTEGER := 0;   -- enrollments rejected
  g_scores_saved    PLS_INTEGER := 0;   -- scores saved
  g_scores_rejected PLS_INTEGER := 0;   -- scores rejected
  g_gpa_updates     PLS_INTEGER := 0;   -- GPAs updated
  g_session_start   TIMESTAMP;          -- set by initialization section
  g_semester        courses.semester%TYPE;  -- set by initialization section

  ---------------------------------------------------------------------
  -- log_action (PRIVATE)
  -- Purpose : write one row to REGISTRAR_LOG
  -- Params  : p_action     (IN) one of the c_act_* constants
  --           p_student_id (IN) student concerned
  --           p_course_id  (IN) course concerned (may be NULL)
  --           p_details    (IN) free text, cut to 400 characters
  -- Rules   : R8; R9 (no COMMIT, the caller decides)
  ---------------------------------------------------------------------
  PROCEDURE log_action (p_action     IN VARCHAR2,
                        p_student_id IN NUMBER,
                        p_course_id  IN NUMBER,
                        p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
            p_course_id, SUBSTR(p_details, 1, 400));
  END log_action;

  ---------------------------------------------------------------------
  -- can_enroll (PRIVATE)
  -- Purpose : check the enrollment rules in a fixed order
  -- Params  : p_student_id (IN), p_course_id (IN)
  -- Returns : 'OK' or the FIRST failing rule: 'STUDENT NOT FOUND',
  --           'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
  --           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
  -- Rules   : R1, R2, R3, R4
  ---------------------------------------------------------------------
  FUNCTION can_enroll (p_student_id IN NUMBER,
                       p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_seats  NUMBER;
    v_count  NUMBER;
    v_level  NUMBER;
  BEGIN
    -- student exists?
    BEGIN
      SELECT status, gpa
      INTO   v_status, v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'STUDENT NOT FOUND';
    END;

    -- R1: student must be Active
    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- course exists? (seats_left returns NULL for an unknown course)
    v_seats := reg_util_pkg.seats_left(p_course_id);
    IF v_seats IS NULL THEN
      RETURN 'COURSE NOT FOUND';
    END IF;

    -- R2: not already enrolled in this course
    SELECT COUNT(*)
    INTO   v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;
    IF v_count > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3: seats available
    IF v_seats <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    -- R4: 500-level courses need a minimum GPA (level read from the code)
    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = p_course_id;

    v_level := TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+'));
    IF v_level >= reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_advanced THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  ---------------------------------------------------------------------
  -- enroll_student (by course ID)  - the ONLY place with enrollment logic
  -- Purpose : enroll a student in a course if all rules pass
  -- Params  : p_student_id (IN), p_course_id (IN),
  --           p_message (OUT) 'Enrolled: ...' or 'Rejected: <reason>'
  -- Rules   : R1-R4, R8 (logging), R9 (no COMMIT)
  ---------------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(50);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
      INSERT INTO enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
              SYSDATE, reg_constants_pkg.c_enrollment_active);

      SELECT course_code INTO v_code
      FROM   courses
      WHERE  course_id = p_course_id;

      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
      log_action(reg_constants_pkg.c_act_enroll, p_student_id,
                 p_course_id, p_message);
      g_enrolled := g_enrolled + 1;
    ELSE
      p_message := 'Rejected: ' || v_result;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                 p_course_id, p_message);
      g_rejected := g_rejected + 1;
    END IF;
  END enroll_student;

  ---------------------------------------------------------------------
  -- enroll_student (by course CODE)
  -- Purpose : find the course id from the code, then call the ID version
  -- Params  : p_student_id (IN), p_course_code (IN, e.g. 'CS202'),
  --           p_message (OUT)
  -- Rules   : same as the ID version; unknown code -> COURSE NOT FOUND
  ---------------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_code IN  VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id
      INTO   v_course_id
      FROM   courses
      WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                   NULL, p_message || ' (code ' || p_course_code || ')');
        g_rejected := g_rejected + 1;
        RETURN;
    END;

    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  ---------------------------------------------------------------------
  -- record_score
  -- Purpose : validate, round and store a score and its letter grade
  -- Params  : p_enrollment_id (IN), p_score (IN),
  --           p_message (OUT) 'Score saved: 87.5 (B)' or 'Rejected: ...'
  -- Rules   : R5 (range, rounding), R6 (grade), R8 (logging),
  --           R9 (no COMMIT)
  ---------------------------------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                         p_score         IN  NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_score      NUMBER;
    v_old_score  enrollments.score%TYPE;
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_grade      enrollments.grade%TYPE;
  BEGIN
    -- MAX() returns NULL instead of raising NO_DATA_FOUND
    SELECT MAX(score), MAX(student_id), MAX(course_id)
    INTO   v_old_score, v_student_id, v_course_id
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;

    -- R5: score must be inside the allowed range
    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id,
                 v_course_id,
                 'Enrollment ' || p_enrollment_id || ': invalid score '
                 || NVL(TO_CHAR(p_score), 'NULL'));
      p_message := 'Rejected: score must be between '
                   || reg_constants_pkg.c_score_min || ' and '
                   || reg_constants_pkg.c_score_max;
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END IF;

    v_score := reg_util_pkg.round_score(p_score);      -- R5
    v_grade := reg_util_pkg.letter_grade(v_score);     -- R6

    UPDATE enrollments
    SET    score = v_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
      log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                 'Enrollment ' || p_enrollment_id || ' not found');
      p_message := 'Rejected: enrollment not found';
      g_scores_rejected := g_scores_rejected + 1;
    ELSE
      log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                 'Enrollment ' || p_enrollment_id || ': old score '
                 || NVL(TO_CHAR(v_old_score), 'none') || ', new score '
                 || TO_CHAR(v_score));
      p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
      g_scores_saved := g_scores_saved + 1;
    END IF;
  END record_score;

  ---------------------------------------------------------------------
  -- recalculate_gpa
  -- Purpose : recompute a student's GPA from the graded enrollments
  -- Params  : p_student_id (IN), p_old_gpa (OUT), p_new_gpa (OUT)
  --           unknown student -> both OUT values NULL
  -- Rules   : R7 (average / divisor, 2 decimals, capped; only when at
  --           least one score exists), R8 (logs only a real change),
  --           R9 (no COMMIT)
  ---------------------------------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg NUMBER;
  BEGIN
    SELECT gpa
    INTO   p_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;

    SELECT ROUND(AVG(score), 2)
    INTO   v_avg
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    -- nothing graded: keep the old GPA, no update, no log
    IF v_avg IS NULL THEN
      p_new_gpa := p_old_gpa;
      RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
                             reg_constants_pkg.c_gpa_decimals),
                       reg_constants_pkg.c_gpa_max);

    IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
      UPDATE students
      SET    gpa = p_new_gpa
      WHERE  student_id = p_student_id;

      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'NULL')
                 || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
      g_gpa_updates := g_gpa_updates + 1;
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
  END recalculate_gpa;

  ---------------------------------------------------------------------
  -- print_session_summary
  -- Purpose : print the session counters and the session start time
  -- Params  : none. Writes nothing to the database.
  ---------------------------------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- registrar_pkg session summary ---');
    DBMS_OUTPUT.PUT_LINE('Session started : '
                         || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_semester);
    DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
  END print_session_summary;

  ---------------------------------------------------------------------
  -- reset_session
  -- Purpose : set all session counters back to zero
  -- Params  : none (the session start time is not changed)
  ---------------------------------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled        := 0;
    g_rejected        := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;
  END reset_session;

-- ---------------------------------------------------------------------
-- Initialization section: runs ONCE per session, the first time any
-- element of the package is used.
-- ---------------------------------------------------------------------
BEGIN
  g_session_start := SYSTIMESTAMP;

  SELECT MAX(semester)
  INTO   g_semester
  FROM   courses;

  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

SHOW ERRORS PACKAGE registrar_pkg
SHOW ERRORS PACKAGE BODY registrar_pkg