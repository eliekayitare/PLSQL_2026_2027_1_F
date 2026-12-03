-- ============================================================
-- File   : 05_report_pkg_audit.sql
-- Phase  : 4 - Audit report in report_pkg
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Needs  : enrollment_audit (01), triggers (03, 04), Assignment 5 packages
-- Note   : specification and body are re-created in full; the four
--          Assignment 5 subprograms are unchanged, audit_report is new.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- ------------------------------------------------------------
-- Specification
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE report_pkg AS

  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;

  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;

  PROCEDURE student_transcript (p_student_id IN NUMBER);

  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);

  -- NEW (Assignment 6): audit trail report
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Body
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY report_pkg AS

  ---------------------------------------------------------------------
  -- tuition_for_credits
  -- Purpose : tuition for a number of credits
  -- Params  : p_credits (IN); NULL is treated as 0
  -- Rules   : R10 (rate comes from reg_constants_pkg)
  ---------------------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  ---------------------------------------------------------------------
  -- tuition_for_student
  -- Purpose : tuition of a student over his/her Active enrollments
  -- Params  : p_student_id (IN); 0 if the student has no Active courses
  -- Rules   : R10; calls tuition_for_credits (rate used in one place)
  ---------------------------------------------------------------------
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_credits
    FROM   enrollments e
           JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enrollment_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  ---------------------------------------------------------------------
  -- student_transcript
  -- Purpose : print one line per enrolled course, then GPA, total
  --           credits and tuition
  -- Params  : p_student_id (IN)
  -- Rules   : R6 (grade), R10 (credits and tuition count Active
  --           enrollments only). Uses a cursor FOR loop.
  ---------------------------------------------------------------------
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
    v_lines   PLS_INTEGER := 0;
  BEGIN
    BEGIN
      SELECT gpa
      INTO   v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Unknown student: ' || p_student_id);
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 9) || RPAD('Course', 32) || RPAD('Cr', 4)
                         || RPAD('Score', 12) || RPAD('Grade', 6) || 'Status');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 75, '-'));

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM   enrollments e
                     JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP

      DBMS_OUTPUT.PUT_LINE(
           RPAD(r.course_code, 9)
        || RPAD(SUBSTR(r.course_name, 1, 30), 32)
        || RPAD(NVL(TO_CHAR(r.credits), '-'), 4)
        || RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12)
        || RPAD(NVL(reg_util_pkg.letter_grade(r.score), '-'), 6)
        || r.status);

      v_lines := v_lines + 1;
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + NVL(r.credits, 0);
      END IF;
    END LOOP;

    IF v_lines = 0 THEN
      DBMS_OUTPUT.PUT_LINE('(no enrollments)');
    END IF;

    DBMS_OUTPUT.PUT_LINE(RPAD('-', 75, '-'));
    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'N/A'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits || ' (Active enrollments)');
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
                         || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;

  ---------------------------------------------------------------------
  -- course_report
  -- Purpose : for each course of a department (all when NULL) print
  --           seats left and the grade distribution
  -- Params  : p_department (IN, DEFAULT NULL = all departments)
  -- Rules   : R6 (letters via reg_util_pkg.letter_grade), R3 (seats).
  --           Explicit outer cursor + parameterized inner cursor.
  --           Counts ALL enrollments of the course (same as Phase 0).
  ---------------------------------------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL
         OR  UPPER(department) = UPPER(TRIM(p_department))
      ORDER  BY course_code;

    CURSOR c_enr (cp_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = cp_course_id;

    v_course  c_courses%ROWTYPE;
    v_a       PLS_INTEGER;
    v_b       PLS_INTEGER;
    v_c       PLS_INTEGER;
    v_d       PLS_INTEGER;
    v_f       PLS_INTEGER;
    v_ungr    PLS_INTEGER;
    v_courses PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - department: '
                         || NVL(p_department, 'ALL'));

    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;
      v_courses := v_courses + 1;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungr := 0;

      FOR r IN c_enr(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(r.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE          v_ungr := v_ungr + 1;   -- NULL score = ungraded
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(v_course.course_code || ' - ' || v_course.course_name
                           || ' | seats left: '
                           || reg_util_pkg.seats_left(v_course.course_id));
      DBMS_OUTPUT.PUT_LINE('    A=' || v_a || '  B=' || v_b || '  C=' || v_c
                           || '  D=' || v_d || '  F=' || v_f
                           || '  Ungraded=' || v_ungr);
    END LOOP;
    CLOSE c_courses;

    IF v_courses = 0 THEN
      DBMS_OUTPUT.PUT_LINE('(no courses found)');
    END IF;
  END course_report;

  ---------------------------------------------------------------------
  -- audit_report                                     (NEW, Assignment 6)
  -- Purpose : print the audit trail per enrollment since p_since, then
  --           the number of inserts, updates and deletes reported
  -- Params  : p_since (IN, DEFAULT today 00:00)
  -- Rules   : R7 (reads ENROLLMENT_AUDIT written by trg_enrollments_audit).
  --           Explicit outer cursor (OPEN/FETCH/CLOSE) + inner cursor
  --           with a parameter processed by a cursor FOR loop.
  ---------------------------------------------------------------------
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS

    -- Outer cursor: distinct enrollments that have audit rows since p_since
    CURSOR c_enr IS
      SELECT DISTINCT enrollment_id
      FROM   enrollment_audit
      WHERE  changed_at >= p_since
      ORDER  BY enrollment_id;

    -- Inner cursor with a parameter: audit rows of one enrollment, in order
    CURSOR c_aud (p_enrollment_id NUMBER) IS
      SELECT action, old_score, new_score, old_grade, new_grade,
             changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER  BY changed_at, audit_id;

    v_enr     c_enr%ROWTYPE;
    v_student VARCHAR2(101);
    v_course  courses.course_code%TYPE;
    v_ins     PLS_INTEGER := 0;
    v_upd     PLS_INTEGER := 0;
    v_del     PLS_INTEGER := 0;

    -- formats a score: 78.5 / NULL
    FUNCTION fmt (p_score NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN NVL(TO_CHAR(p_score, 'FM990.0'), 'NULL');
    END fmt;

  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== AUDIT REPORT since '
                         || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' =====');

    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      -- Student and course come from the ids stored in the audit row,
      -- because the enrollment itself may have been deleted.
      BEGIN
        SELECT s.first_name || ' ' || s.last_name, c.course_code
        INTO   v_student, v_course
        FROM  (SELECT student_id, course_id
               FROM   enrollment_audit
               WHERE  enrollment_id = v_enr.enrollment_id
               AND    ROWNUM = 1) a
               JOIN students s ON s.student_id = a.student_id
               JOIN courses  c ON c.course_id  = a.course_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          v_student := 'Unknown student';
          v_course  := '?';
      END;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | '
                           || v_student || ' | ' || v_course);

      FOR a IN c_aud(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || a.action
          || ' score ' || fmt(a.old_score) || ' -> ' || fmt(a.new_score)
          || ' grade ' || NVL(a.old_grade, 'NULL') || ' -> ' || NVL(a.new_grade, 'NULL')
          || ' | by ' || a.changed_by
          || ' at '   || TO_CHAR(a.changed_at, 'HH24:MI:SS'));

        -- count with CASE inside the loop
        v_ins := v_ins + CASE WHEN a.action = 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE WHEN a.action = 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE WHEN a.action = 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('----------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_ins || ' | Updates: ' || v_upd
                         || ' | Deletes: ' || v_del);
  END audit_report;

END report_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Compile status (report_pkg and everything that depends on it)
-- ------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER  BY object_name, object_type;

-- ------------------------------------------------------------
-- TEST 1: report with real changes (I, U, U, D), then ROLLBACK
-- ------------------------------------------------------------
DECLARE
    v_id enrollments.enrollment_id%TYPE;
BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1010, 103);
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;
    UPDATE enrollments SET score = 70.2 WHERE enrollment_id = 16;
    DELETE FROM enrollments WHERE enrollment_id = 75;

    report_pkg.audit_report;          -- default: since today 00:00
    ROLLBACK;
END;
/

-- ------------------------------------------------------------
-- TEST 2: after the rollback there is nothing left to report
-- ------------------------------------------------------------
BEGIN
    report_pkg.audit_report(SYSTIMESTAMP - INTERVAL '1' MINUTE);
END;
/



