-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, reject_enroll, session counters,
--           g_start_time, g_semester
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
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
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  -- ===== PRIVATE session state (lives for one database session) =====
  g_enrolled         NUMBER := 0;
  g_enroll_rejected  NUMBER := 0;
  g_scores_saved     NUMBER := 0;
  g_scores_rejected  NUMBER := 0;
  g_gpa_updates      NUMBER := 0;
  g_start_time       TIMESTAMP;
  g_semester         VARCHAR2(20);

  -- ---------------------------------------------------------------
  -- log_action (PRIVATE): writes one row to REGISTRAR_LOG (R8).
  -- Params: p_action, p_student_id, p_course_id, p_details
  -- Rules : R8, R9 (no COMMIT)
  -- ---------------------------------------------------------------
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
            p_course_id, SUBSTR(p_details, 1, 400));
  END log_action;

  -- ---------------------------------------------------------------
  -- can_enroll (PRIVATE): returns 'OK' or the FIRST failing rule.
  -- Params: p_student_id, p_course_id
  -- Rules : R1, R2, R3, R4
  -- ---------------------------------------------------------------
  FUNCTION can_enroll(p_student_id IN NUMBER,
                      p_course_id  IN NUMBER) RETURN VARCHAR2 IS
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_cnt    NUMBER;
    v_level  NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM   students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;

    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_status_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code
      FROM   courses WHERE course_id = p_course_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*) INTO v_cnt
    FROM   enrollments
    WHERE  student_id = p_student_id AND course_id = p_course_id;
    IF v_cnt > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    IF NVL(reg_util_pkg.seats_left(p_course_id), 0) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    v_level := TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+'));
    IF v_level >= reg_constants_pkg.c_advanced_level
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  -- ---------------------------------------------------------------
  -- reject_enroll (PRIVATE): logs a rejected enrollment, counts it and
  -- builds the message, so this logic exists only once.
  -- Rules : R8
  -- ---------------------------------------------------------------
  PROCEDURE reject_enroll(p_student_id IN NUMBER,
                          p_course_id  IN NUMBER,
                          p_reason     IN VARCHAR2,
                          p_message    OUT VARCHAR2) IS
  BEGIN
    log_action(reg_constants_pkg.c_act_enroll_rejected,
               p_student_id, p_course_id, p_reason);
    g_enroll_rejected := g_enroll_rejected + 1;
    p_message := 'Rejected: ' || p_reason;
  END reject_enroll;

  -- ---------------------------------------------------------------
  -- enroll_student (by course id)
  -- Params: p_student_id IN, p_course_id IN, p_message OUT
  -- Rules : R1-R4 (via can_enroll), R8, R9
  -- ---------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(40);
    v_code   courses.course_code%TYPE;
    v_new_id NUMBER;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result <> 'OK' THEN
      reject_enroll(p_student_id, p_course_id, v_result, p_message);
      RETURN;
    END IF;

    SELECT course_code INTO v_code
    FROM   courses WHERE course_id = p_course_id;

    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_new_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id,
                             enrollment_date, status)
    VALUES (v_new_id, p_student_id, p_course_id, SYSDATE,
            reg_constants_pkg.c_enroll_active);

    log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id,
               'Enrolled in ' || v_code || ' (enrollment ' || v_new_id || ')');
    g_enrolled := g_enrolled + 1;

    p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                 || ' in ' || v_code || ' (' || g_semester || ')';
  EXCEPTION
    WHEN OTHERS THEN
      reject_enroll(p_student_id, p_course_id, SUBSTR(SQLERRM, 1, 200), p_message);
  END enroll_student;

  -- ---------------------------------------------------------------
  -- enroll_student (by course code): finds the id, then calls the id
  -- version so the enrollment logic exists only once.
  -- Params: p_student_id IN, p_course_code IN, p_message OUT
  -- ---------------------------------------------------------------
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id
      FROM   courses
      WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        reject_enroll(p_student_id, NULL, 'COURSE NOT FOUND', p_message);
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  -- ---------------------------------------------------------------
  -- record_score: validate (R5), round, store score and grade (R6).
  -- Params: p_enrollment_id IN, p_score IN, p_message OUT
  -- Rules : R5, R6, R8, R9
  -- ---------------------------------------------------------------
  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
    v_old_score  enrollments.score%TYPE;
    v_score      NUMBER;
    v_grade      VARCHAR2(2);
    v_reason     VARCHAR2(200);
  BEGIN
    BEGIN
      SELECT student_id, course_id, score
      INTO   v_student_id, v_course_id, v_old_score
      FROM   enrollments
      WHERE  enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_reason := 'ENROLLMENT NOT FOUND';
    END;

    IF v_reason IS NULL AND (p_score IS NULL
       OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max) THEN
      v_reason := 'SCORE MUST BE BETWEEN ' || reg_constants_pkg.c_score_min
                  || ' AND ' || reg_constants_pkg.c_score_max;
    END IF;

    IF v_reason IS NOT NULL THEN
      log_action(reg_constants_pkg.c_act_score_rejected, v_student_id,
                 v_course_id, 'Enrollment ' || p_enrollment_id || ': ' || v_reason);
      g_scores_rejected := g_scores_rejected + 1;
      p_message := 'Rejected: ' || v_reason;
      RETURN;
    END IF;

    v_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_score);

    UPDATE enrollments
    SET    score = v_score, grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
               'Enrollment ' || p_enrollment_id || ': '
               || NVL(TO_CHAR(v_old_score), 'none') || ' -> ' || v_score
               || ' (' || v_grade || ')');
    g_scores_saved := g_scores_saved + 1;

    p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0')
                 || ' (' || v_grade || ')';
  END record_score;

  -- ---------------------------------------------------------------
  -- recalculate_gpa: average graded score / divisor, capped (R7).
  -- Params: p_student_id IN, p_old_gpa OUT, p_new_gpa OUT
  -- Rules : R7, R8, R9. No update when nothing is graded.
  -- ---------------------------------------------------------------
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg NUMBER;
    v_cnt NUMBER;
  BEGIN
    BEGIN
      SELECT gpa INTO p_old_gpa
      FROM   students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL;
        p_new_gpa := NULL;
        RETURN;
    END;

    SELECT AVG(score), COUNT(score) INTO v_avg, v_cnt
    FROM   enrollments
    WHERE  student_id = p_student_id AND score IS NOT NULL;

    IF v_cnt = 0 THEN
      p_new_gpa := p_old_gpa;           -- nothing graded: GPA unchanged
      RETURN;
    END IF;

    p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                       reg_constants_pkg.c_gpa_max);

    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;

    log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
               'GPA ' || TO_CHAR(p_old_gpa, 'FM0.00') || ' -> '
               || TO_CHAR(p_new_gpa, 'FM0.00'));
    g_gpa_updates := g_gpa_updates + 1;
  END recalculate_gpa;

  -- ---------------------------------------------------------------
  -- print_session_summary
  -- Purpose : prints the session counters and the session start time
  -- Params  : none
  -- Rules   : R8 (summary only, writes nothing to the database)
  -- ---------------------------------------------------------------
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== Session summary =====');
    DBMS_OUTPUT.PUT_LINE('Session started : '
                         || TO_CHAR(g_start_time, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_enroll_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
  END print_session_summary;

  -- ---------------------------------------------------------------
  -- reset_session
  -- Purpose : sets every session counter back to zero
  -- Params  : none
  -- Rules   : none (session state only)
  -- ---------------------------------------------------------------
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled        := 0;
    g_enroll_rejected := 0;
    g_scores_saved    := 0;
    g_scores_rejected := 0;
    g_gpa_updates     := 0;
  END reset_session;

-- ===== INITIALIZATION SECTION: runs once per session, on first use =====
BEGIN
  g_start_time := SYSTIMESTAMP;
  BEGIN
    -- current semester = the semester used by most courses
    SELECT semester INTO g_semester
    FROM  (SELECT semester FROM courses
           WHERE  semester IS NOT NULL
           GROUP  BY semester
           ORDER  BY COUNT(*) DESC, semester DESC)
    WHERE ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN g_semester := 'Unknown semester';
  END;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS
