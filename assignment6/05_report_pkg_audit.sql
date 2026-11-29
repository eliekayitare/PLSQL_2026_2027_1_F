-- ===========================================
-- PACKAGE : report_pkg (re-created with audit_report)
-- Purpose : Assignment 5 reports and tuition + audit report for ENROLLMENT_AUDIT
-- Public  : tuition_for_credits, tuition_for_student, student_transcript,
--           course_report, audit_report
-- Rules   : R10 (tuition), R6, R7 (audit trail)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript (p_student_id IN NUMBER);
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report (p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- ---------------------------------------------------------------
  -- tuition_for_credits
  -- Purpose : credits multiplied by the tuition rate constant
  -- Params  : p_credits IN NUMBER
  -- Returns : NUMBER (tuition in RWF)
  -- Rules   : R10
  -- ---------------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- ---------------------------------------------------------------
  -- tuition_for_student
  -- Purpose : credits of the student's Active enrollments, priced by tuition_for_credits
  -- Params  : p_student_id IN NUMBER
  -- Returns : NUMBER (tuition in RWF)
  -- Rules   : R10
  -- ---------------------------------------------------------------
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enroll_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- student_transcript: one line per course (cursor FOR loop), then GPA,
  -- total credits (Active) and tuition.
  -- Param: p_student_id. Rules: R6, R7, R10.
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    IF reg_util_pkg.student_name(p_student_id) = 'Unknown student' THEN
      DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
      RETURN;
    END IF;

    SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;

    DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                         || ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE(RPAD('Code', 10) || RPAD('Course', 32) || RPAD('Cr', 4)
                         || RPAD('Score', 12) || 'Grade');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 10)
        || RPAD(SUBSTR(r.course_name, 1, 30), 32)
        || RPAD(NVL(TO_CHAR(r.credits), '-'), 4)
        || RPAD(NVL(TO_CHAR(r.score, 'FM990.0'), 'Not graded'), 12)
        || NVL(reg_util_pkg.letter_grade(r.score), '-'));
      IF r.status = reg_constants_pkg.c_enroll_active THEN
        v_credits := v_credits + NVL(r.credits, 0);
      END IF;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
        || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  -- course_report: explicit outer cursor over courses, inner cursor with a
  -- parameter over enrollments. Prints seats left and grade distribution.
  -- Param: p_department (NULL = all). Rules: R3, R6.
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
      FROM   courses
      WHERE  p_department IS NULL
         OR  UPPER(department) = UPPER(p_department)
      ORDER  BY course_code;

    CURSOR c_enr (p_cid NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_cid;

    v_course  c_courses%ROWTYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_u NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('COURSE REPORT - department: '
                         || NVL(p_department, 'ALL'));
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;

      FOR r IN c_enr(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(r.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE          v_u := v_u + 1;      -- NULL score = ungraded
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 10)
        || RPAD(SUBSTR(v_course.course_name, 1, 28), 30)
        || 'Seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), '-')
        || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
        || ' D=' || v_d || ' F=' || v_f || ' Ungraded=' || v_u);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- ---------------------------------------------------------------
  -- audit_report: prints the ENROLLMENT_AUDIT rows written since p_since.
  -- Purpose : outer explicit cursor over the distinct enrollments with audit
  --           rows, inner cursor (parameter p_enrollment_id) over their rows
  -- Params  : p_since IN TIMESTAMP (default: start of today)
  -- Rules   : R7 (reads the audit trail)
  -- ---------------------------------------------------------------
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS

    CURSOR c_enr IS
      SELECT a.enrollment_id,
             s.first_name || ' ' || s.last_name AS student_name,
             c.course_code
      FROM   enrollment_audit a
      LEFT JOIN students s ON s.student_id = a.student_id
      LEFT JOIN courses  c ON c.course_id  = a.course_id
      WHERE  a.changed_at >= p_since
      GROUP  BY a.enrollment_id, s.first_name, s.last_name, c.course_code
      ORDER  BY a.enrollment_id;

    CURSOR c_aud(p_enrollment_id NUMBER) IS
      SELECT audit_id, action, old_status, new_status,
             old_score, new_score, old_grade, new_grade,
             changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER  BY audit_id;

    v_enr   c_enr%ROWTYPE;
    v_ins   PLS_INTEGER := 0;
    v_upd   PLS_INTEGER := 0;
    v_del   PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Audit report since ' ||
                         TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' ===');
    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | ' ||
                           NVL(v_enr.student_name, 'unknown student') || ' | ' ||
                           NVL(v_enr.course_code, 'unknown course'));

      FOR a IN c_aud(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || a.action ||
          ' | status ' || NVL(a.old_status, '-') || ' -> ' || NVL(a.new_status, '-') ||
          ' | score '  || NVL(TO_CHAR(a.old_score, 'FM990.0'), '-') || ' -> ' ||
                          NVL(TO_CHAR(a.new_score, 'FM990.0'), '-') ||
          ' | grade '  || NVL(a.old_grade, '-') || ' -> ' || NVL(a.new_grade, '-') ||
          ' | by ' || a.changed_by || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));

        v_ins := v_ins + CASE a.action WHEN 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE a.action WHEN 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE a.action WHEN 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('Total reported: inserts=' || v_ins ||
                         ' updates=' || v_upd || ' deletes=' || v_del);
  END audit_report;

END report_pkg;
/
SHOW ERRORS
