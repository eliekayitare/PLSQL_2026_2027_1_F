SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 4: Audit Report in report_pkg
-- ============================================================================

CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_student(p_student_id IN students.student_id%TYPE) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN students.student_id%TYPE);

    PROCEDURE course_report(p_course_id IN courses.course_id%TYPE);

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_credits IS NULL OR p_credits <= 0 THEN
            RETURN 0;
        END IF;
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_cr;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id IN students.student_id%TYPE) RETURN NUMBER IS
        v_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_credits
          FROM enrollments e
          JOIN courses c
            ON c.course_id = e.course_id
         WHERE e.student_id = p_student_id
           AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN students.student_id%TYPE) IS
        v_name VARCHAR2(200);
        v_gpa  students.gpa%TYPE;
        v_cnt  PLS_INTEGER := 0;
    BEGIN
        v_name := reg_util_pkg.student_name(p_student_id);

        SELECT gpa
          INTO v_gpa
          FROM students
         WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('=== Transcript: ' || v_name || ' (ID ' || p_student_id || ') | GPA: ' || NVL(TO_CHAR(v_gpa, '0.00'), 'N/A') || ' ===');

        FOR rec IN (
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.status,
                   e.score,
                   e.grade
              FROM enrollments e
              JOIN courses c
                ON c.course_id = e.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code
        ) LOOP
            v_cnt := v_cnt + 1;
            DBMS_OUTPUT.PUT_LINE(
                '  ' || rec.course_code || ' - ' || rec.course_name ||
                ' (' || rec.credits || ' cr) | Status: ' || rec.status ||
                ' | Score: ' || NVL(TO_CHAR(rec.score), '-') ||
                ' | Grade: ' || NVL(rec.grade, '-')
            );
        END LOOP;

        IF v_cnt = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No enrollments found.');
        END IF;
    END student_transcript;

    PROCEDURE course_report(p_course_id IN courses.course_id%TYPE) IS
        v_code VARCHAR2(30);
        v_name VARCHAR2(150);
        v_max  courses.max_students%TYPE;
        v_left NUMBER;
    BEGIN
        SELECT course_code, course_name, max_students
          INTO v_code, v_name, v_max
          FROM courses
         WHERE course_id = p_course_id;

        v_left := reg_util_pkg.seats_left(p_course_id);

        DBMS_OUTPUT.PUT_LINE('=== Course Report: ' || v_code || ' - ' || v_name || ' ===');
        DBMS_OUTPUT.PUT_LINE('Max Seats: ' || v_max || ' | Open Seats: ' || v_left);

        FOR rec IN (
            SELECT s.student_id,
                   e.status,
                   e.score,
                   e.grade
              FROM enrollments e
              JOIN students s
                ON s.student_id = e.student_id
             WHERE e.course_id = p_course_id
             ORDER BY s.student_id
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                '  Student ' || rec.student_id || ' (' || reg_util_pkg.student_name(rec.student_id) || ')' ||
                ' | Status: ' || rec.status ||
                ' | Score: ' || NVL(TO_CHAR(rec.score), '-') ||
                ' | Grade: ' || NVL(rec.grade, '-')
            );
        END LOOP;
    END course_report;

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        CURSOR c_enrollments IS
            SELECT DISTINCT a.enrollment_id,
                   a.student_id,
                   c.course_code
              FROM enrollment_audit a
              LEFT JOIN courses c
                ON c.course_id = a.course_id
             WHERE a.changed_at >= p_since
             ORDER BY a.enrollment_id;

        CURSOR c_changes(p_enrollment_id NUMBER) IS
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
             ORDER BY changed_at, audit_id;

        v_enr_rec     c_enrollments%ROWTYPE;
        v_ins_cnt     PLS_INTEGER := 0;
        v_upd_cnt     PLS_INTEGER := 0;
        v_del_cnt     PLS_INTEGER := 0;
        v_any_rows    BOOLEAN := FALSE;
        v_stu_label   VARCHAR2(200);
        v_detail_line VARCHAR2(500);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Enrollment Audit Report (Since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr_rec;
            EXIT WHEN c_enrollments%NOTFOUND;

            v_any_rows := TRUE;

            BEGIN
                v_stu_label := reg_util_pkg.student_name(v_enr_rec.student_id);
            EXCEPTION
                WHEN OTHERS THEN
                    v_stu_label := 'Student ' || v_enr_rec.student_id;
            END;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr_rec.enrollment_id || ' | ' ||
                v_stu_label || ' | ' || NVL(v_enr_rec.course_code, 'N/A')
            );

            FOR chg IN c_changes(v_enr_rec.enrollment_id) LOOP
                CASE chg.action
                    WHEN 'I' THEN v_ins_cnt := v_ins_cnt + 1;
                    WHEN 'U' THEN v_upd_cnt := v_upd_cnt + 1;
                    WHEN 'D' THEN v_del_cnt := v_del_cnt + 1;
                    ELSE NULL;
                END CASE;

                v_detail_line := '  ' || chg.action;

                IF chg.old_status IS NOT NULL OR chg.new_status IS NOT NULL THEN
                    v_detail_line := v_detail_line ||
                        ' status ' || NVL(chg.old_status, 'NULL') || ' -> ' || NVL(chg.new_status, 'NULL');
                END IF;

                IF chg.old_score IS NOT NULL OR chg.new_score IS NOT NULL THEN
                    v_detail_line := v_detail_line ||
                        ' score ' || NVL(TO_CHAR(chg.old_score), 'NULL') || ' -> ' || NVL(TO_CHAR(chg.new_score), 'NULL');
                END IF;

                IF chg.old_grade IS NOT NULL OR chg.new_grade IS NOT NULL THEN
                    v_detail_line := v_detail_line ||
                        ' grade ' || NVL(chg.old_grade, 'NULL') || ' -> ' || NVL(chg.new_grade, 'NULL');
                END IF;

                v_detail_line := v_detail_line ||
                    ' | by ' || chg.changed_by ||
                    ' at ' || TO_CHAR(chg.changed_at, 'HH24:MI:SS');

                DBMS_OUTPUT.PUT_LINE(v_detail_line);
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        IF NOT v_any_rows THEN
            DBMS_OUTPUT.PUT_LINE('No audit activity found since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || '.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('Summary -> Inserts: ' || v_ins_cnt || ', Updates: ' || v_upd_cnt || ', Deletes: ' || v_del_cnt);
    END audit_report;
END report_pkg;
/

BEGIN
    UPDATE enrollments
       SET score = score
     WHERE enrollment_id = 16;

    report_pkg.audit_report(TRUNC(SYSTIMESTAMP));
    ROLLBACK;
END;
/