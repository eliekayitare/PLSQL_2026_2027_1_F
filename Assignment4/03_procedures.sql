-- INSY 8311 Database Development with PL/SQL
-- Assignment 4 (Project): The AUCA Registrar Module
-- Phase 2: Core Procedures
-- Lorie Altessa UGANJE - 28820
--
-- R9: no procedure below contains COMMIT or ROLLBACK. The test blocks at
-- the end are the calling program; they ROLLBACK so the data is the same
-- when Phase 3 and Phase 4 run.

SET SERVEROUTPUT ON;

--------------------------------------PHASE 2: CORE PROCEDURES-------------------------------------------
-----------2.1 pr_log_action---------------------------
-- The only place in the module that inserts into REGISTRAR_LOG. The
-- course and details have DEFAULT NULL so a caller can leave them out.
-- SUBSTR keeps details within the 400-character column.
-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row into REGISTRAR_LOG
-- Params  : p_action     IN registrar_log.action%TYPE
--           p_student_id IN registrar_log.student_id%TYPE
--           p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL
--           p_details    IN registrar_log.details%TYPE DEFAULT NULL
-- Rules   : R8, R9
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details IN registrar_log.details%TYPE DEFAULT NULL
)
IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details, logged_by, logged_at)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
    SUBSTR(p_details, 1, 400), USER, SYSDATE);
END pr_log_action;
/

-----------2.2 pr_round_score---------------------------
-- IN OUT: the procedure reads the value it receives and writes the
-- rounded value back into the same variable. Doubling, rounding to a
-- whole number and halving gives steps of 0.5 (87.3 -> 174.6 -> 175 -> 87.5).
-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5 and hands it back in the
--           same parameter
-- Params  : p_score IN OUT NUMBER
-- Rules   : R5
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
)
IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-----------2.3 pr_enroll_student---------------------------
-- All the rule checking is done by fn_can_enroll. If it answers 'OK'
-- the enrollment is inserted and 'ENROLL' is logged; otherwise nothing
-- is inserted and 'ENROLL_REJECTED' is logged with the reason.
-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course if every rule allows it
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_course_id  IN  courses.course_id%TYPE
--           p_message    OUT VARCHAR2
-- Rules   : R1, R2, R3, R4 (through fn_can_enroll), R8 (through
--           pr_log_action), R9
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN students.student_id%TYPE,
  p_course_id IN courses.course_id%TYPE,
  p_message OUT VARCHAR2
)
IS
  v_check VARCHAR2(30);
  v_course_code courses.course_code%TYPE;
BEGIN
  v_check := fn_can_enroll(p_student_id, p_course_id);

  IF v_check = 'OK' THEN
    SELECT course_code
    INTO v_course_code
    FROM courses
    WHERE course_id = p_course_id;

    INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, grade, score, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, TRUNC(SYSDATE), NULL, NULL, 'Active');

    pr_log_action(p_action => 'ENROLL',
      p_student_id => p_student_id,
      p_course_id => p_course_id,
      p_details => 'Enrolled in ' || v_course_code);

    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_course_code;
  ELSE
    pr_log_action(p_action => 'ENROLL_REJECTED',
      p_student_id => p_student_id,
      p_course_id => p_course_id,
      p_details => v_check);

    p_message := 'Rejected: ' || v_check;
  END IF;
EXCEPTION
  -- Safety net in case a unique index on (student_id, course_id) catches
  -- a duplicate that fn_can_enroll did not see.
  WHEN DUP_VAL_ON_INDEX THEN
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
    p_message := 'Rejected: ALREADY ENROLLED';
END pr_enroll_student;
/

-----------2.4 pr_record_score---------------------------
-- The old score, student and course are read first for the log. MAX()
-- always returns one row, so a missing enrollment gives NULLs instead of
-- NO_DATA_FOUND; the missing row is then detected with SQL%ROWCOUNT = 0
-- after the UPDATE. p_score is a plain NUMBER because the value may be
-- out of range (e.g. 105) before it is checked.
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and saves a score and its letter grade
-- Params  : p_enrollment_id IN  enrollments.enrollment_id%TYPE
--           p_score         IN  NUMBER
--           p_message       OUT VARCHAR2
-- Rules   : R5 (range check and pr_round_score), R6 (fn_letter_grade),
--           R8 (pr_log_action), R9
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN enrollments.enrollment_id%TYPE,
  p_score IN NUMBER,
  p_message OUT VARCHAR2
)
IS
  v_score NUMBER := p_score;
  v_grade enrollments.grade%TYPE;
  v_old_score enrollments.score%TYPE;
  v_student_id enrollments.student_id%TYPE;
  v_course_id enrollments.course_id%TYPE;
