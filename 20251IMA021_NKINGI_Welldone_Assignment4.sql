-- =====================================================================
-- 0_setup_and_baseline.sql   (Phase 0, run as lecturer user in XEPDB1)
-- =====================================================================
SET SERVEROUTPUT ON

-- 0.1 The log table -----------------------------------------------------
CREATE TABLE registrar_log (
  log_id     NUMBER         CONSTRAINT pk_registrar_log PRIMARY KEY,
  action     VARCHAR2(30)   NOT NULL,
  student_id NUMBER,
  course_id  NUMBER,
  details    VARCHAR2(400),
  logged_by  VARCHAR2(30)   DEFAULT USER,
  logged_at  DATE           DEFAULT SYSDATE,
  CONSTRAINT ck_registrar_log_action CHECK (
    action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
               'SCORE_REJECTED', 'GPA_UPDATE'))
);

CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE;

-- Quick check (then undo, since R9 says the caller decides)
INSERT INTO registrar_log (log_id, action, details)
VALUES (registrar_log_seq.NEXTVAL, 'ENROLL', 'smoke test');
SELECT * FROM registrar_log;
ROLLBACK;

-- 0.2 SQL baseline (keep the output of all three for your report) -------

-- (a) Capacity overview: courses with no enrollments still appear (LEFT JOIN,
--     the Active filter is in the ON clause so it does not remove them)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.student_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.student_id)                  AS seats_left,
       ROUND(COUNT(e.student_id) * 100
             / NULLIF(c.max_students, 0), 1)                 AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id
      AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC NULLS LAST;

-- (b) GPA check: stored GPA vs the R7 GPA, difference greater than 0.5
SELECT s.student_id,
       s.gpa                          AS stored_gpa,
       g.calc_gpa                     AS r7_gpa,
       ABS(NVL(s.gpa, 0) - g.calc_gpa) AS difference
FROM   students s
JOIN  (SELECT student_id,
              LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS calc_gpa
       FROM   enrollments
       WHERE  score IS NOT NULL
       GROUP  BY student_id) g
       ON g.student_id = s.student_id
WHERE  ABS(NVL(s.gpa, 0) - g.calc_gpa) > 0.5
ORDER  BY difference DESC;


-- (c) Waiting for grades: EXISTS to find them, scalar subquery to count
SELECT s.student_id,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;


-- 0.2 SQL baseline (keep the output for your report) --------------------

-- Query 1: Capacity overview (LEFT JOIN keeps courses with no enrollments;
-- the 'Active' filter is in the ON clause so those courses are not lost)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                                   AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)                  AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100 / c.max_students, 1)  AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON  e.course_id = c.course_id
       AND e.status    = 'Active'
GROUP  BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER  BY fill_rate_pct DESC;

-- Query 2: GPA check (stored GPA vs. R7 GPA, difference greater than 0.5)
SELECT s.student_id,
       s.gpa                           AS stored_gpa,
       g.calc_gpa                      AS r7_gpa,
       ABS(NVL(s.gpa, 0) - g.calc_gpa) AS difference
FROM   students s
JOIN  (SELECT student_id,
              LEAST(ROUND(AVG(score) / 25, 2), 4.00) AS calc_gpa
       FROM   enrollments
       WHERE  score IS NOT NULL
       GROUP  BY student_id) g
       ON g.student_id = s.student_id
WHERE  ABS(NVL(s.gpa, 0) - g.calc_gpa) > 0.5
ORDER  BY difference DESC;

-- Query 3: Waiting for grades (EXISTS for the filter, subquery for the count)
SELECT s.student_id,
       (SELECT COUNT(*)
        FROM   enrollments e
        WHERE  e.student_id = s.student_id
        AND    e.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1
               FROM   enrollments e
               WHERE  e.student_id = s.student_id
               AND    e.score IS NULL)
ORDER  BY ungraded_courses DESC, s.student_id;


-- =====================================================================
-- 01_functions.sql   (Phase 1: helper functions, read-only)
-- Assumed columns: students(student_id, first_name, last_name, gpa, status)
--                  courses(course_id, course_code, max_students)
--                  enrollments(student_id, course_id, score, status)
-- =====================================================================
SET SERVEROUTPUT ON

