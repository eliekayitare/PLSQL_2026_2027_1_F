-- ============================================================================
-- SCRIPT  : 05_report_pkg_audit.sql
-- PURPOSE : Phase 4 - Extend report_pkg with audit_report Procedure
--           (Explicit Outer Cursor + Parameterized Inner Cursor FOR Loop)
-- MODULE  : Registrar Module 2.0 - Triggers
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
-- ============================================================================
-- PACKAGE : report_pkg
-- Purpose : Computes student tuition (SQL-callable) and generates formatted
--           student transcripts, department course reports, and enrollment
--           audit reports (Rules R3, R6, R7, R9, R10).
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PACKAGE report_pkg IS

    -- Pure function: applies tuition rate constant to a credit count
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    -- Pure function: calculates Active enrollment tuition for a student
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    -- Prints full course transcript, GPA, credits, and formatted RWF tuition
    PROCEDURE student_transcript(p_student_id IN NUMBER);

    -- Prints course capacity and grade breakdown for one or all departments
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

    -- Prints chronological enrollment audit trail since p_since (Phase 4)
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- ========================================================================
    -- PUBLIC FUNCTION: tuition_for_credits
    -- ========================================================================
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ========================================================================
    -- PUBLIC FUNCTION: tuition_for_student
    -- ========================================================================
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- ========================================================================
    -- PUBLIC PROCEDURE: student_transcript
    -- ========================================================================
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_stu_name       VARCHAR2(120);
        v_gpa            students.gpa%TYPE;
        v_status         students.status%TYPE;
        v_active_credits NUMBER := 0;
        v_course_count   NUMBER := 0;
        v_score_text     VARCHAR2(20);
        v_grade_text     VARCHAR2(5);

        CURSOR c_transcript IS
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.status AS enr_status,
                   e.score
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;
    BEGIN
        SELECT reg_util_pkg.student_name(student_id), gpa, status
        INTO v_stu_name, v_gpa, v_status
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('ACADEMIC TRANSCRIPT: ' || v_stu_name || ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('Status: ' || v_status || ' | Cumulative GPA: ' || TO_CHAR(NVL(v_gpa, 0), 'FM0.00'));
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(RPAD('CODE', 9) || RPAD('COURSE TITLE', 32) || RPAD('CR', 4) || RPAD('SCORE', 13) || 'GRADE');
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');

        FOR rec IN c_transcript LOOP
            v_course_count := v_course_count + 1;

            IF rec.enr_status = reg_constants_pkg.c_status_active THEN
                v_active_credits := v_active_credits + NVL(rec.credits, 0);
            END IF;

            IF rec.score IS NULL THEN
                v_score_text := 'Not graded';
                v_grade_text := '-';
            ELSE
                v_score_text := TO_CHAR(rec.score, 'FM990.0');
                v_grade_text := NVL(reg_util_pkg.letter_grade(rec.score), '-');
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(rec.course_code, 9) ||
                RPAD(SUBSTR(rec.course_name, 1, 30), 32) ||
                RPAD(rec.credits, 4) ||
                RPAD(v_score_text, 13) ||
                v_grade_text
            );
        END LOOP;

        IF v_course_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments found for this student.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA             : ' || TO_CHAR(NVL(v_gpa, 0), 'FM0.00'));
        DBMS_OUTPUT.PUT_LINE('Active Credits  : ' || v_active_credits);
        DBMS_OUTPUT.PUT_LINE('Total Tuition   : ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
        DBMS_OUTPUT.PUT_LINE('====================================================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Transcript Error: Student ID ' || p_student_id || ' not found.');
    END student_transcript;

    -- ========================================================================
    -- PUBLIC PROCEDURE: course_report
    -- ========================================================================
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department, max_students
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(TRIM(p_department))
            ORDER BY department, course_code;

        CURSOR c_enr(cp_course_id NUMBER) IS
            SELECT score, status
            FROM enrollments
            WHERE course_id = cp_course_id;

        v_course      c_courses%ROWTYPE;
        v_seats_left  NUMBER;
        v_cnt_a       NUMBER;
        v_cnt_b       NUMBER;
        v_cnt_c       NUMBER;
        v_cnt_d       NUMBER;
        v_cnt_f       NUMBER;
        v_cnt_ungr    NUMBER;
        v_grade       VARCHAR2(2);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('COURSE CAPACITY & GRADE DISTRIBUTION REPORT (' || NVL(p_department, 'ALL DEPARTMENTS') || ')');
        DBMS_OUTPUT.PUT_LINE('================================================================================');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_cnt_a    := 0;
            v_cnt_b    := 0;
            v_cnt_c    := 0;
            v_cnt_d    := 0;
            v_cnt_f    := 0;
            v_cnt_ungr := 0;

            FOR e_rec IN c_enr(v_course.course_id) LOOP
                IF e_rec.score IS NULL THEN
                    v_cnt_ungr := v_cnt_ungr + 1;
                ELSE
                    v_grade := reg_util_pkg.letter_grade(e_rec.score);
                    CASE v_grade
                        WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                        WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                        WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                        WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                        ELSE          v_cnt_f := v_cnt_f + 1;
                    END CASE;
                END IF;
            END LOOP;

            v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 8) || ' | ' ||
                RPAD(SUBSTR(v_course.course_name, 1, 26), 26) || ' | ' ||
                'Seats Left: ' || LPAD(v_seats_left, 2) || '/' || LPAD(v_course.max_students, 2) || ' | ' ||
                'A:' || v_cnt_a || ' B:' || v_cnt_b || ' C:' || v_cnt_c ||
                ' D:' || v_cnt_d || ' F:' || v_cnt_f || ' Ungraded:' || v_cnt_ungr
            );
        END LOOP;
        CLOSE c_courses;

        DBMS_OUTPUT.PUT_LINE('================================================================================');
    END course_report;

    -- ========================================================================
    -- PUBLIC PROCEDURE: audit_report (Phase 4 - Rule R7)
    -- Purpose : Explicit outer cursor (OPEN/FETCH/CLOSE) over distinct
    --           enrollments audited since p_since, and parameterized inner
    --           cursor FOR loop printing each change and counting I/U/D via CASE.
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    -- ========================================================================
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- Explicit outer cursor over distinct audited enrollments
        CURSOR c_enrollments_audited IS
            SELECT DISTINCT
                   ea.enrollment_id,
                   ea.student_id,
                   ea.course_id
            FROM enrollment_audit ea
            WHERE ea.changed_at >= p_since
            ORDER BY ea.enrollment_id;

        -- Inner parameterized cursor over audit rows for one enrollment
        CURSOR c_audit_rows(cp_enrollment_id NUMBER) IS
            SELECT audit_id,
                   action,
                   old_status,
                   new_status,
                   old_score,
                   new_score,
                   old_grade,
                   new_grade,
                   changed_by,
                   changed_at
            FROM enrollment_audit
            WHERE enrollment_id = cp_enrollment_id
              AND changed_at >= p_since
            ORDER BY audit_id ASC;

        v_enr_rec     c_enrollments_audited%ROWTYPE;
        v_stu_name    VARCHAR2(120);
        v_course_code courses.course_code%TYPE;
        v_ins_count   NUMBER := 0;
        v_upd_count   NUMBER := 0;
        v_del_count   NUMBER := 0;
        v_detail_line VARCHAR2(300);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('================================================================================');

        OPEN c_enrollments_audited;
        LOOP
            FETCH c_enrollments_audited INTO v_enr_rec;
            EXIT WHEN c_enrollments_audited%NOTFOUND;

            -- Resolve student name via Assignment 5 reg_util_pkg
            v_stu_name := NVL(reg_util_pkg.student_name(v_enr_rec.student_id), 'Student #' || v_enr_rec.student_id);

            -- Resolve course_code
            BEGIN
                SELECT course_code
                INTO v_course_code
                FROM courses
                WHERE course_id = v_enr_rec.course_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_course_code := 'COURSE#' || v_enr_rec.course_id;
            END;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr_rec.enrollment_id ||
                ' | ' || v_stu_name ||
                ' | ' || v_course_code
            );

            -- Inner parameterized cursor FOR loop in chronological order
            FOR a_rec IN c_audit_rows(v_enr_rec.enrollment_id) LOOP
                CASE a_rec.action
                    WHEN 'I' THEN
                        v_ins_count := v_ins_count + 1;
                        v_detail_line := 'status ' || NVL(a_rec.new_status, 'NULL') ||
                                         ' score ' || NVL(TO_CHAR(a_rec.new_score, 'FM990.0'), 'NULL') ||
                                         ' grade ' || NVL(a_rec.new_grade, 'NULL');
                    WHEN 'U' THEN
                        v_upd_count := v_upd_count + 1;
                        v_detail_line := '';
                        IF NVL(a_rec.old_status, '-') <> NVL(a_rec.new_status, '-') THEN
                            v_detail_line := 'status ' || NVL(a_rec.old_status, 'NULL') || ' -> ' || NVL(a_rec.new_status, 'NULL') || ' ';
                        END IF;
                        v_detail_line := v_detail_line ||
                                         'score ' || NVL(TO_CHAR(a_rec.old_score, 'FM990.0'), 'NULL') ||
                                         ' -> ' || NVL(TO_CHAR(a_rec.new_score, 'FM990.0'), 'NULL') ||
                                         ' grade ' || NVL(a_rec.old_grade, 'NULL') ||
                                         ' -> ' || NVL(a_rec.new_grade, 'NULL');
                    WHEN 'D' THEN
                        v_del_count := v_del_count + 1;
                        v_detail_line := 'deleted (status ' || NVL(a_rec.old_status, 'NULL') ||
                                         ', score ' || NVL(TO_CHAR(a_rec.old_score, 'FM990.0'), 'NULL') ||
                                         ', grade ' || NVL(a_rec.old_grade, 'NULL') || ')';
                END CASE;

                DBMS_OUTPUT.PUT_LINE(
                    '  ' || a_rec.action || ' ' || TRIM(v_detail_line) ||
                    ' | by ' || a_rec.changed_by ||
                    ' at ' || TO_CHAR(a_rec.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;
        CLOSE c_enrollments_audited;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Audit Summary -> Inserts: ' || v_ins_count ||
            ' | Updates: ' || v_upd_count ||
            ' | Deletes: ' || v_del_count
        );
        DBMS_OUTPUT.PUT_LINE('================================================================================');
    END audit_report;

END report_pkg;
/

-- Quick smoke test of audit_report (will show 0 changes until Go-Live test runs)
SET SERVEROUTPUT ON;
BEGIN
    report_pkg.audit_report;
END;
/