BEGIN
  SELECT MAX(score), MAX(student_id), MAX(course_id)
  INTO v_old_score, v_student_id, v_course_id
  FROM enrollments
  WHERE enrollment_id = p_enrollment_id;

  -- R5: the score must be between 0 and 100
  IF v_score IS NULL OR v_score < 0 OR v_score > 100 THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
      'Enrollment ' || p_enrollment_id || ': score ' || NVL(TO_CHAR(p_score), 'NULL') ||
      ' is outside 0-100, score unchanged');
    p_message := 'Rejected: score ' || NVL(TO_CHAR(p_score), 'NULL') ||
      ' is outside 0-100, score unchanged';
    RETURN;
  END IF;

  -- R5 rounding, then R6 letter grade
  pr_round_score(v_score);
  v_grade := fn_letter_grade(v_score);

  UPDATE enrollments
  SET score = v_score,
    grade = v_grade
  WHERE enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', NULL, NULL,
      'Enrollment ' || p_enrollment_id || ' not found');
    p_message := 'Rejected: enrollment ' || p_enrollment_id || ' not found';
  ELSE
    pr_log_action('SCORE', v_student_id, v_course_id,
      'Enrollment ' || p_enrollment_id || ': old score ' || NVL(TO_CHAR(v_old_score), 'none') ||
      ' -> new score ' || v_score || ' (' || v_grade || ')');
    p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
  END IF;
END pr_record_score;
/

-----------2.5 pr_recalculate_gpa---------------------------
-- The old GPA is read straight into the OUT parameter. If
-- fn_student_average is NULL (nothing graded) both OUT values are the
-- current GPA and nothing changes. Otherwise R7 is applied, and the
-- UPDATE and the log only happen when the value really changed.
-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates and stores a student's GPA
-- Params  : p_student_id IN  students.student_id%TYPE
--           p_old_gpa    OUT students.gpa%TYPE
--           p_new_gpa    OUT students.gpa%TYPE
-- Rules   : R7 (through fn_student_average), R8 (pr_log_action), R9
-- Author  : Lorie Altessa UGANJE | ID: 28820
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN students.student_id%TYPE,
  p_old_gpa OUT students.gpa%TYPE,
  p_new_gpa OUT students.gpa%TYPE
)
IS
  v_average NUMBER;
BEGIN
  SELECT gpa
  INTO p_old_gpa
  FROM students
  WHERE student_id = p_student_id;

  v_average := fn_student_average(p_student_id);

  IF v_average IS NULL THEN
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4);

  IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
    UPDATE students
    SET gpa = p_new_gpa
    WHERE student_id = p_student_id;

    pr_log_action(p_action => 'GPA_UPDATE',
      p_student_id => p_student_id,
      p_details => 'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'none') ||
        ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    -- Unknown student: nothing to recalculate
    p_old_gpa := NULL;
    p_new_gpa := NULL;
END pr_recalculate_gpa;
/

--------------------------------------PHASE 2: TESTS-----------------------------------------------------
-----------2.2 test---------------------------
-- A variable holding 87.3 must hold 87.5 after the call.
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After pr_round_score: ' || v_score);
END;
/

-----------2.1, 2.3, 2.4, 2.5 tests---------------------------
-- One accepted and two rejected enrollments, one saved and two rejected
-- scores, and two GPA recalculations (a real student and an unknown one).
-- The enrollment_id of the new enrollment is found with SQL, not typed.
DECLARE
  v_message VARCHAR2(200);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old_gpa students.gpa%TYPE;
  v_new_gpa students.gpa%TYPE;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- pr_log_action (course and details left to their defaults)');
  pr_log_action('ENROLL', 1001);
  DBMS_OUTPUT.PUT_LINE('Logged a test ENROLL row for 1001 (see the log query below)');

  DBMS_OUTPUT.PUT_LINE('--- pr_enroll_student');
  pr_enroll_student(1010, 103, v_message);
  DBMS_OUTPUT.PUT_LINE('1010 in 103: ' || v_message);
  pr_enroll_student(1010, 103, v_message);
  DBMS_OUTPUT.PUT_LINE('1010 in 103 again: ' || v_message);
  pr_enroll_student(p_course_id => 101, p_student_id => 9999, p_message => v_message);
  DBMS_OUTPUT.PUT_LINE('9999 in 101 (named notation): ' || v_message);

  DBMS_OUTPUT.PUT_LINE('--- pr_record_score');
  SELECT enrollment_id
  INTO v_enr_id
  FROM enrollments
  WHERE student_id = 1010
    AND course_id = 103;
  pr_record_score(v_enr_id, 87.3, v_message);
  DBMS_OUTPUT.PUT_LINE('87.3: ' || v_message);
  pr_record_score(v_enr_id, -5, v_message);
  DBMS_OUTPUT.PUT_LINE('-5: ' || v_message);
  pr_record_score(9999, 80, v_message);
  DBMS_OUTPUT.PUT_LINE('Enrollment 9999: ' || v_message);

  DBMS_OUTPUT.PUT_LINE('--- pr_recalculate_gpa');
  pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('1010: ' || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));
  pr_recalculate_gpa(9999, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('9999: ' || NVL(TO_CHAR(v_old_gpa), 'NULL') || ' -> ' || NVL(TO_CHAR(v_new_gpa), 'NULL'));
END;
/

-----------Log written by the test---------------------------
SELECT log_id, action, student_id, course_id, details, logged_by,
  TO_CHAR(logged_at, 'DD-MON-YYYY HH24:MI:SS') AS logged_at
FROM registrar_log
ORDER BY log_id;

-----------Undo the test---------------------------
-- The calling program decides (R9): everything above is undone.
ROLLBACK;

SELECT COUNT(*) AS log_rows_after_rollback
FROM registrar_log;

-----------Compilation status---------------------------
-- All five procedures should show VALID.
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type = 'PROCEDURE'
  AND object_name LIKE 'PR\_%' ESCAPE '\'
ORDER BY object_name;