-- 1. Letter grade (R6); NULL when the score is NULL
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER)
RETURN VARCHAR2 IS
BEGIN
  IF p_score IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN CASE
           WHEN p_score >= 90 THEN 'A'
           WHEN p_score >= 80 THEN 'B'
           WHEN p_score >= 70 THEN 'C'
           WHEN p_score >= 60 THEN 'D'
           ELSE 'F'
         END;
END fn_letter_grade;
/


-- 2. Student name; 'Unknown student' if the ID does not exist
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN NUMBER)
RETURN VARCHAR2 IS
  v_name VARCHAR2(200);
BEGIN
  SELECT first_name || ' ' || last_name
  INTO   v_name
  FROM   students
  WHERE  student_id = p_student_id;
  RETURN v_name;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN 'Unknown student';
END fn_student_name;
/


-- 3. Seats left = max_students - Active enrollments; NULL if no such course
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN NUMBER)
RETURN NUMBER IS
  v_max NUMBER;
  v_cnt NUMBER;
BEGIN
  SELECT max_students INTO v_max
  FROM   courses
  WHERE  course_id = p_course_id;

  SELECT COUNT(*) INTO v_cnt
  FROM   enrollments
  WHERE  course_id = p_course_id
  AND    status = 'Active';

  RETURN v_max - v_cnt;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_seats_left;
/


-- 4. Average of graded scores, 2 decimals; NULL if nothing is graded
--    (AVG over zero rows already returns NULL, so no exception handler)
CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN NUMBER)
RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    score IS NOT NULL;
  RETURN v_avg;
END fn_student_average;
/




-- 5. Can the student enroll? 'OK' or the first failing rule, in the order
--    required: student found, R1, course found, R2, R3, R4
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN NUMBER,
  p_course_id  IN NUMBER
) RETURN VARCHAR2 IS
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_dup    NUMBER;
  v_seats  NUMBER;
BEGIN
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students WHERE student_id = p_student_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN 'STUDENT NOT FOUND';
  END;

  IF v_status <> 'Active' THEN
    RETURN 'STUDENT NOT ACTIVE';                         -- R1
  END IF;

  BEGIN
    SELECT course_code INTO v_code
    FROM   courses WHERE course_id = p_course_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RETURN 'COURSE NOT FOUND';
  END;

  SELECT COUNT(*) INTO v_dup
  FROM   enrollments
  WHERE  student_id = p_student_id AND course_id = p_course_id;
  IF v_dup > 0 THEN
    RETURN 'ALREADY ENROLLED';                           -- R2
  END IF;

  v_seats := fn_seats_left(p_course_id);
  IF v_seats <= 0 THEN
    RETURN 'COURSE FULL';                                -- R3
  END IF;

  -- R4: first digit of the number in the code is 5 (e.g. CS501)
  IF TO_NUMBER(SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1)) = 5
     AND NVL(v_gpa, 0) < 3.0 THEN
    RETURN 'GPA TOO LOW';
  END IF;

  RETURN 'OK';
END fn_can_enroll;
/


-- ---------------------------------------------------------------------
-- Proof that all five work inside SQL (real rows)
-- ---------------------------------------------------------------------
SELECT e.student_id,
       fn_student_name(e.student_id)           AS student_name,
       c.course_code,
       fn_seats_left(c.course_id)              AS seats_left,
       e.score,
       fn_letter_grade(e.score)                AS letter_grade,
       fn_student_average(e.student_id)        AS student_avg,
       fn_can_enroll(e.student_id, e.course_id) AS can_enroll
FROM   enrollments e
JOIN   courses c ON c.course_id = e.course_id
FETCH FIRST 15 ROWS ONLY;

-- Edge cases: unknown IDs and NULL score
SELECT fn_student_name(-1)        AS unknown_student,
       fn_seats_left(-1)          AS seats_missing_course,
       fn_letter_grade(NULL)      AS grade_null,
       fn_student_average(-1)     AS avg_nothing_graded,
       fn_can_enroll(-1, -1)      AS enroll_bad_student
FROM   dual;

