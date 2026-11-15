-- ============================================================
-- Phase 0: Setup and SQL baseline
-- Author: Isaro Kelly | ID: 20251SEN153
-- ============================================================
SET SERVEROUTPUT ON
 
-- 0.1 Log table + sequence (R8)
CREATE TABLE registrar_log (
  log_id     NUMBER PRIMARY KEY,
  action     VARCHAR2(30) NOT NULL,
  student_id NUMBER,
  course_id  NUMBER,
  details    VARCHAR2(400),
  logged_by  VARCHAR2(30) DEFAULT USER,
  logged_at  DATE DEFAULT SYSDATE,
  CONSTRAINT ck_registrar_log_action CHECK
    (action IN ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);
 
CREATE SEQUENCE registrar_log_seq START WITH 1;
 
-- Sequence for enrollment IDs (created only if it does not already exist)
DECLARE
  v_exists NUMBER;
  v_start  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_exists
  FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';
  IF v_exists = 0 THEN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_start FROM enrollments;
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_seq START WITH ' || v_start;
  END IF;
END;
/
 
-- 0.2 (a) Capacity overview (courses with no enrollments still appear)
SELECT c.course_code,
       c.course_name,
       c.max_students,
       COUNT(e.enrollment_id)                              AS active_enrollments,
       c.max_students - COUNT(e.enrollment_id)             AS seats_left,
       ROUND(COUNT(e.enrollment_id) * 100
             / NULLIF(c.max_students, 0), 1)               AS fill_rate_pct
FROM   courses c
LEFT JOIN enrollments e
       ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.course_name, c.max_students
ORDER BY fill_rate_pct DESC NULLS LAST;
 
-- 0.2 (b) GPA check: stored GPA vs the GPA rule R7 would give (> 0.5 apart)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       s.gpa AS stored_gpa,
       LEAST(ROUND(AVG(e.score) / 25, 2), 4)AS r7_gpa
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
                    AND e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name, s.gpa
HAVING ABS(s.gpa - LEAST(ROUND(AVG(e.score) / 25, 2), 4)) > 0.5
ORDER BY s.student_id;
 
-- 0.2 (c) Waiting for grades (subquery + EXISTS, no join)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       (SELECT COUNT(*) FROM enrollments e2
        WHERE e2.student_id = s.student_id
          AND e2.score IS NULL) AS ungraded_courses
FROM   students s
WHERE  EXISTS (SELECT 1 FROM enrollments e
               WHERE e.student_id = s.student_id
                 AND e.score IS NULL)
ORDER BY ungraded_courses DESC, s.student_id;
 



 -- ============================================================
-- Phase 1: Helper functions (none of them change data)
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2 IS
BEGIN
  RETURN CASE
           WHEN p_score IS NULL THEN NULL
           WHEN p_score >= 90   THEN 'A'
           WHEN p_score >= 80   THEN 'B'
           WHEN p_score >= 70   THEN 'C'
           WHEN p_score >= 60   THEN 'D'
           ELSE 'F'
         END;
END fn_letter_grade;
/

-- ============================================
-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 name, or 'Unknown student' if ID does not exist
-- Rules   : none
-- Author  : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_name (
  p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
  v_name VARCHAR2(101);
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

-- ============================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still free in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER = max_students - Active enrollments;
--           NULL if the course does not exist
-- Rules   : R3
-- Author  : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE FUNCTION fn_seats_left (
  p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
  v_max   courses.max_students%TYPE;
  v_taken NUMBER;
BEGIN
  SELECT max_students INTO v_max
  FROM   courses
  WHERE  course_id = p_course_id;
 
  SELECT COUNT(*) INTO v_taken
  FROM   enrollments
  WHERE  course_id = p_course_id
  AND    status = 'Active';
 
  RETURN v_max - v_taken;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RETURN NULL;
END fn_seats_left;
/
 

 -- ============================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimals; NULL if nothing is graded
-- Rules   : R7 (basis of the GPA)
-- Author  : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE FUNCTION fn_student_average (
  p_student_id IN students.student_id%TYPE
) RETURN NUMBER IS
  v_avg NUMBER;
BEGIN
  SELECT ROUND(AVG(score), 2)
  INTO   v_avg
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    score IS NOT NULL;
  RETURN v_avg;           -- AVG over zero rows gives NULL, no exception
END fn_student_average;
/


-- ============================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks the enrollment rules in a fixed order
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 'OK' or the first failing rule:
--           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
--           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
-- Rules   : R1, R2, R3, R4
-- Author  : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 IS
  c_active_status CONSTANT students.status%TYPE := 'Active';
  c_advanced_lvl  CONSTANT VARCHAR2(1)          := '5';
  c_min_gpa       CONSTANT students.gpa%TYPE    := 3.0;
 
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_count  NUMBER;
  v_seats  NUMBER;
BEGIN
  -- student exists?
  BEGIN
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
  END;
 
  -- R1
  IF v_status IS NULL OR v_status <> c_active_status THEN
    RETURN 'STUDENT NOT ACTIVE';
  END IF;
 
  -- course exists?
  BEGIN
    SELECT course_code INTO v_code
    FROM   courses
    WHERE  course_id = p_course_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
  END;
 
  -- R2
  SELECT COUNT(*) INTO v_count
  FROM   enrollments
  WHERE  student_id = p_student_id
  AND    course_id  = p_course_id;
  IF v_count > 0 THEN
    RETURN 'ALREADY ENROLLED';
  END IF;
 
  -- R3 (reuse fn_seats_left)
  v_seats := fn_seats_left(p_course_id);
  IF v_seats <= 0 THEN
    RETURN 'COURSE FULL';
  END IF;
 
  -- R4: first digit of the number in the code (e.g. CS501 -> 5)
  IF SUBSTR(REGEXP_SUBSTR(v_code, '[0-9]+'), 1, 1) = c_advanced_lvl
     AND NVL(v_gpa, 0) < c_min_gpa THEN
    RETURN 'GPA TOO LOW';
  END IF;
 
  RETURN 'OK';
END fn_can_enroll;
/


-- ------------------------------------------------------------
-- Proof that each function works inside SQL (real rows)
-- ------------------------------------------------------------
SELECT enrollment_id, score, fn_letter_grade(score) AS letter
FROM   enrollments
FETCH FIRST 10 ROWS ONLY;
 
SELECT student_id, fn_student_name(student_id) AS student_name
FROM   students
FETCH FIRST 10 ROWS ONLY;
 
SELECT course_id, course_code, max_students, fn_seats_left(course_id) AS seats_left
FROM   courses;
 
SELECT student_id, fn_student_average(student_id) AS avg_score
FROM   students
FETCH FIRST 10 ROWS ONLY;
 
SELECT enrollment_id, student_id, course_id,
       fn_can_enroll(student_id, course_id) AS can_enroll
FROM   enrollments
FETCH FIRST 10 ROWS ONLY;
 

 -- ============================================================
-- Phase 2: Core procedures (no COMMIT / ROLLBACK anywhere: R9)
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================
-- PROCEDURE: pr_log_action
-- Purpose  : writes one row to REGISTRAR_LOG
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE DEFAULT NULL
--            p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL
--            p_details    IN registrar_log.details%TYPE    DEFAULT NULL
-- Rules    : R8, R9
-- Author   : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE DEFAULT NULL,
  p_course_id  IN registrar_log.course_id%TYPE  DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE    DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
  -- logged_by (USER) and logged_at (SYSDATE) come from the column defaults
END pr_log_action;
/



-- ============================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
) IS
  c_step CONSTANT NUMBER := 0.5;
BEGIN
  IF p_score IS NOT NULL THEN
    p_score := ROUND(p_score / c_step) * c_step;
  END IF;
END pr_round_score;
/
 
-- Short test: a variable holding 87.3 must contain 87.5 after the call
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
-- Purpose  : enrolls a student if fn_can_enroll says OK, and logs it
-- Params   : p_student_id IN students.student_id%TYPE
--            p_course_id  IN courses.course_id%TYPE
--            p_message    OUT VARCHAR2
--              'Enrolled: [student name] in [course code]'
--              or 'Rejected: [reason]'
-- Rules    : R1, R2, R3, R4, R8, R9
-- Author   : Isaro Kelly | ID: 20251SEN153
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
    pr_log_action('ENROLL', p_student_id, p_course_id, p_message);
  ELSE
    p_message := 'Rejected: ' || v_result;
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'Reason: ' || v_result);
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
-- Author   : Isaro Kelly | ID: 20251SEN153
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
  -- Fetch old values for the log; a missing row is detected later by SQL%ROWCOUNT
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
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': invalid score ' || p_score);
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
    p_message := 'Rejected: enrollment not found';
    pr_log_action('SCORE_REJECTED', NULL, NULL,
                  'Enrollment ' || p_enrollment_id || ' does not exist');
  ELSE
    p_message := 'Score saved: ' || v_score || ' (' || v_grade || ')';
    pr_log_action('SCORE', v_student_id, v_course_id,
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
-- Author   : Isaro Kelly | ID: 20251SEN153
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
 
  IF v_avg IS NULL THEN                -- no graded course: nothing changes
    p_new_gpa := p_old_gpa;
    RETURN;
  END IF;
 
  p_new_gpa := LEAST(ROUND(v_avg / c_divisor, 2), c_max_gpa);
 
  IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
    UPDATE students
    SET    gpa = p_new_gpa
    WHERE  student_id = p_student_id;
 
    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'Old GPA: ' || NVL(TO_CHAR(p_old_gpa), 'none') ||
                  ', new GPA: ' || p_new_gpa);
  END IF;
