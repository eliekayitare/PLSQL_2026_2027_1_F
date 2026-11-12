-- ============================================================
-- 03_procedures.sql   (Phase 2: Core procedures)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- Rule R9 : NO COMMIT / ROLLBACK anywhere in this file's procedures.
--           The calling program decides whether to save or undo.
-- ============================================================
SET SERVEROUTPUT ON;
--
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes ONE row into REGISTRAR_LOG (the only place that does so)
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
--            p_details    IN registrar_log.details%TYPE    DEFAULT NULL
-- Rules    : R8
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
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
          SUBSTR(p_details, 1, 400),      
          USER, SYSDATE);                 
END pr_log_action;
/
--
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5 and returns it in the same parameter
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5 (rounding part)
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
)
IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/
--
---- Short test block for 2.2 (87.3 must become 87.5)
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After  pr_round_score: ' || v_score);
END;
/
--
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student if fn_can_enroll says 'OK'; otherwise rejects
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
-- Rules    : R1-R4 (through fn_can_enroll), R8, R9
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2
)
IS
  v_result      VARCHAR2(30);
  v_course_code courses.course_code%TYPE;
  v_error       VARCHAR2(300);
BEGIN
  -- Let the function decide; this procedure never repeats the rules.
  v_result := fn_can_enroll(p_student_id, p_course_id);

  IF v_result = 'OK' THEN
    SELECT course_code INTO v_course_code
    FROM   courses
    WHERE  course_id = p_course_id;

    INSERT INTO enrollments
           (enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
            TRUNC(SYSDATE), NULL, NULL, 'Active');

    pr_log_action('ENROLL', p_student_id, p_course_id,
                  'Enrolled in ' || v_course_code);
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_course_code;
  ELSE
    -- Nothing is inserted; the reason goes into the log and the message.
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
    p_message := 'Rejected: ' || v_result;
  END IF;
EXCEPTION
  WHEN DUP_VAL_ON_INDEX THEN
    -- Safety net: UNIQUE(student_id, course_id) fired although fn_can_enroll said OK
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
    p_message := 'Rejected: ALREADY ENROLLED';
  WHEN OTHERS THEN
    v_error := SQLERRM;                    -- copy first: SQLERRM changes after any other call
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_error);
    p_message := 'Rejected: ' || SUBSTR(v_error, 1, 200);
END pr_enroll_student;
/
--
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose  : validates, rounds and stores a score and its letter grade
-- Params   : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--            p_score         IN  enrollments.score%TYPE
--            p_message       OUT VARCHAR2
-- Rules    : R5, R6, R8, R9
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  enrollments.score%TYPE,
  p_message       OUT VARCHAR2
)
IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_score      NUMBER;
  v_grade      enrollments.grade%TYPE;
BEGIN
  -- Fetch student, course and old score for the log.  A missing enrollment is NOT
  -- an error here: the variables simply stay NULL and SQL%ROWCOUNT below detects it.
  BEGIN
    SELECT student_id, course_id, score
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      NULL;
  END;

  -- R5: the score must be between 0 and 100
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': score '
                  || NVL(TO_CHAR(p_score), 'NULL') || ' is outside 0-100');
    p_message := 'Rejected: score must be between 0 and 100';
    RETURN;
  END IF;

  -- R5: round to nearest 0.5 (copy first, because p_score is IN only)
  v_score := p_score;
  pr_round_score(v_score);

  -- R6: letter grade from the function
  v_grade := fn_letter_grade(v_score);

  UPDATE enrollments
  SET    score = v_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;

  -- SQL%ROWCOUNT must be checked immediately after the UPDATE.
  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', NULL, NULL,
                  'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
    RETURN;
  END IF;

  pr_log_action('SCORE', v_student_id, v_course_id,
                'Enrollment ' || p_enrollment_id || ': old score '
                || NVL(TO_CHAR(v_old_score), 'none') || ' -> new score ' || v_score);
  p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
END pr_record_score;
/
--
-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates one student's GPA from the graded scores
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE
--            p_new_gpa    OUT students.gpa%TYPE
-- Rules    : R7, R8, R9
-- Author   : MUNEZERO SANDRA | ID: 28759
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE
)
IS
  c_divisor CONSTANT NUMBER := 25;   -- R7: GPA = average / 25
  c_max_gpa CONSTANT NUMBER := 4;    -- R7: GPA is never above 4.00
  v_avg     NUMBER;
  v_gpa     NUMBER;
BEGIN
  p_old_gpa := NULL;
  p_new_gpa := NULL;

  -- Current GPA (a student that does not exist returns NULL, NULL and does nothing)
  BEGIN
    SELECT gpa INTO p_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN;
  END;

  v_avg := fn_student_average(p_student_id);

  -- R7: only recalculate when at least one course is graded
  IF v_avg IS NULL THEN
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  v_gpa := LEAST(ROUND(v_avg / c_divisor, 2), c_max_gpa);

  IF v_gpa <> NVL(p_old_gpa, -1) THEN
    UPDATE students
    SET    gpa = v_gpa
    WHERE  student_id = p_student_id;

    -- Named notation lets us skip p_course_id (it has a DEFAULT)
    pr_log_action('GPA_UPDATE', p_student_id,
                  p_details => 'GPA changed from '
                               || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'none')
                               || ' to ' || TO_CHAR(v_gpa, 'FM0.00'));
    p_new_gpa := v_gpa;
  ELSE
    p_new_gpa := p_old_gpa;                
  END IF;
END pr_recalculate_gpa;
/
--
-- Compile check: every row must say VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA')
ORDER  BY object_name;