-- ============================================================================
-- Script : 05_report_pkg_audit.sql
-- Purpose: Phase 4 - Re-create report_pkg from Assignment 5 with the new
--          audit_report procedure (explicit outer cursor + parameterized inner
--          cursor FOR loop + CASE action counters).
-- Author : Ineza Ange Promise | ID: 29803
-- ============================================================================

SET DEFINE OFF;

CREATE OR REPLACE PACKAGE report_pkg AS

    -- Assignment 5 procedures/functions (preserved)
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_student(p_student_id IN students.student_id%TYPE) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN students.student_id%TYPE);
    PROCEDURE course_report(p_dept_id IN departments.dept_id%TYPE DEFAULT NULL);

    -- Assignment 6 Phase 4 addition: Audit Trail Report
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id IN students.student_id%TYPE) RETURN NUMBER IS
        v_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_credits
          FROM enrollments e
          JOIN courses c ON e.course_id = c.course_id
         WHERE e.student_id = p_student_id
           AND e.status = 'Active';

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN students.student_id%TYPE) IS
        v_student_name VARCHAR2(120);
        v_gpa          students.gpa%TYPE;
        v_total_cred   NUMBER := 0;
    BEGIN
        SELECT first_name || ' ' || last_name, gpa
          INTO v_student_name, v_gpa
          FROM students
         WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('=== Transcript: ' || v_student_name || ' (ID: ' || p_student_id || ') ===');

        FOR r IN (
            SELECT c.course_code, c.course_name, c.credits, e.status, e.score, e.grade
              FROM enrollments e
              JOIN courses c ON e.course_id = c.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(r.course_code, 8) || ' | ' || RPAD(r.course_name, 30) || ' | ' ||
                'Credits: ' || r.credits || ' | Status: ' || r.status ||
                ' | Score: ' || NVL(TO_CHAR(r.score), 'N/A') ||
                ' | Grade: ' || NVL(r.grade, 'N/A')
            );
            IF r.status = 'Active' THEN
                v_total_cred := v_total_cred + r.credits;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE(
            'Active Credits: ' || v_total_cred ||
            ' | GPA: ' || NVL(TO_CHAR(v_gpa, '0.00'), 'N/A') ||
            ' | Tuition: ' || tuition_for_credits(v_total_cred)
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student ID ' || p_student_id || ' not found.');
    END student_transcript;

    PROCEDURE course_report(p_dept_id IN departments.dept_id%TYPE DEFAULT NULL) IS
        v_active_cnt PLS_INTEGER;
        v_a PLS_INTEGER;
        v_b PLS_INTEGER;
        v_c PLS_INTEGER;
        v_d PLS_INTEGER;
        v_f PLS_INTEGER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Course Enrollment and Grade Report ===');
        FOR r IN (
            SELECT course_id, course_code, course_name, max_students
              FROM courses
             WHERE p_dept_id IS NULL OR dept_id = p_dept_id
             ORDER BY course_code
        ) LOOP
            SELECT COUNT(CASE WHEN status = 'Active' THEN 1 END),
                   COUNT(CASE WHEN grade = 'A' THEN 1 END),
                   COUNT(CASE WHEN grade = 'B' THEN 1 END),
                   COUNT(CASE WHEN grade = 'C' THEN 1 END),
                   COUNT(CASE WHEN grade = 'D' THEN 1 END),
                   COUNT(CASE WHEN grade = 'F' THEN 1 END)
              INTO v_active_cnt, v_a, v_b, v_c, v_d, v_f
              FROM enrollments
             WHERE course_id = r.course_id;

            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' (' || r.course_name || ') - Seats Left: ' ||
                (r.max_students - v_active_cnt) || '/' || r.max_students ||
                ' | Grades [A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
                ' D:' || v_d || ' F:' || v_f || ']'
            );
        END LOOP;
    END course_report;

    -- ========================================================================
    -- Phase 4: Audit Report Procedure
    -- ========================================================================
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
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

        CURSOR c_audit_lines(p_enrollment_id enrollment_audit.enrollment_id%TYPE) IS
            SELECT action,
                   old_status,
                   new_status,
                   old_score,
                   new_score,
                   old_grade,
                   new_grade,
                   changed_by,
                   changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY audit_id;

        v_rec         c_enrollments%ROWTYPE;
        v_insert_cnt  PLS_INTEGER := 0;
        v_update_cnt  PLS_INTEGER := 0;
        v_delete_cnt  PLS_INTEGER := 0;
        v_detail      VARCHAR2(300);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('============================================================');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_rec;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_rec.enrollment_id || ' | ' ||
                v_rec.student_name || ' | ' || v_rec.course_code
            );

            FOR line IN c_audit_lines(v_rec.enrollment_id) LOOP
                CASE line.action
                    WHEN 'I' THEN v_insert_cnt := v_insert_cnt + 1;
                    WHEN 'U' THEN v_update_cnt := v_update_cnt + 1;
                    WHEN 'D' THEN v_delete_cnt := v_delete_cnt + 1;
                END CASE;

                v_detail := '  ' || line.action;

                IF NVL(line.old_status, '-') <> NVL(line.new_status, '-') THEN
                    v_detail := v_detail || ' status ' || NVL(line.old_status, 'NULL') ||
                                ' -> ' || NVL(line.new_status, 'NULL');
                END IF;

                IF line.old_score IS NOT NULL OR line.new_score IS NOT NULL THEN
                    v_detail := v_detail || ' score ' || NVL(TO_CHAR(line.old_score), 'NULL') ||
                                ' -> ' || NVL(TO_CHAR(line.new_score), 'NULL');
                END IF;

                IF line.old_grade IS NOT NULL OR line.new_grade IS NOT NULL THEN
                    v_detail := v_detail || ' grade ' || NVL(line.old_grade, 'NULL') ||
                                ' -> ' || NVL(line.new_grade, 'NULL');
                END IF;

                DBMS_OUTPUT.PUT_LINE(
                    v_detail || ' | by ' || line.changed_by ||
                    ' at ' || TO_CHAR(line.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Totals reported -> Inserts: ' || v_insert_cnt ||
            ', Updates: ' || v_update_cnt ||
            ', Deletes: ' || v_delete_cnt
        );
        DBMS_OUTPUT.PUT_LINE('============================================================');
    END audit_report;

END report_pkg;
/