-- Every student against every course, as a check of the rule order
SELECT s.student_id, c.course_code, fn_can_enroll(s.student_id, c.course_id) AS result
FROM   students s CROSS JOIN courses c
ORDER  BY result, s.student_id, c.course_code;





-- =====================================================================
-- 03_procedures.sql   (Phase 2: core procedures)
-- Needs: 01_setup_and_baseline.sql (REGISTRAR_LOG, REGISTRAR_LOG_SEQ)
--        02_functions.sql
--        ENROLLMENT_SEQ (your existing sequence for enrollments.enrollment_id)
-- R9: no procedure here contains COMMIT or ROLLBACK.
-- =====================================================================
SET SERVEROUTPUT ON

-- 2.1 pr_log_action ---------------------------------------------------
-- The only place in the module that writes to REGISTRAR_LOG (R8).
-- logged_by and logged_at fill in from the column defaults (USER, SYSDATE).
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN VARCHAR2,
  p_student_id IN NUMBER,
  p_course_id  IN NUMBER   DEFAULT NULL,
  p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/


-- 2.2 pr_round_score --------------------------------------------------
-- IN OUT: receives the raw score and hands back the rounded one (R5).
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER) IS
BEGIN
  IF p_score IS NOT NULL THEN
    p_score := ROUND(p_score * 2) / 2;   -- 87.3 -> 87.5, 87.2 -> 87.0
  END IF;
END pr_round_score;
/

-- Test block for 2.2
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After : ' || v_score);   -- expected 87.5
END;
/


-- 2.3 pr_enroll_student -----------------------------------------------
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  NUMBER,
  p_course_id  IN  NUMBER,
  p_message    OUT VARCHAR2
) IS
  v_result VARCHAR2(50);
  v_code   courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);

  IF v_result = 'OK' THEN
    INSERT INTO enrollments (enrollment_id, student_id, course_id,
                             enrollment_date, status, score, grade)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
            TRUNC(SYSDATE), 'Active', NULL, NULL);

    SELECT course_code INTO v_code
    FROM   courses WHERE course_id = p_course_id;

    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
    pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
  ELSE
    p_message := 'Rejected: ' || v_result;
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
  END IF;
END pr_enroll_student;
/



-- 2.4 pr_record_score -------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  NUMBER,
  p_score         IN  NUMBER,
  p_message       OUT VARCHAR2
) IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_score      NUMBER;
  v_grade      VARCHAR2(2);
BEGIN
  -- Look up the owner of the enrollment (for the log) and the old score.
  -- A missing ID is detected later through SQL%ROWCOUNT, so no error here.
  BEGIN
    SELECT student_id, course_id, score
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;

  -- R5: range check
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    p_message := 'Rejected: score must be between 0 and 100';
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': invalid score '
                  || NVL(TO_CHAR(p_score), 'NULL'));
    RETURN;
  END IF;

  v_score := p_score;
  pr_round_score(v_score);                 -- R5: nearest 0.5
  v_grade := fn_letter_grade(v_score);     -- R6

  UPDATE enrollments
  SET    score = v_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN
    p_message := 'Rejected: enrollment ' || p_enrollment_id || ' does not exist';
    pr_log_action('SCORE_REJECTED', NULL, NULL, p_message);
  ELSE
    p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
    pr_log_action('SCORE', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': old score '
                  || NVL(TO_CHAR(v_old_score, 'FM990.0'), 'none')
                  || ', new score ' || TO_CHAR(v_score, 'FM990.0'));
  END IF;
END pr_record_score;
/



-- 2.5 pr_recalculate_gpa ----------------------------------------------
-- R7: GPA = average / 25, 2 decimals, capped at 4.00.
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  NUMBER,
  p_old_gpa    OUT NUMBER,
  p_new_gpa    OUT NUMBER
) IS
  v_avg NUMBER;
BEGIN
  BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20020, 'Student ' || p_student_id || ' not found');
  END;

  v_avg := fn_student_average(p_student_id);

  IF v_avg IS NULL THEN                  -- nothing graded: change nothing
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  p_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4.00);

  IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'GPA changed from ' || NVL(TO_CHAR(p_old_gpa), 'none')
                  || ' to ' || TO_CHAR(p_new_gpa));
  END IF;
