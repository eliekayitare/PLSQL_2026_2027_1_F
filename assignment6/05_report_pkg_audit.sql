-- ============================================================
-- Assignment 6 | Phase 4 : report_pkg.audit_report
-- Author  :Uwera  Justine | ID:288866
-- IMPORTANT: this script re-creates report_pkg. Paste your Assignment 5
-- procedures into the two marked places (specification AND body) so that
-- nothing from Assignment 5 is lost.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
 
CREATE OR REPLACE PACKAGE report_pkg AS
  -- >>> PASTE your Assignment 5 report_pkg SPECIFICATION items here <<<
 
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
 
CREATE OR REPLACE PACKAGE BODY report_pkg AS
  -- >>> PASTE your Assignment 5 report_pkg BODY items here <<<
 
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    -- outer cursor: one row per enrollment that has audit rows since p_since
    CURSOR c_enr IS
      SELECT a.enrollment_id,
             MIN(s.first_name || ' ' || s.last_name) AS student_name,
             MIN(c.course_code)                      AS course_code
      FROM   enrollment_audit a
      LEFT JOIN students s ON s.student_id = a.student_id
      LEFT JOIN courses  c ON c.course_id  = a.course_id
      WHERE  a.changed_at >= p_since
      GROUP BY a.enrollment_id
      ORDER BY a.enrollment_id;
 
    -- inner cursor with a parameter: the changes of one enrollment, in order
    CURSOR c_aud (p_enrollment_id NUMBER) IS
      SELECT audit_id, action, old_score, new_score, old_grade, new_grade, changed_by, changed_at
      FROM   enrollment_audit
      WHERE  enrollment_id = p_enrollment_id
      AND    changed_at   >= p_since
      ORDER BY changed_at, audit_id;
 
    r_enr    c_enr%ROWTYPE;
    v_ins    PLS_INTEGER := 0;
    v_upd    PLS_INTEGER := 0;
    v_del    PLS_INTEGER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('AUDIT REPORT since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------');
 
    OPEN c_enr;
    LOOP
      FETCH c_enr INTO r_enr;
      EXIT WHEN c_enr%NOTFOUND;
 
      DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_enr.enrollment_id || ' | '
                           || NVL(r_enr.student_name, '?') || ' | ' || NVL(r_enr.course_code, '?'));
 
      FOR r_aud IN c_aud(r_enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || r_aud.action
          || ' | score ' || NVL(TO_CHAR(r_aud.old_score), '-') || ' -> ' || NVL(TO_CHAR(r_aud.new_score), '-')
          || ' | grade ' || NVL(r_aud.old_grade, '-')          || ' -> ' || NVL(r_aud.new_grade, '-')
          || ' | by ' || r_aud.changed_by
          || ' at ' || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS'));
 
        v_ins := v_ins + CASE WHEN r_aud.action = 'I' THEN 1 ELSE 0 END;
        v_upd := v_upd + CASE WHEN r_aud.action = 'U' THEN 1 ELSE 0 END;
        v_del := v_del + CASE WHEN r_aud.action = 'D' THEN 1 ELSE 0 END;
      END LOOP;
    END LOOP;
    CLOSE c_enr;
 
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_ins || ' | Updates: ' || v_upd || ' | Deletes: ' || v_del);
  END audit_report;
END report_pkg;
/
SHOW ERRORS