END pr_recalculate_gpa;
/
 


 -- ============================================================
-- Phase 3: Batch processing and reports with cursors
-- ============================================================
SET SERVEROUTPUT ON
 
-- ============================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose  : recalculates the GPA of every Active student that has
--            at least p_min_graded graded courses
-- Params   : p_min_graded IN  NUMBER DEFAULT 1
--            p_changed    OUT NUMBER   (GPAs that changed)
--            p_unchanged  OUT NUMBER   (GPAs that stayed the same)
-- Rules    : R1 (Active only), R7, R8, R9
-- Author   : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN  NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  c_active_status CONSTANT students.status%TYPE := 'Active';
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  p_changed   := 0;
  p_unchanged := 0;
 
  FOR r IN (SELECT s.student_id
            FROM   students s
            WHERE  s.status = c_active_status
            AND   (SELECT COUNT(*)
                   FROM   enrollments e
                   WHERE  e.student_id = s.student_id
                   AND    e.score IS NOT NULL) >= p_min_graded
            ORDER BY s.student_id)
  LOOP
    pr_recalculate_gpa(r.student_id, v_old, v_new);
    IF NVL(v_old, -1) <> NVL(v_new, -1) THEN
      p_changed := p_changed + 1;
    ELSE
      p_unchanged := p_unchanged + 1;
    END IF;
  END LOOP;