END pr_recalculate_gpa;
/



-- =====================================================================
-- 03_procedures.sql   (Phase 2: core procedures)
-- Needs: 01_setup_and_baseline.sql (REGISTRAR_LOG, REGISTRAR_LOG_SEQ)
--        02_functions.sql
--        ENROLLMENT_SEQ (your existing sequence for enrollments.enrollment_id)
-- R9: no procedure here contains COMMIT or ROLLBACK.
-- =====================================================================
SET SERVEROUTPUT ON

-- 2.1 pr_log_action ---------------------------------------------------
-- The only place in the module that writes to REGISTRAR_LOG (R8).
-- logged_by and logged_at fill in from the column defaults (USER, SYSDATE).
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN VARCHAR2,
  p_student_id IN NUMBER,
  p_course_id  IN NUMBER   DEFAULT NULL,
  p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END pr_log_action;
/

-- 2.2 pr_round_score --------------------------------------------------
-- IN OUT: receives the raw score and hands back the rounded one (R5).
CREATE OR REPLACE PROCEDURE pr_round_score (p_score IN OUT NUMBER) IS
BEGIN
  IF p_score IS NOT NULL THEN
    p_score := ROUND(p_score * 2) / 2;   -- 87.3 -> 87.5, 87.2 -> 87.0
  END IF;
END pr_round_score;
/

-- Test block for 2.2
DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After : ' || v_score);   -- expected 87.5
END;
/

-- 2.3 pr_enroll_student -----------------------------------------------
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN  NUMBER,
  p_course_id  IN  NUMBER,
  p_message    OUT VARCHAR2
) IS
  v_result VARCHAR2(50);
  v_code   courses.course_code%TYPE;
BEGIN
  v_result := fn_can_enroll(p_student_id, p_course_id);

  IF v_result = 'OK' THEN
    INSERT INTO enrollments (enrollment_id, student_id, course_id,
                             enrollment_date, status, score, grade)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
            TRUNC(SYSDATE), 'Active', NULL, NULL);

    SELECT course_code INTO v_code
    FROM   courses WHERE course_id = p_course_id;

    p_message := 'Enrolled: ' || fn_student_name(p_student_id) || ' in ' || v_code;
    pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
  ELSE
    p_message := 'Rejected: ' || v_result;
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);
  END IF;
END pr_enroll_student;
/

-- 2.4 pr_record_score -------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN  NUMBER,
  p_score         IN  NUMBER,
  p_message       OUT VARCHAR2
) IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_score      NUMBER;
  v_grade      VARCHAR2(2);
BEGIN
  -- Look up the owner of the enrollment (for the log) and the old score.
  -- A missing ID is detected later through SQL%ROWCOUNT, so no error here.
  BEGIN
    SELECT student_id, course_id, score
    INTO   v_student_id, v_course_id, v_old_score
    FROM   enrollments
    WHERE  enrollment_id = p_enrollment_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END;

  -- R5: range check
  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    p_message := 'Rejected: score must be between 0 and 100';
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': invalid score '
                  || NVL(TO_CHAR(p_score), 'NULL'));
    RETURN;
  END IF;

  v_score := p_score;
  pr_round_score(v_score);                 -- R5: nearest 0.5
  v_grade := fn_letter_grade(v_score);     -- R6

  UPDATE enrollments
  SET    score = v_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN
    p_message := 'Rejected: enrollment ' || p_enrollment_id || ' does not exist';
    pr_log_action('SCORE_REJECTED', NULL, NULL, p_message);
  ELSE
    p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
    pr_log_action('SCORE', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': old score '
                  || NVL(TO_CHAR(v_old_score, 'FM990.0'), 'none')
                  || ', new score ' || TO_CHAR(v_score, 'FM990.0'));
  END IF;
END pr_record_score;
/

-- 2.5 pr_recalculate_gpa ----------------------------------------------
-- R7: GPA = average / 25, 2 decimals, capped at 4.00.
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN  NUMBER,
  p_old_gpa    OUT NUMBER,
  p_new_gpa    OUT NUMBER
) IS
  v_avg NUMBER;
