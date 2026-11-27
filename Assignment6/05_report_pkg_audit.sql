SELECT object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;

SELECT type, line, text
FROM user_source
WHERE name = 'REPORT_PKG'
ORDER BY type, line;


-- ============================================================================
-- File: 05_report_pkg_audit.sql
-- Phase 4: Audit Report in report_pkg
-- Author: Iribagiza Benitha Laura  ID: 29594
-- ============================================================================

-- 1. Package Specification
CREATE OR REPLACE PACKAGE report_pkg IS
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );
END report_pkg;
/

-- 2. Package Body
CREATE OR REPLACE PACKAGE BODY report_pkg IS
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    ) IS
        -- Explicit outer cursor: distinct enrollments with audit rows since p_since
        CURSOR c_enrollments IS
            SELECT DISTINCT
                   a.enrollment_id,
                   s.first_name || ' ' || s.last_name AS student_name,
                   c.course_code
            FROM enrollment_audit a
            JOIN students s ON a.student_id = s.student_id
            JOIN courses c  ON a.course_id  = c.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- Parameterized inner cursor: audit rows for one enrollment in chronological order
        CURSOR c_audit_rows(p_enrollment_id IN NUMBER) IS
            SELECT a.action,
                   a.old_status,
                   a.new_status,
                   a.old_score,
                   a.new_score,
                   a.old_grade,
                   a.new_grade,
                   a.changed_by,
                   a.changed_at
            FROM enrollment_audit a
            WHERE a.enrollment_id = p_enrollment_id
              AND a.changed_at >= p_since
            ORDER BY a.changed_at, a.audit_id;

        v_enrollment_id enrollment_audit.enrollment_id%TYPE;
        v_student_name  VARCHAR2(200);
        v_course_code   courses.course_code%TYPE;

        v_inserts PLS_INTEGER := 0;
        v_updates PLS_INTEGER := 0;
        v_deletes PLS_INTEGER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since: ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('============================================================');

        -- Outer explicit cursor lifecycle: OPEN -> FETCH -> CLOSE
        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enrollment_id, v_student_name, v_course_code;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enrollment_id || ' | ' || v_student_name || ' | ' || v_course_code);

            -- Inner parameterized cursor using cursor FOR loop
            FOR r_aud IN c_audit_rows(v_enrollment_id) LOOP
                CASE r_aud.action
                    WHEN 'I' THEN
                        v_inserts := v_inserts + 1;
                    WHEN 'U' THEN
                        v_updates := v_updates + 1;
                    WHEN 'D' THEN
                        v_deletes := v_deletes + 1;
                END CASE;

                DBMS_OUTPUT.PUT_LINE(
                    '  ' || r_aud.action ||
                    ' status ' || NVL(r_aud.old_status, 'NULL') || ' -> ' || NVL(r_aud.new_status, 'NULL') ||
                    ' score '  || NVL(TO_CHAR(r_aud.old_score), 'NULL') || ' -> ' || NVL(TO_CHAR(r_aud.new_score), 'NULL') ||
                    ' grade '  || NVL(r_aud.old_grade, 'NULL') || ' -> ' || NVL(r_aud.new_grade, 'NULL') ||
                    ' | by '   || r_aud.changed_by ||
                    ' at '     || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Inserts: ' || v_inserts || ', Updates: ' || v_updates || ', Deletes: ' || v_deletes);
        DBMS_OUTPUT.PUT_LINE('============================================================');
    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;
            RAISE;
    END audit_report;
END report_pkg;
/

SET SERVEROUTPUT ON;

-- 1. Check that REPORT_PKG spec and body are VALID
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REPORT_PKG'
ORDER BY object_type;

-- 2. Check for any compiler errors
SELECT type, line, position, text
FROM user_errors
WHERE name = 'REPORT_PKG'
ORDER BY type, line, position;

-- 3. Test audit_report with default parameter
BEGIN
    report_pkg.audit_report;
END;
/