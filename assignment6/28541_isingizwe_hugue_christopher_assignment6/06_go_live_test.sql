-- ============================================================
-- File   : 06_go_live_test.sql
-- Phase  : 5 - Go-Live test (plain SQL, no registrar_pkg)
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Needs  : 01 - 05 executed successfully
-- Note   : one transaction, no COMMIT; ends with ROLLBACK (G18).
--          Do NOT run ALTER TRIGGER here (DDL = implicit commit);
--          trigger management is in 07_trigger_management.sql.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 250
SET DEFINE OFF

ROLLBACK;   -- start from a clean transaction

DECLARE
    ------------------------------------------------------------------
    -- Result collection (used to print the "Actual result" column)
    ------------------------------------------------------------------
    TYPE t_res IS RECORD (test_id VARCHAR2(4),
                          outcome VARCHAR2(4),
                          actual  VARCHAR2(500));
    TYPE t_res_tab IS TABLE OF t_res INDEX BY PLS_INTEGER;
    g_res t_res_tab;

    -- Baseline taken before any change
    v_ts_start     TIMESTAMP := SYSTIMESTAMP;
    v_audit_start  NUMBER;
    v_snap0        VARCHAR2(200);
    v_snap1        VARCHAR2(200);
    v_bad0         NUMBER;

    -- Working variables shared by the tests
    v_id           NUMBER;
    v_g5_id        NUMBER;
    v_rows         NUMBER;
    v_n            NUMBER;
    v_bad          NUMBER;
    v_txt          VARCHAR2(300);
    v_date         DATE;
    v_status       enrollments.status%TYPE;
    v_score        enrollments.score%TYPE;
    v_grade        enrollments.grade%TYPE;
    v_g1_rows      NUMBER := 0;
    v_g7_changed   NUMBER := 0;
    v_ins          NUMBER;
    v_upd          NUMBER;
    v_del          NUMBER;
    v_pass         PLS_INTEGER := 0;

    ------------------------------------------------------------------
    -- Helpers
    ------------------------------------------------------------------
    PROCEDURE record_result(p_test IN VARCHAR2, p_ok IN BOOLEAN, p_actual IN VARCHAR2) IS
        v_i PLS_INTEGER := g_res.COUNT + 1;
    BEGIN
        g_res(v_i).test_id := p_test;
        g_res(v_i).outcome := CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END;
        g_res(v_i).actual  := SUBSTR(p_actual, 1, 500);
        DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || RPAD(g_res(v_i).outcome, 6) || p_actual);
    END record_result;

    -- Grade-mismatch query of Phase 0 (rule R5), as a count
    FUNCTION mismatch_count RETURN NUMBER IS
        v_cnt NUMBER;
    BEGIN
        SELECT COUNT(*)
        INTO   v_cnt
        FROM  (SELECT e.grade AS stored_grade,
                      CASE WHEN e.score >= 90 THEN 'A'
                           WHEN e.score >= 80 THEN 'B'
                           WHEN e.score >= 70 THEN 'C'
                           WHEN e.score >= 60 THEN 'D'
                           ELSE 'F' END AS correct_grade
               FROM   enrollments e
               WHERE  e.score IS NOT NULL)
        WHERE  stored_grade IS NULL OR stored_grade <> correct_grade;
        RETURN v_cnt;
    END mismatch_count;

    -- Fingerprint of the three tables (row counts + hash of the content)
    FUNCTION snapshot RETURN VARCHAR2 IS
        v_e NUMBER; v_eh NUMBER;
        v_s NUMBER; v_sh NUMBER;
        v_c NUMBER; v_ch NUMBER;
    BEGIN
        SELECT COUNT(*),
               NVL(SUM(ORA_HASH(enrollment_id || '|' || student_id || '|' || course_id || '|' ||
                                TO_CHAR(enrollment_date, 'YYYYMMDD') || '|' ||
                                grade || '|' || score || '|' || status)), 0)
        INTO   v_e, v_eh FROM enrollments;

        SELECT COUNT(*),
               NVL(SUM(ORA_HASH(student_id || '|' || first_name || '|' || last_name || '|' ||
                                email || '|' || status || '|' || gpa)), 0)
        INTO   v_s, v_sh FROM students;

        SELECT COUNT(*),
               NVL(SUM(ORA_HASH(course_id || '|' || course_code || '|' || max_students)), 0)
        INTO   v_c, v_ch FROM courses;

        RETURN v_e || '/' || v_eh || '/' || v_s || '/' || v_sh || '/' || v_c || '/' || v_ch;
    END snapshot;