BEGIN
  BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20020, 'Student ' || p_student_id || ' not found');
  END;

  v_avg := fn_student_average(p_student_id);

  IF v_avg IS NULL THEN                  -- nothing graded: change nothing
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;

  p_new_gpa := LEAST(ROUND(v_avg / 25, 2), 4.00);

  IF p_old_gpa IS NULL OR p_old_gpa <> p_new_gpa THEN
    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'GPA changed from ' || NVL(TO_CHAR(p_old_gpa), 'none')
                  || ' to ' || TO_CHAR(p_new_gpa));
  END IF;
END pr_recalculate_gpa;
/





SET SERVEROUTPUT ON

DECLARE
  v_msg  VARCHAR2(400);
  v_stu  NUMBER;
  v_crs  NUMBER;
  v_enr  NUMBER;
  v_old  NUMBER;
  v_new  NUMBER;
BEGIN
  -- Pick one student/course pair that really passes fn_can_enroll
  BEGIN
    SELECT student_id, course_id
    INTO   v_stu, v_crs
    FROM  (SELECT s.student_id, c.course_id
           FROM   students s CROSS JOIN courses c
           WHERE  fn_can_enroll(s.student_id, c.course_id) = 'OK'
           ORDER  BY s.student_id, c.course_id)
    WHERE  ROWNUM = 1;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('No eligible student/course pair found; test skipped.');
      RETURN;
  END;

  pr_enroll_student(v_stu, v_crs, v_msg);  DBMS_OUTPUT.PUT_LINE(v_msg);
  pr_enroll_student(v_stu, v_crs, v_msg);  DBMS_OUTPUT.PUT_LINE(v_msg);  -- duplicate

  SELECT MAX(enrollment_id)
INTO   v_enr
FROM   enrollments
WHERE  student_id = v_stu
AND    course_id = v_crs;

IF v_enr IS NOT NULL THEN

  -- Valid score
  pr_record_score(v_enr, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);

  -- Invalid score
  pr_record_score(v_enr, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);

ELSE
  DBMS_OUTPUT.PUT_LINE('No enrollment found.');
END IF;

-- Invalid enrollment ID
pr_record_score(-999, 50, v_msg);
DBMS_OUTPUT.PUT_LINE(v_msg);

-- Recalculate GPA
pr_recalculate_gpa(v_stu, v_old, v_new);
DBMS_OUTPUT.PUT_LINE(
  'GPA ' ||
  NVL(TO_CHAR(v_old), 'none') ||
  ' -> ' ||
  NVL(TO_CHAR(v_new), 'none')
);

-- Display registrar log
FOR r IN (
  SELECT log_id, action, details
  FROM registrar_log
  ORDER BY log_id
) LOOP
  DBMS_OUTPUT.PUT_LINE(
    r.log_id || ' ' ||
    r.action || ' | ' ||
    r.details
  );
END LOOP;

ROLLBACK;


END;
/


-- =====================================================================
-- 04_batch_and_reports.sql   (Phase 3: cursors)
-- Needs files 01-03.
-- ASSUMED columns (rename if yours differ):
--   courses(course_id, course_code, course_name, max_students,
--           department_id, instructor_id)
--   departments(department_id, department_name)
--   employees(employee_id, first_name, last_name)
-- R9: no COMMIT / ROLLBACK inside the procedures.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 3.1 pr_recalculate_all_gpas -------------------------------------------
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  v_graded NUMBER;
  v_old    NUMBER;
  v_new    NUMBER;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;

  FOR s IN (SELECT student_id
            FROM   students
            WHERE  status = 'Active'
            ORDER  BY student_id) LOOP

    SELECT COUNT(*) INTO v_graded
    FROM   enrollments
    WHERE  student_id = s.student_id
    AND    score IS NOT NULL;

    IF v_graded >= p_min_graded THEN
      pr_recalculate_gpa(s.student_id, v_old, v_new);
      IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/



