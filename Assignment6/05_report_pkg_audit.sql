-- =====================================================================
-- Assignment 6 - Phase 4 : audit report in report_pkg
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- =====================================================================
SET SERVEROUTPUT ON;

-- The A5 report_pkg is re-created here with the new public procedure
-- added, so the scripts compile on a fresh lab database.
CREATE OR REPLACE PACKAGE report_pkg AS
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- Explicit outer cursor : distinct enrollments with audit rows since p_since.
    CURSOR c_enrollments IS
      SELECT DISTINCT a.enrollment_id
      FROM   enrollment_audit a
      WHERE  a.changed_at >= p_since
      ORDER  BY a.enrollment_id;

    -- Parameterised inner cursor : audit rows of one enrollment.
    CURSOR c_changes(p_enrollment_id IN NUMBER) IS
      SELECT a.action, a.old_score, a.new_score,
             a.old_grade, a.new_grade, a.changed_by, a.changed_at
      FROM   enrollment_audit a
      WHERE  a.enrollment_id = p_enrollment_id
      AND    a.changed_at >= p_since
      ORDER  BY a.changed_at, a.audit_id;

    v_enrollment_id NUMBER;
    v_student_name  VARCHAR2(100);
    v_course_code   VARCHAR2(10);
    v_inserts       NUMBER := 0;
    v_updates       NUMBER := 0;
    v_deletes       NUMBER := 0;

    FUNCTION fmt(p_num IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
      IF p_num IS NULL THEN
        RETURN 'NULL';
      END IF;
      RETURN TO_CHAR(p_num);
    END fmt;

  BEGIN
    OPEN c_enrollments;
    LOOP
      FETCH c_enrollments INTO v_enrollment_id;
      EXIT WHEN c_enrollments%NOTFOUND;

      BEGIN
        SELECT s.first_name || ' ' || s.last_name, c.course_code
        INTO   v_student_name, v_course_code
        FROM   enrollments e
        JOIN   students s ON s.student_id = e.student_id
        JOIN   courses c   ON c.course_id  = e.course_id
        WHERE  e.enrollment_id = v_enrollment_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          v_student_name := 'UNKNOWN';
          v_course_code  := 'UNKNOWN';
      END;

      DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enrollment_id || ' | ' ||
                           v_student_name || ' | ' || v_course_code);

      FOR r IN c_changes(v_enrollment_id) LOOP
        CASE r.action
          WHEN 'I' THEN v_inserts := v_inserts + 1;
          WHEN 'U' THEN v_updates := v_updates + 1;
          WHEN 'D' THEN v_deletes := v_deletes + 1;
          ELSE NULL;
        END CASE;

        DBMS_OUTPUT.PUT_LINE(
          r.action || ' | score ' || fmt(r.old_score) || ' -> ' || fmt(r.new_score) ||
          ' | grade ' || NVL(r.old_grade, 'NULL') || ' -> ' || NVL(r.new_grade, 'NULL') ||
          ' | by ' || r.changed_by || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS'));
      END LOOP;
    END LOOP;
    CLOSE c_enrollments;

    DBMS_OUTPUT.PUT_LINE('Totals: inserts=' || v_inserts ||
                         ', updates=' || v_updates ||
                         ', deletes=' || v_deletes);
  END audit_report;

END report_pkg;
/
