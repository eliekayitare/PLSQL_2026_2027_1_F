-- ============================================================
-- Phase 2: Core procedures (no COMMIT / ROLLBACK anywhere: R9)
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================
-- PROCEDURE: pr_students_action
-- Purpose  : writes one row to REGISTRAR_STUDENTS
-- Params   : p_action     IN registrar_students.action%TYPE
--            p_student_id IN registrar_students.student_id%TYPE DEFAULT NULL
--            p_course_id  IN registrar_students.course_id%TYPE  DEFAULT NULL
--            p_details    IN registrar_students.details%TYPE    DEFAULT NULL
-- Rules    : R8, R9
-- Author   : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE PROCEDURE pr_students_action (
  p_action     IN registrar_students.action%TYPE,
  p_student_id IN registrar_students.student_id%TYPE DEFAULT NULL,
  p_course_id  IN registrar_students.course_id%TYPE  DEFAULT NULL,
  p_details    IN registrar_students.details%TYPE    DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_students (log_id, action, student_id, course_id, details)
  VALUES (registrar_students_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
  -- logged_by (USER) and logged_at (SYSDATE) come from the column defaults
END pr_students_action;
/



-- ============================================
-- PROCEDURE: pr_rnd_score
-- Purpose  : rounds a score to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE PROCEDURE pr_rnd_score (
  p_score IN OUT NUMBER
) IS
  c_step CONSTANT NUMBER := 0.5;
BEGIN
  IF p_score IS NOT NULL THEN
    p_score := ROUND(p_score / c_step) * c_step;
  END IF;
END pr_rnd_score;
/

-- Short test: a variable holding 87.3 must contain 87.5 after the call
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_rnd_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After : ' || v_score);
END;
/


-- ============================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student if fn_can_enroll says OK, and logs it
-- Params   : p_student_id IN students.student_id%TYPE
--            p_course_id  IN courses.course_id%TYPE
--            p_message    OUT VARCHAR2
--              'Enrolled: [student name] in [course code]'
--              or 'Rejected: [reason]'
-- Rules    : R1, R2, R3, R4, R8, R9
-- Author   : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  students.student_id%TYPE,
  p_course_id  IN  courses.course_id%TYPE,
  p_message    OUT VARCHAR2
) IS
  v_result VARCHAR2(100);
  v_code   courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);
 
  IF v_result = 'OK' THEN
    INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active');
 
    SELECT course_code INTO v_code
    FROM   courses
    WHERE  course_id = p_course_id;
 
    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
    pr_students_action('ENROLL', p_student_id, p_course_id, p_message);
  ELSE
    p_message := 'Rejected: ' || v_result;
    pr_students_action('ENROLL_REJECTED', p_student_id, p_course_id, 'Reason: ' || v_result);
  END IF;
END pr_enroll_student;
/
 

-- ============================================
-- PROCEDURE: pr_record_score
-- Purpose  : saves a rounded score and its letter grade for an enrollment
-- Params   : p_enrollment_id IN enrollments.enrollment_id%TYPE
--            p_score         IN enrollments.score%TYPE
--            p_message       OUT VARCHAR2  ('Score saved: 87.5 (B)' or 'Rejected: ...')
-- Rules    : R5, R6, R8, R9
-- Author   : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  enrollments.enrollment_id%TYPE,
  p_score         IN  enrollments.score%TYPE,
  p_message       OUT VARCHAR2
) IS
  c_min_score CONSTANT NUMBER := 0;
  c_max_score CONSTANT NUMBER := 100;
 
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_score      enrollments.score%TYPE;
  v_grade      enrollments.grade%TYPE;
BEGIN
  
  BEGIN
    SELECT student_id, course_id, score
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;
 
  -- R5: valid range
  IF p_score IS NULL OR p_score < c_min_score OR p_score > c_max_score THEN
    p_message := 'Rejected: score must be between ' || c_min_score || ' and ' || c_max_score;
    pr_students_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
    RETURN;
  END IF;
 
  v_score := p_score;
  pr_rnd_score(v_score);
  v_grade := fn_letter_grade(v_score);
 
  UPDATE enrollments
  SET    score = v_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;
 
  IF SQL%ROWCOUNT = 0 THEN
    p_message := 'Rejected: enrollment not found';
    pr_students_action('SCORE_REJECTED', NULL, NULL,
                  'Enrollment ' || p_enrollment_id || ' does not exist');
  ELSE
    p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    pr_students_action('SCORE', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id ||
                  ': old score ' || NVL(TO_CHAR(v_old_score), 'none') ||
                  ', new score ' || v_score);
  END IF;
END pr_record_score;
/


-- ============================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose  : recalculates one student's GPA (average / 25, max 4.00)
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_old_gpa    OUT students.gpa%TYPE
--            p_new_gpa    OUT students.gpa%TYPE
-- Rules    : R7, R8, R9
-- Author   : Ingabire Alicia | ID: 20251SEN126
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE
) IS
  c_divisor CONSTANT NUMBER := 25;
  c_max_gpa CONSTANT NUMBER := 4;
  v_avg NUMBER;
BEGIN
  BEGIN
    SELECT gpa INTO p_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
      RETURN;
  END;
 
  v_avg := fn_student_average(p_student_id);
 
  IF v_avg IS NULL THEN                
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;
 
  p_new_gpa := LEAST(ROUND(v_avg / c_divisor, 2), c_max_gpa);
 
  IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
    UPDATE students
    SET    gpa = p_new_gpa
    WHERE  student_id = p_student_id;
 
    pr_students_action('GPA_UPDATE', p_student_id, NULL,
                  'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'none') ||
                  ', new GPA: ' || p_new_gpa);
  END IF;
END pr_recalculate_gpa;
/

