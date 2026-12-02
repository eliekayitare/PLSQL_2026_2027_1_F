-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition, student transcript, course report (Assignment 5)
--           + audit report (Assignment 6)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
  -- NEW (Assignment 6)
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  -- -------------------------------------------
  -- Routine : tuition_for_credits
  -- Purpose : credits multiplied by the tuition rate constant
  -- Params  : p_credits IN
  -- Rules   : R10
  -- -------------------------------------------
  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- -------------------------------------------
  -- Routine : tuition_for_student
  -- Purpose : tuition over the student's Active enrollments, calls tuition_for_credits
  -- Params  : p_student_id IN
  -- Rules   : R10
  -- -------------------------------------------
  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
      FROM enrollments e
      JOIN courses c ON c.course_id = e.course_id
     WHERE e.student_id = p_student_id
       AND e.status     = reg_constants_pkg.c_enrollment_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- -------------------------------------------
  -- Routine : student_transcript
  -- Purpose : one line per enrollment, then GPA, total credits and tuition
  -- Params  : p_student_id IN
  -- Rules   : R6, R7, R10
  -- -------------------------------------------
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
    v_score   VARCHAR2(20);
    v_grade   VARCHAR2(5);
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Unknown student');
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));

    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
                FROM enrollments e
                JOIN courses c ON c.course_id = e.course_id
               WHERE e.student_id = p_student_id
               ORDER BY c.course_code) LOOP
      IF r.score IS NULL THEN
        v_score := 'Not graded';
        v_grade := '-';
      ELSE
        v_score := TO_CHAR(r.score);
        v_grade := reg_util_pkg.letter_grade(r.score);
      END IF;

      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + NVL(r.credits, 0);
      END IF;

      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || RPAD(r.course_name, 32)
        || LPAD(r.credits, 3) || '  ' || RPAD(v_score, 12) || v_grade);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa), 'n/a'));
    DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
    DBMS_OUTPUT.PUT_LINE('Tuition       : '
      || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END student_transcript;

  -- -------------------------------------------
  -- Routine : course_report
  -- Purpose : per course, seats left and A-F distribution
  --           (explicit outer cursor, parameterised inner cursor)
  -- Params  : p_department IN, DEFAULT NULL means all departments
  -- Rules   : R3, R6
  -- -------------------------------------------
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT course_id, course_code, course_name
        FROM courses
       WHERE p_department IS NULL OR department = p_department
       ORDER BY course_code;

    CURSOR c_enr(p_course_id NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_course_id;

    v_course c_courses%ROWTYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_ung NUMBER;
    v_grade VARCHAR2(5);
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;

      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ung := 0;

      FOR e IN c_enr(v_course.course_id) LOOP
        v_grade := reg_util_pkg.letter_grade(e.score);
        CASE v_grade
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE v_ung := v_ung + 1;
        END CASE;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8)
        || RPAD(v_course.course_name, 30)
        || 'Seats left ' || LPAD(NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a'), 3)
        || ' | A ' || v_a || ' B ' || v_b || ' C ' || v_c
        || ' D ' || v_d || ' F ' || v_f || ' Ungraded ' || v_ung);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  -- ===========================================
  -- NEW (Assignment 6) : audit_report
  -- Purpose : per enrollment, every audited change since p_since
  -- Params  : p_since IN, DEFAULT start of today
  -- Rules   : R7
  -- ===========================================
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- Explicit outer cursor: distinct enrollments with audit rows
    CURSOR c_enr IS
      SELECT DISTINCT enrollment_id, student_id, course_id
        FROM enrollment_audit
       WHERE changed_at >= p_since
       ORDER BY enrollment_id;

    -- Inner cursor with a parameter: audit rows of one enrollment, in order
    CURSOR c_aud(p_enrollment_id NUMBER) IS
      SELECT audit_id, action, old_score, new_score,
             old_grade, new_grade, changed_by, changed_at
        FROM enrollment_audit
       WHERE enrollment_id = p_enrollment_id
         AND changed_at >= p_since
       ORDER BY changed_at, audit_id;

    v_enr   c_enr%ROWTYPE;
    v_name  VARCHAR2(100);
    v_code  courses.course_code%TYPE;
    v_ins   PLS_INTEGER := 0;
    v_upd   PLS_INTEGER := 0;
    v_del   PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('===== AUDIT REPORT since '
      || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ' =====');

    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;

      BEGIN
        SELECT first_name || ' ' || last_name INTO v_name
          FROM students WHERE student_id = v_enr.student_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_name := '(unknown student)';
      END;

      BEGIN
        SELECT course_code INTO v_code
          FROM courses WHERE course_id = v_enr.course_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_code := '(unknown course)';
      END;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id
        || ' | ' || v_name || ' | ' || v_code);

      FOR a IN c_aud(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || a.action
          || ' | score ' || NVL(TO_CHAR(a.old_score), 'NULL')
          || ' -> '      || NVL(TO_CHAR(a.new_score), 'NULL')
          || ' | grade ' || NVL(a.old_grade, 'NULL')
          || ' -> '      || NVL(a.new_grade, 'NULL')
          || ' | by '    || a.changed_by
          || ' at '      || TO_CHAR(a.changed_at, 'HH24:MI:SS'));

        v_ins := v_ins + CASE WHEN a.action = 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE WHEN a.action = 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE WHEN a.action = 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enr;

    DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_ins || ' | Updates: ' || v_upd
      || ' | Deletes: ' || v_del);
  END audit_report;

END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REPORT_PKG'
ORDER BY object_type;