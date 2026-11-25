-- ===========================================
-- Assignment 6 - Phase 4: report_pkg.audit_report
-- ===========================================

CREATE OR REPLACE PACKAGE report_pkg IS
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        CURSOR c_enrollments IS
            SELECT DISTINCT a.enrollment_id, s.first_name || ' ' || s.last_name AS student_name,
                   c.course_code
              FROM enrollment_audit a
              JOIN enrollments e ON e.enrollment_id = a.enrollment_id
              JOIN students s   ON s.student_id = e.student_id
              JOIN courses c    ON c.course_id = e.course_id
             WHERE a.changed_at >= p_since
             ORDER BY a.enrollment_id;

        CURSOR c_audit(p_enrollment_id NUMBER) IS
            SELECT action, old_score, new_score, old_grade, new_grade,
                   changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY changed_at, audit_id;

        v_ins NUMBER := 0;
        v_upd NUMBER := 0;
        v_del NUMBER := 0;
    BEGIN
        FOR r_e IN c_enrollments LOOP
            DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_e.enrollment_id || ' | ' ||
                                 r_e.student_name || ' | ' || r_e.course_code);
            FOR r_a IN c_audit(r_e.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || r_a.action ||
                    ' | score ' || NVL(TO_CHAR(r_a.old_score),'NULL') || ' -> ' ||
                    NVL(TO_CHAR(r_a.new_score),'NULL') ||
                    ' | grade ' || NVL(r_a.old_grade,'-') || ' -> ' ||
                    NVL(r_a.new_grade,'-') ||
                    ' | by ' || r_a.changed_by ||
                    ' at ' || TO_CHAR(r_a.changed_at,'HH24:MI:SS'));
                CASE r_a.action
                    WHEN 'I' THEN v_ins := v_ins + 1;
                    WHEN 'U' THEN v_upd := v_upd + 1;
                    WHEN 'D' THEN v_del := v_del + 1;
                END CASE;
            END LOOP;
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('Inserts=' || v_ins || ' Updates=' || v_upd || ' Deletes=' || v_del);
    END audit_report;

END report_pkg;
/