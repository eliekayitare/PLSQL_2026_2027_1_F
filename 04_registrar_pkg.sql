-- ===========================================
-- PACKAGE : registrar_pkg   Phase 3
-- Purpose : enrollment, scores and GPA (R1-R9), with session counters
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, session counters, start time, semester
--Names: Manirarora Remy 
-- ID:28949
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE registrar_pkg IS
  -- Enroll by course ID
  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_id   IN  NUMBER,
                           p_message     OUT VARCHAR2);

  -- Enroll by course code (e.g. 'CS202')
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
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  ---------------------------------------------------------------------
  -- PRIVATE SESSION STATE (3.4): lives in this session's memory only.
  -- It is NOT part of any transaction, so ROLLBACK does not touch it.
  ---------------------------------------------------------------------
  g_enrolled        NUMBER := 0;   -- students enrolled
  g_enroll_rejected NUMBER := 0;   -- enrollments rejected
  g_scores_saved    NUMBER := 0;   -- scores saved
  g_scores_rejected NUMBER := 0;   -- scores rejected
  g_gpa_updates     NUMBER := 0;   -- GPAs updated
  g_session_start   TIMESTAMP;     -- set by the initialization section
  g_semester        courses.semester%TYPE;  -- set by the initialization section

  ---------------------------------------------------------------------
  -- log_action (PRIVATE) : writes ONE row to REGISTRAR_LOG.
  -- Parameters : p_action (one of the c_act_* constants), p_student_id,
  --              p_course_id, p_details
  -- Rules      : R8 (every action is logged), R9 (no COMMIT: caller decides)
  -- Why private: it writes to the log table; outside code could forge
  --              log entries if it could call it directly.
  ---------------------------------------------------------------------
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

  ---------------------------------------------------------------------
  -- can_enroll (PRIVATE) : returns 'OK' or the FIRST failing rule, checked
  -- in this order: STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
  -- ALREADY ENROLLED, COURSE FULL, GPA TOO LOW.
  -- Parameters : p_student_id, p_course_id (IN NUMBER)
  -- Rules      : R1, R2, R3, R4
  -- Why private: it is only a building block of enroll_student; callers
  --              should get the decision through enroll_student's message.
  ---------------------------------------------------------------------
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_code        courses.course_code%TYPE;
    v_course_id   courses.course_id%TYPE;
    v_existing    NUMBER;
    v_seats       NUMBER;
    v_level_digits VARCHAR2(3);
  BEGIN
    -- R1: the student must exist and be Active
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- The course must exist
    BEGIN
      SELECT course_id, course_code INTO v_course_id, v_code
      FROM   courses
      WHERE  course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN 'COURSE NOT FOUND';
    END;

    -- R2: not enrolled twice in the same course
    SELECT COUNT(*) INTO v_existing
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_existing > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    -- R3: a free seat must be left (uses the shared function)
    v_seats := reg_util_pkg.seats_left(p_course_id);
    IF v_seats IS NULL OR v_seats <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    -- R4: 500-level courses (code ends in 5xx) need a minimum GPA
    IF REGEXP_LIKE(v_code, '[0-9]{3}$') THEN
      v_level_digits := REGEXP_SUBSTR(v_code, '[0-9]{3}$');
      IF TRUNC(TO_NUMBER(v_level_digits), -2) = reg_constants_pkg.c_advanced_level
         AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
        RETURN 'GPA TOO LOW';
      END IF;
    END IF;

    RETURN 'OK';
  END can_enroll;

  ---------------------------------------------------------------------
  -- enroll_student (by course ID) : the ONLY place with the enrollment logic.
  -- Parameters : p_student_id IN, p_course_id IN, p_message OUT
  -- Rules      : R1-R4 (via can_enroll), R8 (log), R9 (no COMMIT)
  -- Message    : 'Enrolled: [name] in [course code] ([semester])'
  --              or 'Rejected: [reason]'
  ---------------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id IN  NUMBER,
                           p_course_id  IN  NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_reason VARCHAR2(50);
    v_code   courses.course_code%TYPE;
    v_name   VARCHAR2(200);
  BEGIN
    v_reason := can_enroll(p_student_id, p_course_id);

    IF v_reason <> 'OK' THEN
      -- rejected: message, log and counter
      p_message := 'Rejected: ' || v_reason;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id,
                 p_course_id, p_message);
      g_enroll_rejected := g_enroll_rejected + 1;
    ELSE
      v_name := reg_util_pkg.student_name(p_student_id);

      SELECT course_code INTO v_code
      FROM   courses
      WHERE  course_id = p_course_id;

      INSERT INTO enrollments (enrollment_id, student_id, course_id,
                               enrollment_date, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE,
              reg_constants_pkg.c_enrollment_active);

      p_message := 'Enrolled: ' || v_name || ' in ' || v_code ||
                   ' (' || g_semester || ')';
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
                 p_message);
      g_enrolled := g_enrolled + 1;
    END IF;
  END enroll_student;

  ---------------------------------------------------------------------
  -- enroll_student (by course CODE) : finds the course id, then CALLS the
  -- ID version so the enrollment logic exists only once.
  -- Parameters : p_student_id IN, p_course_code IN, p_message OUT
  -- Rules      : same as the ID version; unknown code -> COURSE NOT FOUND
  ---------------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                           p_course_code IN  VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id
      FROM   courses
      WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                   p_message || ' (code ' || p_course_code || ')');
        g_enroll_rejected := g_enroll_rejected + 1;
        RETURN;
    END;

    enroll_student(p_student_id, v_course_id, p_message);  -- NUMBER -> ID version
  END enroll_student;

  ---------------------------------------------------------------------
  -- record_score : validates, rounds, stores score + letter grade.
  -- Parameters : p_enrollment_id IN, p_score IN, p_message OUT
  -- Rules      : R5 (range and rounding), R6 (grade), R8 (log), R9
  -- Message    : 'Score saved: 87.5 (B)' or 'Rejected: [reason]'
  ---------------------------------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                         p_score         IN  NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_new_score  NUMBER;
    v_grade      VARCHAR2(2);
    v_text       VARCHAR2(20);
  BEGIN
    -- the enrollment must exist
    BEGIN
      SELECT student_id, course_id, score
      INTO   v_student_id, v_course_id, v_old_score
      FROM   enrollments
      WHERE  enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                   p_message || ' (enrollment ' || p_enrollment_id || ')');
        g_scores_rejected := g_scores_rejected + 1;
        RETURN;
    END;

    -- R5: score must be present and inside the allowed range
    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: SCORE MUST BE BETWEEN ' ||
                   reg_constants_pkg.c_score_min || ' AND ' ||
                   reg_constants_pkg.c_score_max;
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                 p_message || ' (given: ' || NVL(TO_CHAR(p_score), 'NULL') || ')');
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END IF;

    -- R5 + R6: round, then find the letter grade
    v_new_score := reg_util_pkg.round_score(p_score);
    v_grade     := reg_util_pkg.letter_grade(v_new_score);

    UPDATE enrollments
    SET    score = v_new_score,
           grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    -- TO_CHAR(0.5) gives '.5', so a leading zero is added for display
    v_text := TO_CHAR(v_new_score);
    IF SUBSTR(v_text, 1, 1) = '.' THEN
      v_text := '0' || v_text;
    END IF;

    p_message := 'Score saved: ' || v_text || ' (' || v_grade || ')';
    log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
               p_message || ' (old score: ' || NVL(TO_CHAR(v_old_score), 'none') || ')');
    g_scores_saved := g_scores_saved + 1;
  END record_score;

  ---------------------------------------------------------------------
  -- recalculate_gpa : GPA = average graded score / divisor, 2 decimals,
  -- never above the maximum. Only changes the GPA when at least one
  -- course is graded.
  -- Parameters : p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  --              (both NULL when the student does not exist; equal when
  --               nothing is graded yet)
  -- Rules      : R7, R8 (log), R9
  ---------------------------------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
    v_graded  NUMBER;
    v_average NUMBER;
  BEGIN
    p_old_gpa := NULL;
    p_new_gpa := NULL;

    BEGIN
      SELECT gpa INTO v_old_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RETURN;                          -- unknown student: both OUT stay NULL
    END;

    SELECT COUNT(score), AVG(score)
    INTO   v_graded, v_average
    FROM   enrollments
    WHERE  student_id = p_student_id;

    p_old_gpa := v_old_gpa;

    IF v_graded = 0 THEN
      p_new_gpa := v_old_gpa;            -- nothing graded: GPA is not touched
      RETURN;
    END IF;

    v_new_gpa := LEAST(ROUND(v_average / reg_constants_pkg.c_gpa_divisor, 2),
                       reg_constants_pkg.c_gpa_max);

    UPDATE students
    SET    gpa = v_new_gpa
    WHERE  student_id = p_student_id;

    p_new_gpa := v_new_gpa;
    log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
               'GPA ' || NVL(TO_CHAR(v_old_gpa), 'none') || ' -> ' || v_new_gpa);
    g_gpa_updates := g_gpa_updates + 1;
  END recalculate_gpa;

  ---------------------------------------------------------------------
  -- print_session_summary : prints the counters and the session start time.
  -- Writes nothing to the database.
  ---------------------------------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== REGISTRAR SESSION SUMMARY =====');
    DBMS_OUTPUT.PUT_LINE('Session started   : ' ||
                         TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Semester          : ' || g_semester);
    DBMS_OUTPUT.PUT_LINE('Students enrolled : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected : ' || g_enroll_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved      : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected   : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates       : ' || g_gpa_updates);
    DBMS_OUTPUT.PUT_LINE('=====================================');
  END print_session_summary;

  ---------------------------------------------------------------------
  -- reset_session : sets all five counters back to zero.
  ---------------------------------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled        := 0;
    g_enroll_rejected := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;
  END reset_session;

-- INITIALIZATION SECTION: runs ONCE per session, the first time anything in
-- this package is used.
BEGIN
  g_session_start := SYSTIMESTAMP;

  -- current semester = the semester that most courses belong to
  BEGIN
    SELECT semester INTO g_semester
    FROM  (SELECT semester
           FROM   courses
           GROUP  BY semester
           ORDER  BY COUNT(*) DESC, semester DESC)
    WHERE ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      g_semester := 'Unknown semester';
  END;

  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS


DECLARE
    v_message VARCHAR2(500);
BEGIN
    -- Valid score
    registrar_pkg.record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('TEST 9: ' || v_message);

    -- Invalid score
    registrar_pkg.record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('TEST 10: ' || v_message);
END;
/



DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/




DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/


BEGIN
    registrar_pkg.print_session_summary;
END;
/


SELECT *
FROM registrar_log;