END pr_recalculate_all_gpas;
/
 



 -- ============================================
-- PROCEDURE: pr_course_report
-- Purpose  : prints, per course, seats left, graded count, average and
--            A/B/C/D/F distribution, then a department total
-- Params   : p_department IN courses.department%TYPE DEFAULT NULL
--            (NULL = all departments)
-- Rules    : R3 (seats), R6 (letters), R9
-- Author   : Isaro Kelly | ID: 20251SEN153
-- ============================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL
) IS
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL OR department = p_department
    ORDER BY course_code;
 
  CURSOR c_enr (p_course_id courses.course_id%TYPE) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id;
 
  v_course c_courses%ROWTYPE;
  v_grade  VARCHAR2(1);
  v_graded NUMBER;
  v_sum    NUMBER;
  v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER;
 
  v_tot_courses NUMBER := 0;
  v_tot_enrol   NUMBER := 0;
  v_tot_graded  NUMBER := 0;
  v_enrol       NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('COURSE REPORT - ' || NVL(p_department, 'All departments'));
  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
 
  OPEN c_courses;
  LOOP
    FETCH c_courses INTO v_course;
    EXIT WHEN c_courses%NOTFOUND;
 
    v_graded := 0; v_sum := 0; v_enrol := 0;
    v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0;
 
    FOR r IN c_enr(v_course.course_id) LOOP
      v_enrol := v_enrol + 1;
      IF r.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum    := v_sum + r.score;
        v_grade  := fn_letter_grade(r.score);
        CASE v_grade
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          ELSE          v_f := v_f + 1;
        END CASE;
      END IF;
    END LOOP;
 
    DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name ||
                         ' | Instructor: ' || NVL(v_course.instructor, 'n/a'));
    DBMS_OUTPUT.PUT_LINE('   Seats left: ' || fn_seats_left(v_course.course_id) ||
                         ' | Graded: ' || v_graded ||
                         ' | Average: ' ||
                         CASE WHEN v_graded = 0 THEN 'n/a'
                              ELSE TO_CHAR(ROUND(v_sum / v_graded, 2)) END);
    DBMS_OUTPUT.PUT_LINE('   Grades  A:' || v_a || '  B:' || v_b || '  C:' || v_c ||
                         '  D:' || v_d || '  F:' || v_f);
 
    v_tot_courses := v_tot_courses + 1;
    v_tot_enrol   := v_tot_enrol + v_enrol;
    v_tot_graded  := v_tot_graded + v_graded;
  END LOOP;
  CLOSE c_courses;
 
  DBMS_OUTPUT.PUT_LINE('--------------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('TOTAL ' || NVL(p_department, 'All departments') ||
                       ': ' || v_tot_courses || ' courses, ' ||
                       v_tot_enrol || ' enrollments, ' ||
                       v_tot_graded || ' graded');
