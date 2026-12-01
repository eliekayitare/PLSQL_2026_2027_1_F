-- ===========================================
-- PACKAGE : report_pkg (Assignment 5 + audit_report)
-- Purpose : tuition (R10), transcript, course report and audit report
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report, audit_report
-- Author  : Inema Laure | ID: 28954
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg AS
  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

 
  FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

 
  FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status = reg_constants_pkg.c_enrollment_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_credits NUMBER := 0;
    v_gpa     students.gpa%TYPE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));
    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
              FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || RPAD(r.course_name, 30) ||
        LPAD(r.credits, 3) || '  ' ||
        RPAD(NVL(TO_CHAR(r.score, 'TM'), 'Not graded'), 12) ||
        NVL(reg_util_pkg.letter_grade(r.score), '-'));
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;
    SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'n/a') ||
                         ' | Credits: ' || v_credits ||
                         ' | Tuition: ' || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  EXCEPTION
    WHEN NO_DATA_FOUND THEN DBMS_OUTPUT.PUT_LINE('Student not found: ' || p_student_id);
  END student_transcript;

 
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT c.course_id, c.course_code, c.course_name
      FROM   courses c
      WHERE  p_department IS NULL OR UPPER(c.department) = UPPER(p_department)
      ORDER  BY c.course_code;
    CURSOR c_enr(p_cid NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_cid;

    v_course c_courses%ROWTYPE;
    v_a PLS_INTEGER; v_b PLS_INTEGER; v_c PLS_INTEGER;
    v_d PLS_INTEGER; v_f PLS_INTEGER; v_u PLS_INTEGER;
  BEGIN
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course;
      EXIT WHEN c_courses%NOTFOUND;
      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;
      FOR e IN c_enr(v_course.course_id) LOOP
        CASE reg_util_pkg.letter_grade(e.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE v_u := v_u + 1;
        END CASE;
      END LOOP;
      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8) || RPAD(v_course.course_name, 28) ||
        'Seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a') ||
        ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d ||
        ' F=' || v_f || ' Ungraded=' || v_u);
    END LOOP;
    CLOSE c_courses;
  END course_report;


  
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    CURSOR c_enr IS
      SELECT a.enrollment_id,
             MAX(a.student_id)  AS student_id,
             MAX(c.course_code) AS course_code
      FROM   enrollment_audit a
      LEFT JOIN courses c ON c.course_id = a.course_id
      WHERE  a.changed_at >= p_since
      GROUP  BY a.enrollment_id
      ORDER  BY a.enrollment_id;

    CURSOR c_aud(p_enrollment_id NUMBER) IS
      SELECT audit_id, action, old_status, new_status, old_score, new_score,
             old_grade, new_grade, changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at >= p_since
      ORDER  BY changed_at, audit_id;

    v_enr c_enr%ROWTYPE;
    v_i   PLS_INTEGER := 0;
    v_u   PLS_INTEGER := 0;
    v_d   PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Audit report since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
    OPEN c_enr;
    LOOP
      FETCH c_enr INTO v_enr;
      EXIT WHEN c_enr%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id || ' | ' ||
        reg_util_pkg.student_name(v_enr.student_id) || ' | ' || NVL(v_enr.course_code, '?'));
      FOR a IN c_aud(v_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || a.action ||
          ' | score ' || NVL(TO_CHAR(a.old_score, 'TM'), '-') || ' -> ' || NVL(TO_CHAR(a.new_score, 'TM'), '-') ||
          ' | grade ' || NVL(a.old_grade, '-') || ' -> ' || NVL(a.new_grade, '-') ||
          ' | status ' || NVL(a.old_status, '-') || ' -> ' || NVL(a.new_status, '-') ||
          ' | by ' || a.changed_by || ' at ' || TO_CHAR(a.changed_at, 'HH24:MI:SS'));
        CASE a.action
          WHEN 'I' THEN v_i := v_i + 1;
          WHEN 'U' THEN v_u := v_u + 1;
          WHEN 'D' THEN v_d := v_d + 1;
        END CASE;
      END LOOP;
    END LOOP;
    CLOSE c_enr;
    DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_i || ' | Updates: ' || v_u || ' | Deletes: ' || v_d);
  END audit_report;

END report_pkg;
/
SHOW ERRORS

SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC report_pkg.audit_report
