NAMES:UWASE QUESIE
ID:29208

-- ===================================
-- PACKAGE : registrar_pkg
-- Purpose : Phase 3 - Enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (x2), record_score, recalculate_gpa, 
--           print_session_summary, reset_session
-- Author  : [Your Name] | ID: [Your ID]
-- ===================================

CREATE OR REPLACE PACKAGE registrar_pkg IS
  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_id  IN NUMBER, p_message OUT VARCHAR2);
  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_code IN VARCHAR2, p_message OUT VARCHAR2);
  PROCEDURE record_score(p_enrollment_id IN NUMBER, p_score IN NUMBER, p_message OUT VARCHAR2);
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER);
  PROCEDURE print_session_summary;
  PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

  g_enrolled         PLS_INTEGER := 0;
  g_rejected         PLS_INTEGER := 0;
  g_scores_saved     PLS_INTEGER := 0;
  g_scores_rejected  PLS_INTEGER := 0;
  g_gpa_updated      PLS_INTEGER := 0;
  g_session_start    TIMESTAMP;
  g_semester         VARCHAR2(20);

  FUNCTION can_enroll(p_student_id NUMBER, p_course_id NUMBER) RETURN VARCHAR2 IS
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
    v_seats   NUMBER;
    v_dups    NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND'; END;

    IF v_status <> reg_constants_pkg.c_status_active THEN RETURN 'STUDENT NOT ACTIVE'; END IF;

    BEGIN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND'; END;

    SELECT COUNT(*) INTO v_dups FROM enrollments WHERE student_id = p_student_id AND course_id = p_course_id;
    IF v_dups > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

    v_seats := reg_util_pkg.seats_left(p_course_id);
    IF v_seats IS NOT NULL AND v_seats <= 0 THEN RETURN 'COURSE FULL'; END IF;

    IF v_code LIKE '___5%' AND NVL(v_gpa,0) < reg_constants_pkg.c_gpa_min_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  PROCEDURE log_action(p_action VARCHAR2, p_student_id NUMBER, p_course_id NUMBER, p_details VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log(log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
  END log_action;

  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_id IN NUMBER, p_message OUT VARCHAR2) IS
    v_check VARCHAR2(30);
    v_name  VARCHAR2(200);
    v_code  VARCHAR2(20);
    v_sem   VARCHAR2(20);
    v_new_enrollment_id NUMBER;
  BEGIN
    v_check := can_enroll(p_student_id, p_course_id);
    
    IF v_check <> 'OK' THEN
      p_message := 'Rejected: ' || v_check;
      log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id, p_course_id, v_check);
      g_rejected := g_rejected + 1;
      RETURN;
    END IF;

    SELECT course_code, semester INTO v_code, v_sem FROM courses WHERE course_id = p_course_id;
    SELECT NVL(MAX(enrollment_id),0)+1 INTO v_new_enrollment_id FROM enrollments;

    INSERT INTO enrollments(enrollment_id, student_id, course_id, score, grade, status)
    VALUES (v_new_enrollment_id, p_student_id, p_course_id, NULL, NULL, reg_constants_pkg.c_status_active);

    v_name := reg_util_pkg.student_name(p_student_id);
    p_message := 'Enrolled: ' || v_name || ' in ' || v_code || ' (' || v_sem || ')';
    
    log_action(reg_constants_pkg.c_log_enroll, p_student_id, p_course_id, p_message);
    g_enrolled := g_enrolled + 1;
  END enroll_student;

  PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_code IN VARCHAR2, p_message OUT VARCHAR2) IS
    v_course_id NUMBER;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id FROM courses WHERE course_code = UPPER(p_course_code);
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id, NULL, 'COURSE NOT FOUND');
        g_rejected := g_rejected + 1;
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  PROCEDURE record_score(p_enrollment_id IN NUMBER, p_score IN NUMBER, p_message OUT VARCHAR2) IS
    v_student NUMBER; v_course NUMBER; v_rounded NUMBER;
  BEGIN
    IF p_score IS NULL OR p_score < reg_constants_pkg.c_score_min OR p_score > reg_constants_pkg.c_score_max THEN
      p_message := 'Rejected: score out of range';
      log_action(reg_constants_pkg.c_log_score_rejected, NULL, NULL, 'enrollment ' || p_enrollment_id);
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END IF;

    v_rounded := reg_util_pkg.round_score(p_score);

    BEGIN
      SELECT student_id, course_id INTO v_student, v_course FROM enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      p_message := 'Rejected: enrollment not found';
      g_scores_rejected := g_scores_rejected + 1;
      RETURN;
    END;

    UPDATE enrollments SET score = v_rounded, grade = reg_util_pkg.letter_grade(v_rounded) WHERE enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || v_rounded || ' (' || reg_util_pkg.letter_grade(v_rounded) || ')';
    log_action(reg_constants_pkg.c_log_score, v_student, v_course, p_message);
    g_scores_saved := g_scores_saved + 1;
  END record_score;

  PROCEDURE recalculate_gpa(p_student_id IN NUMBER, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER) IS
    v_avg NUMBER;
  BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    SELECT AVG(score) INTO v_avg FROM enrollments WHERE student_id = p_student_id AND score IS NOT NULL;

    IF v_avg IS NULL THEN
      p_new_gpa := p_old_gpa;
    ELSE
      p_new_gpa := LEAST(reg_constants_pkg.c_gpa_max, ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2));
      UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
      log_action(reg_constants_pkg.c_log_gpa_update, p_student_id, NULL, p_old_gpa || ' -> ' || p_new_gpa);
      g_gpa_updated := g_gpa_updated + 1;
    END IF;
  END recalculate_gpa;

  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Session started: ' || TO_CHAR(g_session_start,'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Enrolled ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Rejected ' || g_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates ' || g_gpa_updated);
  END print_session_summary;

  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0; g_rejected := 0; g_scores_saved := 0; g_scores_rejected := 0; g_gpa_updated := 0;
  END reset_session;

BEGIN
  g_session_start := SYSTIMESTAMP;
  SELECT MAX(semester) INTO g_semester FROM courses; 
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/