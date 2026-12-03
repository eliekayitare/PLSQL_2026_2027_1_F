-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Ingabire Alicia| ID: 20251SEN126
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg AS
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id IN NUMBER,
                           p_message OUT VARCHAR2);

  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message OUT VARCHAR2);

  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score IN NUMBER,
                         p_message OUT VARCHAR2);

  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa OUT NUMBER,
                            p_new_gpa OUT NUMBER);

  PROCEDURE print_session_summary;
  PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

  -- ===== PRIVATE session state (not visible outside the body) =====
  g_enrolled NUMBER := 0;
  g_rejected NUMBER := 0;
  g_scores_saved NUMBER := 0;
  g_scores_rejected NUMBER := 0;
  g_gpa_updates NUMBER := 0;
  g_session_start TIMESTAMP;
  g_semester courses.semester%TYPE;

  -- ---------------------------------------------------------
  -- log_action (PRIVATE) | Purpose: write one row to REGISTRAR_LOG
  -- Params: action, student id, course id, details | Rule: R8, R9 (no COMMIT)
  -- ---------------------------------------------------------
  PROCEDURE log_action(p_action IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id IN NUMBER,
                       p_details IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

  -- ---------------------------------------------------------
  -- can_enroll (PRIVATE) | Purpose: first failing rule or 'OK'
  -- Params: student id, course id | Rules: R1, R2, R3, R4
  -- Order: STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
  --        ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
  -- ---------------------------------------------------------
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_count  NUMBER;
    v_seats  NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM students
      WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;

    IF NVL(v_status, '?') <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code
      FROM   courses
      WHERE  course_id = p_course_id;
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

    v_seats := reg_util_pkg.seats_left(p_course_id);
    IF v_seats <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    -- 500-level = numeric part of the code is 500 or more (e.g. CS501)
    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) >= reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  -- ---------------------------------------------------------
  -- enroll_student (by course id) | Purpose: the ONLY enrollment logic
  -- Params: student id, course id, OUT message | Rules: R1-R4, R8, R9
  -- ---------------------------------------------------------
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message  OUT VARCHAR2) IS
    v_result VARCHAR2(30);
    v_code courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
      SELECT course_code INTO v_code
      FROM courses
      WHERE course_id = p_course_id;

      INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, reg_constants_pkg.c_enroll_active);

      g_enrolled := g_enrolled + 1;
      p_message  := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                    || ' in ' || v_code || ' (' || g_semester || ')';
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
    ELSE
      g_rejected := g_rejected + 1;
      p_message  := 'Rejected: ' || v_result;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
    END IF;
  END enroll_student;

  -- ---------------------------------------------------------
  -- enroll_student (by course code) | Purpose: find the id, then call the ID version
  -- Params: student id, course code, OUT message
  -- ---------------------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id
      FROM courses
      WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        g_rejected := g_rejected + 1;
        p_message  := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                   p_message || ' (' || p_course_code || ')');
        RETURN;
    END;

    enroll_student(p_student_id, v_course_id, p_message);  -- NUMBER -> ID version
  END enroll_student;

  -- ---------------------------------------------------------
  -- record_score | Purpose: validate, round, store score and grade
  -- Params: enrollment id, score, OUT message | Rules: R5, R6, R8, R9
  -- ---------------------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score IN NUMBER,
                         p_message OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_rounded NUMBER;
    v_grade VARCHAR2(2);
  BEGIN
    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      g_scores_rejected := g_scores_rejected + 1;
      p_message := 'Rejected: score must be between '
                   || reg_constants_pkg.c_score_min || ' and '
                   || reg_constants_pkg.c_score_max;
      log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                 'Enrollment ' || p_enrollment_id || ': ' || p_message);
      RETURN;
    END IF;

    BEGIN
      SELECT student_id, course_id INTO v_student_id, v_course_id
      FROM enrollments
      WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        g_scores_rejected := g_scores_rejected + 1;
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                   'Enrollment ' || p_enrollment_id || ': ' || p_message);
        RETURN;
    END;

    v_rounded := reg_util_pkg.round_score(p_score);
    v_grade   := reg_util_pkg.letter_grade(v_rounded);

    UPDATE enrollments
    SET score = v_rounded,
        grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    g_scores_saved := g_scores_saved + 1;
    p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
    log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
               'Enrollment ' || p_enrollment_id || ': ' || p_score
               || ' stored as ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')');
  END record_score;

  -- ---------------------------------------------------------
  -- recalculate_gpa | Purpose: GPA = avg(graded scores)/25, 2 decimals, max 4
  -- Params: student id, OUT old gpa, OUT new gpa | Rules: R7, R8, R9
  -- Only recalculated when at least one course is graded.
  -- ---------------------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa OUT NUMBER,
                            p_new_gpa OUT NUMBER) IS
    v_graded NUMBER;
    v_avg    NUMBER;
  BEGIN
    BEGIN
      SELECT gpa INTO p_old_gpa
      FROM students
      WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
        RETURN;
    END;

    SELECT COUNT(score), AVG(score)
    INTO v_graded, v_avg
    FROM enrollments
    WHERE student_id = p_student_id
    AND score IS NOT NULL;

    IF v_graded = 0 THEN
      p_new_gpa := p_old_gpa;           -- nothing graded: leave GPA alone
    ELSE
      p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                         reg_constants_pkg.c_gpa_max);

      UPDATE students
      SET gpa = p_new_gpa
      WHERE student_id = p_student_id;

      g_gpa_updates := g_gpa_updates + 1;
      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'GPA ' || TO_CHAR(p_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
    END IF;
  END recalculate_gpa;

  -- ---------------------------------------------------------
  -- print_session_summary | Purpose: show counters and session start time
  -- No data is read or written.
  -- ---------------------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== Registrar session summary =====');
    DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
  END print_session_summary;

  -- ---------------------------------------------------------
  -- reset_session | Purpose: set all counters back to zero
  -- ---------------------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0;
    g_rejected := 0;
    g_scores_saved := 0;
    g_scores_rejected := 0;
    g_gpa_updates := 0;
  END reset_session;

-- ===== INITIALIZATION SECTION: runs once per session, on first reference =====
BEGIN
  g_session_start := SYSTIMESTAMP;

  BEGIN
    -- "Current" semester = the most common semester value in COURSES.
    -- Change this query if your data defines the current semester differently.
    SELECT semester
    INTO   g_semester
    FROM  (SELECT semester
           FROM courses
           WHERE semester IS NOT NULL
           GROUP BY semester
           ORDER BY COUNT(*) DESC)
    WHERE  ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      g_semester := 'Unknown semester';
  END;

  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

SHOW ERRORS PACKAGE BODY registrar_pkg