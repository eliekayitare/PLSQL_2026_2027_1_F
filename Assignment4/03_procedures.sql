-- ============================================================
-- SCRIPT : 03_procedures.sql  (Phase 2)
-- Author : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- R9: no COMMIT / ROLLBACK inside any procedure.
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 220
SET PAGESIZE 100

-- ============================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE,
--           p_student_id IN registrar_log.student_id%TYPE,
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
--           p_details    IN registrar_log.details%TYPE   DEFAULT NULL
-- Rules   : R8, R9
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE   DEFAULT NULL
)
IS
BEGIN
  INSERT INTO registrar_log
         (log_id, action, student_id, course_id, details, logged_by, logged_at)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
          SUBSTR(p_details, 1, 400), USER, SYSDATE);
END pr_log_action;
/

-- ============================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER (value in, rounded value out)
-- Rules   : R5, R9
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
)
IS
BEGIN
  IF p_score IS NOT NULL THEN
    p_score := ROUND(p_score * 2) / 2;
  END IF;
END pr_round_score;
/

-- Test block: 87.3 must become 87.5
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/

-- ============================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student if fn_can_enroll says 'OK',
--           otherwise rejects and logs the reason
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE,
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (via fn_can_enroll), R8, R9
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2
)
IS
  v_result VARCHAR2(50);
  v_code   courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);

  IF v_result = 'OK' THEN
    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = p_course_id;

    BEGIN
      INSERT INTO enrollments
             (enrollment_id, student_id, course_id, enrollment_date, status, grade, score)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active', NULL, NULL);
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        v_result := 'ALREADY ENROLLED';
    END;
  END IF;

  IF v_result = 'OK' THEN
    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled in ' || v_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  END IF;
END pr_enroll_student;
/

-- ============================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and stores a score and its grade
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--           p_score         IN enrollments.score%TYPE,
--           p_message       OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  enrollments.score%TYPE,
  p_message       OUT VARCHAR2
)
IS
  c_min_score CONSTANT NUMBER := 0;
  c_max_score CONSTANT NUMBER := 100;
  c_num_fmt   CONSTANT VARCHAR2(10) := 'FM990.9';
  v_student   enrollments.student_id%TYPE;
  v_course    enrollments.course_id%TYPE;
  v_old       enrollments.score%TYPE;
  v_score     enrollments.score%TYPE;
  v_grade     enrollments.grade%TYPE;
BEGIN
  -- context for the log (stays NULL if the enrollment does not exist)
  BEGIN
    SELECT student_id, course_id, score
    INTO   v_student, v_course, v_old
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      NULL;
  END;

  -- R5: range check
  IF p_score IS NULL OR p_score < c_min_score OR p_score > c_max_score THEN
    pr_log_action('SCORE_REJECTED', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ': invalid score '
                  || NVL(TO_CHAR(p_score), 'NULL'));
    p_message := 'Rejected: score must be between ' || c_min_score
                 || ' and ' || c_max_score;
    RETURN;
  END IF;

  v_score := p_score;
  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);

  UPDATE enrollments
  SET    score = v_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment not found';
  ELSE
    pr_log_action('SCORE', v_student, v_course,
                  'Enrollment ' || p_enrollment_id || ': old score '
                  || NVL(RTRIM(TO_CHAR(v_old, c_num_fmt), '.'), 'none')
                  || ' -> new score ' || RTRIM(TO_CHAR(v_score, c_num_fmt), '.'));
    p_message := 'Score saved: ' || RTRIM(TO_CHAR(v_score, c_num_fmt), '.')
                 || ' (' || v_grade || ')';
  END IF;
END pr_record_score;
/

-- ============================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA from graded scores
-- Params  : p_student_id IN  students.student_id%TYPE,
--           p_old_gpa    OUT students.gpa%TYPE,
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7, R8, R9
-- Author  : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE
)
IS
  c_max_gpa CONSTANT NUMBER := 4.00;
  c_divisor CONSTANT NUMBER := 25;
  c_gpa_fmt CONSTANT VARCHAR2(10) := 'FM0.00';
  v_avg     NUMBER;
  v_gpa     students.gpa%TYPE;
BEGIN
  SELECT gpa
  INTO   p_old_gpa
  FROM   students
  WHERE  student_id = p_student_id;

  v_avg := fn_student_average(p_student_id);

  IF v_avg IS NULL THEN              -- nothing graded: no change
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  v_gpa := LEAST(c_max_gpa, ROUND(v_avg / c_divisor, 2));
  p_new_gpa := v_gpa;

  IF p_old_gpa IS NULL OR v_gpa <> p_old_gpa THEN
    UPDATE students
    SET    gpa = v_gpa
    WHERE  student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'GPA ' || NVL(TO_CHAR(p_old_gpa, c_gpa_fmt), 'none')
                  || ' -> ' || TO_CHAR(v_gpa, c_gpa_fmt));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN            -- unknown student: nothing to do
    p_old_gpa := NULL;
    p_new_gpa := NULL;
END pr_recalculate_gpa;
/
