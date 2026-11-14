-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : Writes one row into REGISTRAR_LOG for every action in the module.
-- Params  : p_action IN VARCHAR2, p_student_id IN NUMBER,
--           p_course_id IN NUMBER DEFAULT NULL, p_details IN VARCHAR2 DEFAULT NULL
-- Rules   : R8, R9
-- Author  : Umunyehirwe Jehovah Jireh Amina| ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN VARCHAR2,
  p_student_id IN NUMBER,
  p_course_id  IN NUMBER   DEFAULT NULL,
  p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log
         (log_id, action, student_id, course_id, details, logged_by, logged_at)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
          p_course_id, p_details, USER, SYSDATE);
END pr_log_action;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : Rounds a score to the nearest 0.5 and returns it in the same parameter.
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5, R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

Set SERVEROUTPUT on
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER)
IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/
-- The test block
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After:  ' || v_score);
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : Enrolling the student and giving the message of enrolled or rejected.
-- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER, p_message OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (checked through fn_can_enroll), R8, R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  NUMBER,
  p_course_id  IN  NUMBER,
  p_message    OUT VARCHAR2
) IS
  v_result      VARCHAR2(50);
  v_course_code courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);

  IF v_result = 'OK' THEN
    INSERT INTO enrollments
           (enrollment_id, student_id, course_id, enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active');

    SELECT course_code
    INTO   v_course_code
    FROM   courses
    WHERE  course_id = p_course_id;

    pr_log_action('ENROLL', p_student_id, p_course_id,
                  'Enrolled in ' || v_course_code);

    p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                 || ' in ' || v_course_code;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  END IF;
END pr_enroll_student;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : Validates and rounds a score, saves the score and letter grade,
--           and gives back a message of saved or rejected.
-- Params  : p_enrollment_id IN NUMBER, p_score IN NUMBER, p_message OUT VARCHAR2
-- Rules   : R5, R6, R8, R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  NUMBER,
  p_score         IN  NUMBER,
  p_message       OUT VARCHAR2
) IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_new_score  NUMBER;
  v_grade      VARCHAR2(2);
BEGIN
  BEGIN
    SELECT student_id, course_id, score
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Invalid score ' || NVL(TO_CHAR(p_score), 'NULL')
                  || ' for enrollment ' || p_enrollment_id);
    p_message := 'Rejected: score must be between 0 and 100';
    RETURN;
  END IF;
  v_new_score := p_score;
  pr_round_score(v_new_score);
  v_grade := fn_letter_grade(v_new_score);

  UPDATE enrollments
  SET    score = v_new_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;
  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', NULL, NULL,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
  ELSE
    pr_log_action('SCORE', v_student_id, v_course_id,
                  'Old score: ' || NVL(TO_CHAR(v_old_score), 'none')
                  || ', new score: ' || TO_CHAR(v_new_score));
    p_message := 'Score saved: ' || TO_CHAR(v_new_score, 'FM990.0')
                 || ' (' || v_grade || ')';
  END IF;
END pr_record_score;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : Recalculates the student's GPA from the graded scores and updates
--           STUDENTS only when the GPA changes.
-- Params  : p_student_id IN NUMBER, p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER
-- Rules   : R7, R8, R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  NUMBER,
  p_old_gpa    OUT NUMBER,
  p_new_gpa    OUT NUMBER
) IS
  v_avg NUMBER;
BEGIN
  SELECT gpa
  INTO   p_old_gpa
  FROM   students
  WHERE  student_id = p_student_id;

  v_avg := fn_student_average(p_student_id);
  IF v_avg IS NULL THEN
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;
  p_new_gpa := ROUND(LEAST(v_avg / 25, 4), 2);

  IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
    UPDATE students
    SET    gpa = p_new_gpa
    WHERE  student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'none')
                  || ', new GPA: ' || TO_CHAR(p_new_gpa));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN   
    p_old_gpa := NULL;
    p_new_gpa := NULL;
END pr_recalculate_gpa;
/