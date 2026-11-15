-- =====================================================================
-- FILE    : 03_procedures.sql
-- PHASE   : 2 - Core procedures (30 points)
-- PROJECT : Assignment 4 - AUCA Registrar Module
-- COURSE  : INSY 8311 - Database Development with PL/SQL
-- AUTHOR  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- SUMMARY : pr_log_action writes every log row (R8). pr_round_score rounds
--           to the nearest 0.5 (R5). pr_enroll_student and pr_record_score
--           apply the rules and log each result. pr_recalculate_gpa applies
--           R7. The test blocks end with ROLLBACK, so no data is kept.
-- RUN     : Run Script (F5) after 02_functions.sql.
-- =====================================================================
SET SERVEROUTPUT ON

-- ============================================
-- PROCEDURE: pr_log_action
-- Purpose : inserts one row into REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Returns : nothing
-- Rules   : R8 (every other procedure logs through this one)
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE   DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log
    (log_id, action, student_id, course_id, details, logged_by, logged_at)
  VALUES
    (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
     p_details, USER, SYSDATE);
END pr_log_action;
/

-- ============================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER (rounded value is handed back)
-- Returns : nothing (the result is in p_score)
-- Rules   : R5
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
) IS
BEGIN
  -- Double the score, round to a whole number, then halve it.
  -- That gives the nearest 0.5. Example: 87.3 -> 174.6 -> 175 -> 87.5
  p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- ============================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student if fn_can_enroll says OK, logs the result
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
-- Returns : p_message = 'Enrolled: [name] in [code]' or 'Rejected: [reason]'
-- Rules   : R1, R2, R3, R4, R8
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2
) IS
  v_reason      VARCHAR2(40);
  v_course_code courses.course_code%TYPE;
  v_name        VARCHAR2(120);
BEGIN
  v_reason := fn_can_enroll(p_student_id, p_course_id);

  IF v_reason = 'OK' THEN
    INSERT INTO enrollments
      (enrollment_id, student_id, course_id, enrollment_date, status)
    VALUES
      (enrollment_seq.NEXTVAL, p_student_id, p_course_id, TRUNC(SYSDATE), 'Active');

    SELECT course_code
      INTO v_course_code
      FROM courses
     WHERE course_id = p_course_id;

    v_name := fn_student_name(p_student_id);

    pr_log_action('ENROLL', p_student_id, p_course_id,
                  'Enrolled in ' || v_course_code);
    p_message := 'Enrolled: ' || v_name || ' in ' || v_course_code;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_reason);
    p_message := 'Rejected: ' || v_reason;
  END IF;
END pr_enroll_student;
/

-- ============================================
-- PROCEDURE: pr_record_score
-- Purpose : saves a score and its letter grade for one enrollment
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE
--           p_score         IN enrollments.score%TYPE
--           p_message       OUT VARCHAR2
-- Returns : p_message = 'Score saved: [score] ([grade])' or a rejection
-- Rules   : R5, R6, R8
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  enrollments.score%TYPE,
  p_message       OUT VARCHAR2
) IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_score      enrollments.score%TYPE;
  v_grade      VARCHAR2(1);
BEGIN
  -- Find the owner of the enrollment for the log.
  -- The variables stay NULL if the enrollment does not exist.
  BEGIN
    SELECT student_id, course_id, score
      INTO v_student_id, v_course_id, v_old_score
      FROM enrollments
     WHERE enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      NULL;
  END;

  -- R5: the score must be between 0 and 100
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Score outside 0-100: ' || p_score);
    p_message := 'Rejected: score must be between 0 and 100';
    RETURN;
  END IF;

  -- R5 rounding first, then R6 letter grade
  v_score := p_score;
  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);

  UPDATE enrollments
     SET score = v_score,
         grade = v_grade
   WHERE enrollment_id = p_enrollment_id;

  -- SQL%ROWCOUNT = 0 means the enrollment ID does not exist
  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', NULL, NULL,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
    RETURN;
  END IF;

  pr_log_action('SCORE', v_student_id, v_course_id,
                'Score changed from ' || NVL(TO_CHAR(v_old_score), 'none')
                || ' to ' || TO_CHAR(v_score));
  p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
END pr_record_score;
/

-- ============================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA using R7
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Returns : the GPA before and after. Both are the current GPA when the
--           student has no graded course, and nothing changes then.
-- Rules   : R7, R8
-- Author  : Munyurangabo Manzi Sonny | ID: 20251SEN186
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE
) IS
  v_graded  NUMBER;
  v_average NUMBER;
BEGIN
  SELECT gpa
    INTO p_old_gpa
    FROM students
   WHERE student_id = p_student_id;
  p_new_gpa := p_old_gpa;

  SELECT COUNT(score)
    INTO v_graded
    FROM enrollments
   WHERE student_id = p_student_id;

  -- R7: a student with no graded course keeps the current GPA
  IF v_graded = 0 THEN
    RETURN;
  END IF;

  v_average := fn_student_average(p_student_id);
  p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4);

  IF NVL(p_new_gpa, -1) <> NVL(p_old_gpa, -1) THEN
    UPDATE students
       SET gpa = p_new_gpa
     WHERE student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    p_old_gpa := NULL;
    p_new_gpa := NULL;
END pr_recalculate_gpa;
/

-- =====================================================================
-- TESTS. Everything below runs in one transaction and is undone at the end.
-- =====================================================================

-- TEST 2.2: rounding. The variable should hold 87.3 before and 87.5 after.
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After  pr_round_score: ' || v_score);
END;
/

-- TESTS 2.3 to 2.5: enrollment, score and GPA
DECLARE
  v_msg VARCHAR2(200);
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  pr_enroll_student(1010, 103, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);
  pr_enroll_student(1001, 101, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);
  pr_enroll_student(9999, 101, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);

  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);
  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);

  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('GPA of 1001: ' || v_old || ' -> ' || v_new);
END;
/

-- Show the log rows written by the tests above, then undo everything.
SELECT log_id, action, student_id, course_id, details
  FROM registrar_log
 ORDER BY log_id;

ROLLBACK;
