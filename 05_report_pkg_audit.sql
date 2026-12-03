-- ============================================================================
-- File: 05_report_pkg_audit.sql
-- Phase 4: Audit Report Procedure added to report_pkg
--Names: Manirarora Remy 
-- ID:28949
-- ============================================================================

CREATE OR REPLACE PACKAGE report_pkg AS
    -- [KEEP YOUR EXISTING ASSIGNMENT 5 DECLARATIONS HERE]

    -- New Phase 4 Procedure
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
    -- [KEEP YOUR EXISTING ASSIGNMENT 5 IMPLEMENTATIONS HERE]

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- Explicit outer cursor for distinct enrollments modified since p_since
        CURSOR c_enrollments IS
            SELECT DISTINCT 
                a.enrollment_id,
                NVL(s.first_name || ' ' || s.last_name, 'Student #' || a.student_id) AS student_name,
                NVL(c.course_code, 'Course #' || a.course_id) AS course_code
              FROM enrollment_audit a
              LEFT JOIN students s ON a.student_id = s.student_id
              LEFT JOIN courses c ON a.course_id = c.course_id
             WHERE a.changed_at >= p_since
             ORDER BY a.enrollment_id;

        -- Parameterized inner cursor for chronological changes per enrollment
        CURSOR c_changes(p_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY audit_id ASC;

        v_enr_rec     c_enrollments%ROWTYPE;
        v_ins_count   PLS_INTEGER := 0;
        v_upd_count   PLS_INTEGER := 0;
        v_del_count   PLS_INTEGER := 0;
        v_detail_line VARCHAR2(500);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('==========================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since: ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('==========================================================');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr_rec;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr_rec.enrollment_id || ' | ' ||
                v_enr_rec.student_name || ' | ' || v_enr_rec.course_code
            );

            FOR r_chg IN c_changes(v_enr_rec.enrollment_id) LOOP
                CASE r_chg.action
                    WHEN 'I' THEN v_ins_count := v_ins_count + 1;
                    WHEN 'U' THEN v_upd_count := v_upd_count + 1;
                    WHEN 'D' THEN v_del_count := v_del_count + 1;
                END CASE;

                v_detail_line := '  ' || r_chg.action || ' | ';

                IF r_chg.action = 'I' THEN
                    v_detail_line := v_detail_line || 'status -> ' || NVL(r_chg.new_status, 'NULL') ||
                                     ' | score -> ' || NVL(TO_CHAR(r_chg.new_score), 'NULL') ||
                                     ' | grade -> ' || NVL(r_chg.new_grade, 'NULL');
                ELSIF r_chg.action = 'D' THEN
                    v_detail_line := v_detail_line || 'status ' || NVL(r_chg.old_status, 'NULL') || ' -> DELETED';
                ELSE
                    IF NVL(r_chg.old_status, '-') != NVL(r_chg.new_status, '-') THEN
                        v_detail_line := v_detail_line || 'status ' || NVL(r_chg.old_status, 'NULL') || ' -> ' || NVL(r_chg.new_status, 'NULL') || ' | ';
                    END IF;
                    v_detail_line := v_detail_line || 'score ' || NVL(TO_CHAR(r_chg.old_score), 'NULL') || ' -> ' || NVL(TO_CHAR(r_chg.new_score), 'NULL') ||
                                     ' | grade ' || NVL(r_chg.old_grade, 'NULL') || ' -> ' || NVL(r_chg.new_grade, 'NULL');
                END IF;

                v_detail_line := v_detail_line || ' | by ' || r_chg.changed_by || ' at ' || TO_CHAR(r_chg.changed_at, 'HH24:MI:SS');
                DBMS_OUTPUT.PUT_LINE(v_detail_line);
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Summary -> Inserts: ' || v_ins_count || ' | Updates: ' || v_upd_count || ' | Deletes: ' || v_del_count);
        DBMS_OUTPUT.PUT_LINE('==========================================================');
    END audit_report;
END report_pkg;
/



SET SERVEROUTPUT ON;
UPDATE enrollments SET score = 88 WHERE enrollment_id = 1;
EXEC report_pkg.audit_report;
ROLLBACK;