-- Test for 3.1: two calls (default, then named notation).
-- A ROLLBACK after each call restores the GPAs, so both calls start from
-- the same data and can be compared fairly (R9: the caller decides).
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  -- Call 1: default p_min_graded (= 1), the two OUT values by position
  -- (the middle parameter is skipped, so named notation is needed for it)
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed=' || v_changed
                       || ', unchanged=' || v_unchanged);
  ROLLBACK;

  -- Call 2: named notation, p_min_graded => 3
  pr_recalculate_all_gpas(p_min_graded => 3,
                          p_changed    => v_changed,
                          p_unchanged  => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3 graded)  : changed=' || v_changed
                       || ', unchanged=' || v_unchanged);
  ROLLBACK;
END;
/

-- 3.2 pr_course_report ---------------------------------------------------
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL      -- NULL = all departments
) IS
  -- Outer cursor (explicit: OPEN / FETCH / CLOSE)
  CURSOR c_courses IS
    SELECT c.course_id,
           c.course_code,
           c.course_name,
           NVL(e.first_name || ' ' || e.last_name, 'Unassigned') AS instructor
    FROM   courses c
    LEFT JOIN departments d ON d.department_id = c.department_id
    LEFT JOIN employees   e ON e.employee_id   = c.instructor_id
    WHERE  p_department IS NULL
       OR  d.department_name = p_department
    ORDER  BY c.course_code;

  -- Inner cursor with a parameter
  CURSOR c_enr (p_course_id NUMBER) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status = 'Active';

  v_course c_courses%ROWTYPE;

  -- per-course counters
  v_graded NUMBER;
  v_sum    NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

  -- department totals
  t_courses NUMBER := 0;
  t_enrolled NUMBER := 0;
  t_graded  NUMBER := 0;
  t_sum     NUMBER := 0;
  v_enrolled NUMBER;

  FUNCTION fmt_avg (p_sum NUMBER, p_n NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_n = 0 THEN
      RETURN 'n/a';
    END IF;
    RETURN TO_CHAR(ROUND(p_sum / p_n, 2), 'FM990.00');
  END fmt_avg;
BEGIN
  DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: '
                       || NVL(p_department, 'All departments') || ' =====');

  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_graded := 0; v_sum := 0; v_enrolled := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        -- grade distribution counted with CASE
        v_a := v_a + CASE WHEN r.score >= 90 THEN 1 ELSE 0 END;
        v_b := v_b + CASE WHEN r.score >= 80 AND r.score < 90 THEN 1 ELSE 0 END;
        v_c := v_c + CASE WHEN r.score >= 70 AND r.score < 80 THEN 1 ELSE 0 END;
        v_d := v_d + CASE WHEN r.score >= 60 AND r.score < 70 THEN 1 ELSE 0 END;
        v_f := v_f + CASE WHEN r.score < 60 THEN 1 ELSE 0 END;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('   Instructor : ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('   Seats left : ' || fn_seats_left(v_course.course_id)
                         || '   Enrolled: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('   Graded     : ' || v_graded
                         || '   Average: ' || fmt_avg(v_sum, v_graded));
    DBMS_OUTPUT.PUT_LINE('   Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c
                         || ' D=' || v_d || ' F=' || v_f);

    t_courses  := t_courses + 1;
    t_enrolled := t_enrolled + v_enrolled;
    t_graded   := t_graded + v_graded;
    t_sum      := t_sum + v_sum;
  END LOOP;
  CLOSE c_courses;

  IF t_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
  END IF;

  DBMS_OUTPUT.PUT_LINE('----- TOTAL (' || NVL(p_department, 'All departments') || '): '
                       || t_courses || ' courses, ' || t_enrolled || ' enrollments, '
                       || t_graded || ' graded, average ' || fmt_avg(t_sum, t_graded));
END pr_course_report;
/


-- Test for 3.1: two calls (default, then named notation).
-- A ROLLBACK after each call restores the GPAs, so both calls start from
-- the same data and can be compared fairly (R9: the caller decides).
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  -- Call 1: default p_min_graded (= 1), the two OUT values by position
  -- (the middle parameter is skipped, so named notation is needed for it)
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min 1 graded): changed=' || v_changed
                       || ', unchanged=' || v_unchanged);
  ROLLBACK;

  -- Call 2: named notation, p_min_graded => 3
  pr_recalculate_all_gpas(p_min_graded => 3,
                          p_changed    => v_changed,
                          p_unchanged  => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min 3 graded)  : changed=' || v_changed
                       || ', unchanged=' || v_unchanged);
  ROLLBACK;