END pr_course_report;
/
 
-- ------------------------------------------------------------
-- 3.1 Calls: default vs named notation (rolled back after each
--     call so both calls start from the same data)
-- ------------------------------------------------------------
DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default (min graded 1) -> changed: ' || v_changed ||
                       ', unchanged: ' || v_unchanged);
  ROLLBACK;
 
  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Named (min graded 3)   -> changed: ' || v_changed ||
                       ', unchanged: ' || v_unchanged);
  ROLLBACK;
END;
/
 
-- ------------------------------------------------------------
-- 3.2 Calls: positional, named, and no argument
-- ------------------------------------------------------------
BEGIN
  pr_course_report('Computer Science');          -- positional
  pr_course_report(p_department => 'English');  -- named
  pr_course_report;                              -- no argument
END;
/



-- ============================================================
-- Phase 4: Registration Day integration test
-- One anonymous block, ends with ROLLBACK, safe to re-run.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
 
DECLARE
  v_msg    VARCHAR2(4000);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
  v_n      NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Step 1: test conditions ===');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
 
  DBMS_OUTPUT.PUT_LINE('=== Step 2: enrollment requests ===');
  FOR r IN (SELECT 'T1' AS test_no, 1010 AS sid, 103 AS cid FROM dual UNION ALL
            SELECT 'T2', 1001, 101 FROM dual UNION ALL
            SELECT 'T3', 1016, 110 FROM dual UNION ALL
            SELECT 'T4', 1049, 104 FROM dual UNION ALL
            SELECT 'T5', 1020, 115 FROM dual UNION ALL
            SELECT 'T6', 9999, 101 FROM dual UNION ALL
            SELECT 'T7', 1030, 999 FROM dual)
  LOOP
    pr_enroll_student(r.sid, r.cid, v_msg);
    DBMS_OUTPUT.PUT_LINE(r.test_no || ' Enroll ' || r.sid || ' in ' || r.cid || ' -> ' || v_msg);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('=== Step 3: scores ===');
  SELECT enrollment_id INTO v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8  Score 87.3 for 1010 in 103 -> ' || v_msg);
 
  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9  Score 91.2 for enrollment 3 -> ' || v_msg);
 
  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10 Score 105 for enrollment 5 -> ' || v_msg);
 
  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11 Score 80 for enrollment 9999 -> ' || v_msg);
 
  DBMS_OUTPUT.PUT_LINE('=== Step 4: GPA recalculation ===');
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T12 GPA of 1001: ' || v_old || ' -> ' || v_new);
  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T13 GPA of 1010: ' || v_old || ' -> ' || v_new);
 
  DBMS_OUTPUT.PUT_LINE('=== Step 5: report ===');
  pr_course_report('Computer Science');
 
  DBMS_OUTPUT.PUT_LINE('=== Step 6: verification ===');
  DBMS_OUTPUT.PUT_LINE('T14 Log rows per action:');
  FOR r IN (SELECT action, COUNT(*) AS n
            FROM   registrar_log
            GROUP BY action
            ORDER BY action)
  LOOP
    DBMS_OUTPUT.PUT_LINE('   ' || r.action || ' ' || r.n);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('Functions and procedures (USER_OBJECTS):');
  FOR r IN (SELECT object_name, object_type, status
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
            ORDER BY object_type, object_name)
  LOOP
    DBMS_OUTPUT.PUT_LINE('   ' || RPAD(r.object_type, 10) || RPAD(r.object_name, 28) || r.status);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('=== Step 7: clean up ===');
  ROLLBACK;
 
  SELECT COUNT(*) INTO v_n FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('T15 Enrollments after ROLLBACK: ' || v_n);
  SELECT COUNT(*) INTO v_n FROM registrar_log;
  DBMS_OUTPUT.PUT_LINE('T15 Registrar_log rows after ROLLBACK: ' || v_n);
END;
/
 
 