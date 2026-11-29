-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Uwera Justine| ID: 28866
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

  -- ---------- private session state ----------
  g_started      TIMESTAMP;
  g_semester     courses.semester%TYPE;
  g_enrolled     PLS_INTEGER := 0;
  g_rejected     PLS_INTEGER := 0;
  g_scores_ok    PLS_INTEGER := 0;
  g_scores_rej   PLS_INTEGER := 0;
  g_gpa_updates  PLS_INTEGER := 0;

  -- ---------- private routines ----------
  -- log_action: writes ONE row to REGISTRAR_LOG (R8). No COMMIT (R9).
  -- Params: action name, student id, course id, details text
  PROCEDURE log_action(p_action IN VARCHAR2, p_student_id IN NUMBER,
                       p_course_id IN NUMBER, p_details IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log(log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

  -- can_enroll: returns 'OK' or the FIRST failing rule (R1-R4)
  -- Order: student found, active, course found, not enrolled, seats, GPA
  FUNCTION can_enroll(p_student_id IN NUMBER, p_course_id IN NUMBER)
    RETURN VARCHAR2 IS
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
    v_cnt     PLS_INTEGER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa
      FROM students WHERE student_id = p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;
    IF v_status IS NULL OR v_status <> reg_constants_pkg.c_status_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;
    BEGIN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;
    SELECT COUNT(*) INTO v_cnt FROM enrollments
     WHERE student_id = p_student_id AND course_id = p_course_id
       AND status = reg_constants_pkg.c_enr_active;
    IF v_cnt > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;
    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN RETURN 'COURSE FULL'; END IF;
    -- 500-level: first digit of the numeric part of the code is 5
    IF REGEXP_LIKE(v_code, '[A-Za-z]+5[0-9]{2}$')
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;
    RETURN 'OK';
  END can_enroll;

  -- ---------- public routines ----------

  -- enroll_student (by id): applies R1-R4, R8; counts enrolled/rejected
  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_id IN NUMBER,
                           p_message OUT VARCHAR2) IS
    v_check VARCHAR2(40);
    v_code  courses.course_code%TYPE;
  BEGIN
    v_check := can_enroll(p_student_id, p_course_id);
    IF v_check <> 'OK' THEN
      p_message := 'Rejected: ' || v_check;
      g_rejected := g_rejected + 1;
      log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, p_course_id, p_message);
    ELSE
      INSERT INTO enrollments(enrollment_id, student_id, course_id, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
        reg_constants_pkg.c_enr_active);
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) ||
                   ' in ' || v_code || ' (' || g_semester || ')';
      g_enrolled := g_enrolled + 1;
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
    END IF;
  END enroll_student;

  -- enroll_student (by code): finds the id, then calls the ID version
  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_code IN VARCHAR2,
                           p_message OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id FROM courses WHERE course_code = p_course_code;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        g_rejected := g_rejected + 1;
        log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, NULL,
                   p_message || ' (' || p_course_code || ')');
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  -- record_score: validates range (R5), rounds, stores score + grade (R6), logs (R8)
  PROCEDURE record_score(p_enrollment_id IN NUMBER, p_score IN NUMBER,
                         p_message OUT VARCHAR2) IS
    v_student enrollments.student_id%TYPE;
    v_course  enrollments.course_id%TYPE;
    v_final   NUMBER;
    v_grade   VARCHAR2(2);
  BEGIN
    BEGIN
      SELECT student_id, course_id INTO v_student, v_course
      FROM enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      p_message := 'Rejected: ENROLLMENT NOT FOUND';
      g_scores_rej := g_scores_rej + 1;
      log_action(reg_constants_pkg.c_act_score_rej, NULL, NULL,
                 p_message || ' (id ' || p_enrollment_id || ')');
      RETURN;
    END;
    IF p_score IS NULL OR p_score < reg_constants_pkg.c_score_min
       OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_score_min ||
                   ' and ' || reg_constants_pkg.c_score_max;
      g_scores_rej := g_scores_rej + 1;
      log_action(reg_constants_pkg.c_act_score_rej, v_student, v_course,
                 p_message || ' (got ' || NVL(TO_CHAR(p_score), 'NULL') || ')');
    ELSE
      v_final := reg_util_pkg.round_score(p_score);
      v_grade := reg_util_pkg.letter_grade(v_final);
      UPDATE enrollments SET score = v_final, grade = v_grade
       WHERE enrollment_id = p_enrollment_id;
      p_message := 'Score saved: ' || TO_CHAR(v_final, 'FM990.0') || ' (' || v_grade || ')';
      g_scores_ok := g_scores_ok + 1;
      log_action(reg_constants_pkg.c_act_score, v_student, v_course, p_message);
    END IF;
  END record_score;

  -- recalculate_gpa: R7. avg(graded)/divisor, 2 decimals, capped; only if graded exist
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER, p_old_gpa OUT NUMBER,
                            p_new_gpa OUT NUMBER) IS
    v_avg NUMBER;
    v_n   PLS_INTEGER;
  BEGIN
    BEGIN
      SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL; p_new_gpa := NULL; RETURN;
    END;
    SELECT COUNT(score), AVG(score) INTO v_n, v_avg
    FROM enrollments WHERE student_id = p_student_id AND score IS NOT NULL;
    IF v_n = 0 THEN
      p_new_gpa := p_old_gpa;            -- nothing graded: leave GPA alone
    ELSE
      p_new_gpa := LEAST(reg_constants_pkg.c_gpa_max,
                         ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2));
      UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
      g_gpa_updates := g_gpa_updates + 1;
      log_action(reg_constants_pkg.c_act_gpa, p_student_id, NULL,
                 'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
    END IF;
  END recalculate_gpa;

  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Registrar session summary ---');
    DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_started, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Students enrolled   : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved        : ' || g_scores_ok);
    DBMS_OUTPUT.PUT_LINE('Scores rejected     : ' || g_scores_rej);
    DBMS_OUTPUT.PUT_LINE('GPA updates         : ' || g_gpa_updates);
  END print_session_summary;

  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0; g_rejected := 0; g_scores_ok := 0;
    g_scores_rej := 0; g_gpa_updates := 0;
  END reset_session;

-- Initialization section: runs ONCE per session, on first reference to the package
BEGIN
  g_started := SYSTIMESTAMP;
  SELECT MAX(semester) INTO g_semester FROM courses;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS
