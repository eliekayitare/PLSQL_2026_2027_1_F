-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, session counters, g_semester, g_start
-- Author  : [Laure Inema Sentama] | ID: [28954]
-- ===========================================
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

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

  -- private session state (R: never stored in the database)
  g_semester        courses.semester%TYPE;
  g_start           TIMESTAMP;
  g_enrolled        PLS_INTEGER := 0;
  g_enroll_rejected PLS_INTEGER := 0;
  g_scores_saved    PLS_INTEGER := 0;
  g_scores_rejected PLS_INTEGER := 0;
  g_gpa_updates     PLS_INTEGER := 0;

  -- log_action (private): writes one row to REGISTRAR_LOG. No COMMIT (R9, R8).
  -- Params: action name, student id, course id, details.
  PROCEDURE log_action(p_action     IN VARCHAR2,
                       p_student_id IN NUMBER,
                       p_course_id  IN NUMBER,
                       p_details    IN VARCHAR2) IS
  BEGIN
    INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
    VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
            SUBSTR(p_details, 1, 400));
  END log_action;

 
  FUNCTION can_enroll(p_student_id IN NUMBER, p_course_id IN NUMBER) RETURN VARCHAR2 IS
    v_status  students.status%TYPE;
    v_gpa     students.gpa%TYPE;
    v_code    courses.course_code%TYPE;
    v_dummy   NUMBER;
  BEGIN
    BEGIN
      SELECT status, gpa INTO v_status, v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
    END;
    IF v_status <> reg_constants_pkg.c_student_active THEN
      RETURN 'STUDENT NOT ACTIVE';
    END IF;

    BEGIN
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
    END;

    SELECT COUNT(*) INTO v_dummy
    FROM   enrollments
    WHERE  student_id = p_student_id AND course_id = p_course_id
    AND    status = reg_constants_pkg.c_enrollment_active;
    IF v_dummy > 0 THEN
      RETURN 'ALREADY ENROLLED';
    END IF;

    IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
      RETURN 'COURSE FULL';
    END IF;

    
    IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) >= reg_constants_pkg.c_level_graduate
       AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
      RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
  END can_enroll;

  
  PROCEDURE enroll_student(p_student_id IN NUMBER,
                           p_course_id  IN NUMBER,
                           p_message    OUT VARCHAR2) IS
    v_result VARCHAR2(50);
    v_code   courses.course_code%TYPE;
  BEGIN
    v_result := can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
      INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
      VALUES (enrollments_seq.NEXTVAL, p_student_id, p_course_id,
              reg_constants_pkg.c_enrollment_active);
      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
      p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                   || ' in ' || v_code || ' (' || g_semester || ')';
      g_enrolled := g_enrolled + 1;
      log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
    ELSE
      p_message := 'Rejected: ' || v_result;
      g_enroll_rejected := g_enroll_rejected + 1;
      log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
    END IF;
  END enroll_student;

  
  PROCEDURE enroll_student(p_student_id  IN NUMBER,
                           p_course_code IN VARCHAR2,
                           p_message     OUT VARCHAR2) IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    BEGIN
      SELECT course_id INTO v_course_id FROM courses WHERE course_code = p_course_code;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        g_enroll_rejected := g_enroll_rejected + 1;
        log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                   p_message || ' (' || p_course_code || ')');
        RETURN;
    END;
    enroll_student(p_student_id, v_course_id, p_message);
  END enroll_student;

  PROCEDURE record_score(p_enrollment_id IN NUMBER,
                         p_score         IN NUMBER,
                         p_message       OUT VARCHAR2) IS
    v_student  enrollments.student_id%TYPE;
    v_course   enrollments.course_id%TYPE;
    v_score    NUMBER;
    v_grade    VARCHAR2(2);
  BEGIN
    BEGIN
      SELECT student_id, course_id INTO v_student, v_course
      FROM   enrollments WHERE enrollment_id = p_enrollment_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected: ENROLLMENT NOT FOUND';
        g_scores_rejected := g_scores_rejected + 1;
        log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                   p_message || ' (' || p_enrollment_id || ')');
        RETURN;
    END;

    IF p_score IS NULL
       OR p_score < reg_constants_pkg.c_min_score
       OR p_score > reg_constants_pkg.c_max_score THEN
      p_message := 'Rejected: score must be between ' || reg_constants_pkg.c_min_score
                   || ' and ' || reg_constants_pkg.c_max_score;
      g_scores_rejected := g_scores_rejected + 1;
      log_action(reg_constants_pkg.c_act_score_rejected, v_student, v_course,
                 p_message || ' (got ' || NVL(TO_CHAR(p_score), 'NULL') || ')');
      RETURN;
    END IF;

    v_score := reg_util_pkg.round_score(p_score);
    v_grade := reg_util_pkg.letter_grade(v_score);

    UPDATE enrollments SET score = v_score, grade = v_grade
    WHERE  enrollment_id = p_enrollment_id;

    p_message := 'Score saved: ' || TO_CHAR(v_score, 'TM') || ' (' || v_grade || ')';
    g_scores_saved := g_scores_saved + 1;
    log_action(reg_constants_pkg.c_act_score, v_student, v_course, p_message);
  END record_score;

  -- recalculate_gpa: R7, R8, R9. Only changes the GPA if something is graded.
  PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                            p_old_gpa    OUT NUMBER,
                            p_new_gpa    OUT NUMBER) IS
    v_avg    NUMBER;
    v_graded NUMBER;
  BEGIN
    BEGIN
      SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        p_old_gpa := NULL; p_new_gpa := NULL;
        RETURN;
    END;

    SELECT AVG(score), COUNT(score) INTO v_avg, v_graded
    FROM   enrollments WHERE student_id = p_student_id;

    IF v_graded = 0 THEN
      p_new_gpa := p_old_gpa;           -- nothing graded: leave GPA alone
    ELSE
      p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
                         reg_constants_pkg.c_gpa_max);
      UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
      g_gpa_updates := g_gpa_updates + 1;
      log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                 'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
    END IF;
  END recalculate_gpa;

  -- print_session_summary: prints counters + start time. Writes nothing to the DB.
  PROCEDURE print_session_summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Session summary (started ' ||
                         TO_CHAR(g_start, 'YYYY-MM-DD HH24:MI:SS') || ') ---');
    DBMS_OUTPUT.PUT_LINE('Enrolled         : ' || g_enrolled);
    DBMS_OUTPUT.PUT_LINE('Rejected         : ' || g_enroll_rejected);
    DBMS_OUTPUT.PUT_LINE('Scores saved     : ' || g_scores_saved);
    DBMS_OUTPUT.PUT_LINE('Scores rejected  : ' || g_scores_rejected);
    DBMS_OUTPUT.PUT_LINE('GPA updates      : ' || g_gpa_updates);
  END print_session_summary;

  -- reset_session: counters back to zero (start time is kept).
  PROCEDURE reset_session IS
  BEGIN
    g_enrolled := 0; g_enroll_rejected := 0; g_scores_saved := 0;
    g_scores_rejected := 0; g_gpa_updates := 0;
  END reset_session;


BEGIN
  g_start := SYSTIMESTAMP;
  SELECT MAX(semester) KEEP (DENSE_RANK LAST ORDER BY course_id)   
    INTO g_semester FROM courses;
  DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS
