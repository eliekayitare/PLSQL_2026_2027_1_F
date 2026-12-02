-- ===========================================
-- PACKAGE : report_pkg (specification and body)
-- Purpose : Registrar reports from Assignment 5, plus the new
--           audit_report procedure (Phase 4)
-- Phase   : Assignment 6 - Phase 4
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================

CREATE OR REPLACE PACKAGE report_pkg IS
    -- >>> keep your Assignment 5 procedure/function declarations here <<<

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- >>> keep your Assignment 5 procedure/function bodies here <<<

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- Outer cursor: one row per enrollment with audit rows since p_since.
        -- Student and course come from the audit rows, so deleted
        -- enrollments are still reported.
        CURSOR c_enrollments IS
            SELECT DISTINCT a.enrollment_id,
                   s.first_name || ' ' || s.last_name AS student_name,
                   c.course_code
              FROM enrollment_audit a
              JOIN students s ON s.student_id = a.student_id
              JOIN courses  c ON c.course_id  = a.course_id
             WHERE a.changed_at >= p_since
             ORDER BY a.enrollment_id;

        -- Inner cursor with a parameter: the audit rows in the order they happened
        CURSOR c_audit(p_enrollment_id enrollment_audit.enrollment_id%TYPE) IS
            SELECT action, old_score, new_score, old_grade, new_grade,
                   changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY changed_at, audit_id;

        r_e     c_enrollments%ROWTYPE;
        v_ins   PLS_INTEGER := 0;
        v_upd   PLS_INTEGER := 0;
        v_del   PLS_INTEGER := 0;
    BEGIN
        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO r_e;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_e.enrollment_id || ' | ' ||
                                 r_e.student_name || ' | ' || r_e.course_code);

            FOR r_a IN c_audit(r_e.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE('  ' || r_a.action ||
                    ' | score ' || NVL(TO_CHAR(r_a.old_score, 'FM990.0'), 'NULL') ||
                    ' -> '      || NVL(TO_CHAR(r_a.new_score, 'FM990.0'), 'NULL') ||
                    ' | grade ' || NVL(r_a.old_grade, '-') ||
                    ' -> '      || NVL(r_a.new_grade, '-') ||
                    ' | by '    || r_a.changed_by ||
                    ' at '      || TO_CHAR(r_a.changed_at, 'HH24:MI:SS'));

                CASE r_a.action
                    WHEN 'I' THEN v_ins := v_ins + 1;
                    WHEN 'U' THEN v_upd := v_upd + 1;
                    WHEN 'D' THEN v_del := v_del + 1;
                    ELSE NULL;
                END CASE;
            END LOOP;
        END LOOP;

        IF c_enrollments%ROWCOUNT = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No audit rows since ' ||
                                 TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
        END IF;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('Inserts=' || v_ins || ' Updates=' || v_upd ||
                             ' Deletes=' || v_del);
    END audit_report;

END report_pkg;
/