END;
/


SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN VARCHAR2 DEFAULT NULL      -- NULL = all departments
) IS
  -- Outer cursor (explicit: OPEN / FETCH / CLOSE)
  CURSOR c_courses IS
    SELECT c.course_id,
           c.course_code,
           c.course_name,
           NVL(TO_CHAR(c.instructor), 'Unassigned') AS instructor
    FROM   courses c
    WHERE  p_department IS NULL
       OR  c.department = p_department
    ORDER  BY c.course_code;

  -- Inner cursor with a parameter
  CURSOR c_enr (p_course_id NUMBER) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status = 'Active';

  v_course c_courses%ROWTYPE;

  -- per-course counters
  v_graded NUMBER;
  v_sum    NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;

  -- department totals
  t_courses  NUMBER := 0;
  t_enrolled NUMBER := 0;
  t_graded   NUMBER := 0;
  t_sum      NUMBER := 0;
  v_enrolled NUMBER;

  FUNCTION fmt_avg (p_sum NUMBER, p_n NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_n = 0 THEN
      RETURN 'n/a';
    END IF;
    RETURN TO_CHAR(ROUND(p_sum / p_n, 2), 'FM990.00');
  END fmt_avg;
BEGIN
  DBMS_OUTPUT.PUT_LINE('===== COURSE REPORT: '
                       || NVL(p_department, 'All departments') || ' =====');

  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_graded := 0; v_sum := 0; v_enrolled := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;

    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrolled := v_enrolled + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        -- grade distribution counted with CASE
        v_a := v_a + CASE WHEN r.score >= 90 THEN 1 ELSE 0 END;
        v_b := v_b + CASE WHEN r.score >= 80 AND r.score < 90 THEN 1 ELSE 0 END;
        v_c := v_c + CASE WHEN r.score >= 70 AND r.score < 80 THEN 1 ELSE 0 END;
        v_d := v_d + CASE WHEN r.score >= 60 AND r.score < 70 THEN 1 ELSE 0 END;
        v_f := v_f + CASE WHEN r.score < 60 THEN 1 ELSE 0 END;
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name);
    DBMS_OUTPUT.PUT_LINE('   Instructor : ' || v_course.instructor);
    DBMS_OUTPUT.PUT_LINE('   Seats left : ' || fn_seats_left(v_course.course_id)
                         || '   Enrolled: ' || v_enrolled);
    DBMS_OUTPUT.PUT_LINE('   Graded     : ' || v_graded
                         || '   Average: ' || fmt_avg(v_sum, v_graded));
    DBMS_OUTPUT.PUT_LINE('   Grades     : A=' || v_a || ' B=' || v_b || ' C=' || v_c
                         || ' D=' || v_d || ' F=' || v_f);

    t_courses  := t_courses + 1;
    t_enrolled := t_enrolled + v_enrolled;
    t_graded   := t_graded + v_graded;
    t_sum      := t_sum + v_sum;
  END LOOP;
  CLOSE c_courses;

  IF t_courses = 0 THEN
    DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
  END IF;

  DBMS_OUTPUT.PUT_LINE('----- TOTAL (' || NVL(p_department, 'All departments') || '): '
                       || t_courses || ' courses, ' || t_enrolled || ' enrollments, '
                       || t_graded || ' graded, average ' || fmt_avg(t_sum, t_graded));
END pr_course_report;
/

-- Three calls required by the task
BEGIN
  pr_course_report('Computer Science');             -- positional
  pr_course_report(p_department => 'English');      -- named
  pr_course_report;                                 -- no argument (all)
END;
/



-- =====================================================================
-- 05_registration_day_test.sql   (Phase 4: integration test)
-- Runs everything in ONE transaction and ends with ROLLBACK, so it can be
-- run again and again with the same results (R9: the caller decides).
-- Run with F5 (SQL Developer) or @05_registration_day_test.sql (SQL*Plus).
-- Needs files 01-04 and a VALID (or disabled) enrollment trigger.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

-- Remember the last log_id before the test, to isolate "this run"
VARIABLE v_base NUMBER
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :v_base FROM registrar_log;
END;
/