BEGIN
    trg_support_pkg.set_maintenance_mode(FALSE);   -- known starting state

    SELECT NVL(MAX(audit_id), 0) INTO v_audit_start FROM enrollment_audit;
    v_snap0 := snapshot;
    v_bad0  := mismatch_count;

    DBMS_OUTPUT.PUT_LINE('===== GO-LIVE TEST (started ' ||
                         TO_CHAR(v_ts_start, 'YYYY-MM-DD HH24:MI:SS') || ') =====');
    DBMS_OUTPUT.PUT_LINE('Baseline: grade mismatches before the test = ' || v_bad0);
    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------');

    ------------------------------------------------------------------
    -- G1: repair of old data through the score trigger
    ------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_g1_rows := SQL%ROWCOUNT;
        v_bad     := mismatch_count;
        record_result('G1', v_bad = 0,
                      v_g1_rows || ' rows updated; grade-mismatch query now returns ' ||
                      v_bad || ' rows (was ' || v_bad0 || ')');
    EXCEPTION
        WHEN OTHERS THEN record_result('G1', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- G2: student cleaning (R1)
    ------------------------------------------------------------------
    BEGIN
        SELECT MAX(student_id) + 1 INTO v_id FROM students;
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_id, 'jane', 'DOE', 'Jane.Doe@Email.com');

        SELECT first_name || ' / ' || last_name || ' / ' || email || ' / ' || status
        INTO   v_txt
        FROM   students
        WHERE  student_id = v_id;

        record_result('G2', v_txt = 'Jane / Doe / jane.doe@email.com / Active',
                      'Stored as ' || v_txt);
    EXCEPTION
        WHEN OTHERS THEN record_result('G2', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- G3: invalid e-mail
    ------------------------------------------------------------------
    BEGIN
        SELECT MAX(student_id) + 1 INTO v_id FROM students;
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_id, 'Jane', 'Doe', 'jane.doe-at-email');
        record_result('G3', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                record_result('G3', TRUE, SQLERRM);
            ELSE
                record_result('G3', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G4: invalid status
    ------------------------------------------------------------------
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        record_result('G4', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                record_result('G4', TRUE, SQLERRM);
            ELSE
                record_result('G4', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G5: defaults of a new enrollment (R2); the id is kept for G12
    ------------------------------------------------------------------
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_g5_id FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_g5_id, 1010, 103);

        SELECT enrollment_date, status
        INTO   v_date, v_status
        FROM   enrollments 
        WHERE  enrollment_id = v_g5_id;

        record_result('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
                      'Inserted (enrollment ' || v_g5_id || ') with date ' ||
                      TO_CHAR(v_date, 'YYYY-MM-DD') || ' and status ' || v_status);
    EXCEPTION
        WHEN OTHERS THEN record_result('G5', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- G6: 500-level course with low GPA (R11)
    ------------------------------------------------------------------
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_id, 1016, 110);
        record_result('G6', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                record_result('G6', TRUE, SQLERRM);
            ELSE
                record_result('G6', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G7: status cascade (R8)
    ------------------------------------------------------------------
    DECLARE
        v_before    NUMBER;
        v_remaining NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_before
        FROM   enrollments
        WHERE  student_id = 1049 AND status = 'Active';

        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*) INTO v_remaining
        FROM   enrollments
        WHERE  student_id = 1049 AND status = 'Active';

        -- enrollments dropped by the cascade, counted from the audit trail
        SELECT COUNT(*) INTO v_g7_changed
        FROM   enrollment_audit
        WHERE  audit_id > v_audit_start
        AND    student_id = 1049
        AND    action = 'U'
        AND    old_status = 'Active'
        AND    new_status = 'Dropped';

        record_result('G7', v_before > 0 AND v_remaining = 0 AND v_g7_changed = v_before,
                      v_g7_changed || ' enrollment(s) set to Dropped (student had ' ||
                      v_before || ' Active, ' || v_remaining || ' left)');
    EXCEPTION
        WHEN OTHERS THEN record_result('G7', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- G8: inactive student cannot enroll (R3)
    ------------------------------------------------------------------
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_id, 1049, 105);
        record_result('G8', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                record_result('G8', TRUE, SQLERRM);
            ELSE
                record_result('G8', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G9: capacity equal to the Active enrollments is allowed (R9)
    ------------------------------------------------------------------
    BEGIN
        SELECT COUNT(*) INTO v_n
        FROM   enrollments
        WHERE  course_id = 115 AND status = 'Active';

        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        v_rows := SQL%ROWCOUNT;

        record_result('G9', v_rows = 1,
                      'Allowed (' || v_n || ' Active enrollments), rows updated = ' || v_rows);
    EXCEPTION
        WHEN OTHERS THEN record_result('G9', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- G10: course is full (R4); the insert must be undone
    ------------------------------------------------------------------
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_id, 1020, 115);
        record_result('G10', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                SELECT COUNT(*) INTO v_n FROM enrollments WHERE enrollment_id = v_id;
                record_result('G10', v_n = 0,
                              SQLERRM || ' | insert undone, rows found = ' || v_n);
            ELSE
                record_result('G10', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G11: capacity below the Active enrollments (R9)
    ------------------------------------------------------------------
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        record_result('G11', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                record_result('G11', TRUE, SQLERRM);
            ELSE
                record_result('G11', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G12: score rounding and derived grade (R5), on the G5 enrollment
    ------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;

        SELECT score, grade
        INTO   v_score, v_grade
        FROM   enrollments
        WHERE  enrollment_id = v_g5_id;

        record_result('G12', v_score = 87.5 AND v_grade = 'B',
                      'Stored as ' || v_score || ', grade ' || v_grade);
    EXCEPTION
        WHEN OTHERS THEN record_result('G12', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- G13: score out of range (R5)
    ------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        record_result('G13', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                record_result('G13', TRUE, SQLERRM);
            ELSE
                record_result('G13', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G14: grade changed on its own (R6)
    ------------------------------------------------------------------
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        record_result('G14', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                record_result('G14', TRUE, SQLERRM);
            ELSE
                record_result('G14', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G15: delete a course that has enrollments (R9)
    ------------------------------------------------------------------
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        record_result('G15', FALSE, 'No error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                record_result('G15', TRUE, SQLERRM);
            ELSE
                record_result('G15', FALSE, SQLERRM);
            END IF;
    END;

    ------------------------------------------------------------------
    -- G16: maintenance mode (R10); the mode is always switched off again
    ------------------------------------------------------------------
    DECLARE
        v_code PLS_INTEGER;
        v_msg  VARCHAR2(500);
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        BEGIN
            DELETE FROM enrollments WHERE enrollment_id = 75;
            v_code := 0;
            v_msg  := 'No error raised';
        EXCEPTION
            WHEN OTHERS THEN
                v_code := SQLCODE;
                v_msg  := SQLERRM;
        END;
        trg_support_pkg.set_maintenance_mode(FALSE);

        IF v_code = trg_support_pkg.c_err_maintenance_mode THEN
            record_result('G16', TRUE, v_msg);
        ELSE
            record_result('G16', FALSE, v_msg);
        END IF;
    END;

    ------------------------------------------------------------------
    -- G17: audit rows of this run, by action
    ------------------------------------------------------------------
    BEGIN
        SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
        INTO   v_ins, v_upd, v_del
        FROM   enrollment_audit
        WHERE  audit_id > v_audit_start;

        -- expected U = G1 rows + cascaded rows (G7) + the G12 update
        record_result('G17',
                      v_ins = 1 AND v_del = 0 AND
                      v_upd = v_g1_rows + v_g7_changed + 1,
                      'I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
    EXCEPTION
        WHEN OTHERS THEN record_result('G17', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- Audit report of this run (before the ROLLBACK)
    ------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------');
    BEGIN
        report_pkg.audit_report(v_ts_start);
    EXCEPTION
        WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('audit_report failed: ' || SQLERRM);
    END;
    DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------');

    ------------------------------------------------------------------
    -- ROLLBACK, then G18: prove the original state is back
    ------------------------------------------------------------------
    ROLLBACK;
    trg_support_pkg.set_maintenance_mode(FALSE);

    DECLARE
        v_enr   NUMBER;
        v_stu   NUMBER;
        v_seats NUMBER;
        v_aud   NUMBER;
    BEGIN
        v_snap1 := snapshot;
        SELECT COUNT(*) INTO v_enr FROM enrollments;
        SELECT COUNT(*) INTO v_stu FROM students;
        SELECT max_students INTO v_seats FROM courses WHERE course_id = 115;
        SELECT COUNT(*) INTO v_aud FROM enrollment_audit WHERE audit_id > v_audit_start;

        record_result('G18', v_snap1 = v_snap0 AND v_aud = 0,
                      v_enr || ' enrollments, ' || v_stu || ' students, course 115 back to ' ||
                      v_seats || ' seats, ' || v_aud || ' audit rows from this run; ' ||
                      'table fingerprint ' ||
                      CASE WHEN v_snap1 = v_snap0 THEN 'identical to the start'
                           ELSE 'DIFFERENT from the start' END);
    EXCEPTION
        WHEN OTHERS THEN record_result('G18', FALSE, SQLERRM);
    END;

    ------------------------------------------------------------------
    -- Summary = the "Actual result" column of the report
    ------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('===== SUMMARY =====');
    FOR i IN 1 .. g_res.COUNT LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(g_res(i).test_id, 5) || RPAD(g_res(i).outcome, 6) ||
                             g_res(i).actual);
        IF g_res(i).outcome = 'PASS' THEN
            v_pass := v_pass + 1;
        END IF;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Passed ' || v_pass || ' of ' || g_res.COUNT || ' tests');
END;
/

-- ------------------------------------------------------------
-- G18 proof with plain SQL (after the ROLLBACK)
-- ------------------------------------------------------------
SELECT (SELECT COUNT(*) FROM enrollments)                          AS enrollments,
       (SELECT COUNT(*) FROM students)                             AS students,
       (SELECT max_students FROM courses WHERE course_id = 115)    AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit)                     AS audit_rows_total
FROM   dual;

SELECT COUNT(*) AS jane_doe_rows_left
FROM   students
WHERE  email = 'jane.doe@email.com';