-- Baseline count before the test (for Step 7)
SELECT COUNT(*) AS enrollments_before FROM enrollments;

-- ---------------------------------------------------------------------
-- Steps 1 to 5 (one block, no COMMIT)
-- ---------------------------------------------------------------------
DECLARE
  v_msg  VARCHAR2(400);
  v_enr  NUMBER;
  v_old  NUMBER;
  v_new  NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== STEP 1: test conditions ===');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
  DBMS_OUTPUT.PUT_LINE('Student 1049 set to Suspended, course 115 max_students = 3');

  DBMS_OUTPUT.PUT_LINE('=== STEP 2: enrollment requests (T1-T7) ===');
  FOR req IN (SELECT 'T1' AS test, 1010 AS student_id, 103 AS course_id FROM dual
              UNION ALL SELECT 'T2', 1001, 101 FROM dual
              UNION ALL SELECT 'T3', 1016, 110 FROM dual
              UNION ALL SELECT 'T4', 1049, 104 FROM dual
              UNION ALL SELECT 'T5', 1020, 115 FROM dual
              UNION ALL SELECT 'T6', 9999, 101 FROM dual
              UNION ALL SELECT 'T7', 1030, 999 FROM dual
              ORDER BY 1) LOOP
    pr_enroll_student(req.student_id, req.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE(req.test || ': enroll ' || req.student_id || ' in '
                         || req.course_id || ' -> ' || v_msg);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('=== STEP 3: scores (T8-T11) ===');
  -- T8: find the new enrollment id with SQL (not typed)
  SELECT MAX(enrollment_id) INTO v_enr
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  pr_record_score(v_enr, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8 : score 87.3 for 1010 in 103 (enrollment ' || v_enr
                       || ') -> ' || v_msg);

  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9 : score 91.2 for enrollment 3 -> ' || v_msg);

  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10: score 105 for enrollment 5 -> ' || v_msg);

  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11: score 80 for enrollment 9999 -> ' || v_msg);

  DBMS_OUTPUT.PUT_LINE('=== STEP 4: GPA recalculation (T12-T13) ===');
  FOR s IN (SELECT 'T12' AS test, 1001 AS student_id FROM dual
            UNION ALL SELECT 'T13', 1010 FROM dual
            ORDER BY 1) LOOP
    pr_recalculate_gpa(s.student_id, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE(s.test || ': GPA of ' || s.student_id || ': '
                         || NVL(TO_CHAR(v_old, 'FM0.00'), 'none') || ' -> '
                         || NVL(TO_CHAR(v_new, 'FM0.00'), 'none'));
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('=== STEP 5: course report ===');
  pr_course_report('Computer Science');
END;
/

-- ---------------------------------------------------------------------
-- Step 6: verification (SQL recap)  (T14)
-- ---------------------------------------------------------------------
PROMPT === STEP 6a: log rows per action for this run ===
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
WHERE  log_id > :v_base
GROUP  BY action
ORDER  BY action;

PROMPT === STEP 6b: log rows of this run, in order ===
SELECT log_id, action, student_id, course_id, details, logged_by,
       TO_CHAR(logged_at, 'YYYY-MM-DD HH24:MI:SS') AS logged_at
FROM   registrar_log
WHERE  log_id > :v_base
ORDER  BY log_id;

PROMPT === STEP 6c: status of all my functions and procedures ===
SELECT object_type, object_name, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER  BY object_type, object_name;

SELECT COUNT(*) AS invalid_objects
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
AND    status <> 'VALID';

-- ---------------------------------------------------------------------
-- Step 7: clean up (T15)
-- ---------------------------------------------------------------------
ROLLBACK;

PROMPT === STEP 7: after ROLLBACK ===
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;   -- expected 75

SELECT COUNT(*) AS test_rows_in_log
FROM   registrar_log
WHERE  log_id > :v_base;                                           -- expected 0

SELECT (SELECT status       FROM students WHERE student_id = 1049) AS status_1049,
       (SELECT max_students FROM courses  WHERE course_id  = 115)  AS max_students_115
FROM   dual;                                  -- back to the original values
