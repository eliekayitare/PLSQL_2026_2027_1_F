-- =============================================================================
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA - TRIGGERS
-- PHASE 4: AUDIT REPORT IN REPORT_PKG (05_report_pkg_audit.sql)
-- Purpose: Re-create REPORT_PKG specification & body with audit_report procedure
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_full_name     VARCHAR2(100);
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;
    BEGIN
        SELECT reg_util_pkg.student_name(first_name, last_name), gpa
        INTO v_full_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('Student: ' || v_full_name);
        DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);
        DBMS_OUTPUT.PUT_LINE('------------------------------------');
        DBMS_OUTPUT.PUT_LINE('COURSE DETAILS');
        DBMS_OUTPUT.PUT_LINE('------------------------------------');

        FOR rec IN (
            SELECT c.course_code, c.course_name, c.credits, e.score
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
              AND e.status = reg_constants_pkg.c_enrollment_status_active
            ORDER BY c.course_code
        ) LOOP
            v_total_credits := v_total_credits + rec.credits;
            DBMS_OUTPUT.PUT_LINE(
                'Course: ' || rec.course_code ||
                ' | Name: ' || rec.course_name ||
                ' | Credits: ' || rec.credits
            );
            DBMS_OUTPUT.PUT_LINE(
                'Score: ' || NVL(TO_CHAR(rec.score), 'Not graded') ||
                ' | Grade: ' || NVL(reg_util_pkg.letter_grade(rec.score), 'N/A')
            );
        END LOOP;

        v_tuition := tuition_for_credits(v_total_credits);

        DBMS_OUTPUT.PUT_LINE('------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
    END student_transcript;

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        v_a        NUMBER;
        v_b        NUMBER;
        v_c        NUMBER;
        v_d        NUMBER;
        v_f        NUMBER;
        v_ungraded NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        DBMS_OUTPUT.PUT_LINE('Department: ' || NVL(p_department, 'All Departments'));
        DBMS_OUTPUT.PUT_LINE('====================================');

        FOR rec IN (
            SELECT course_id, course_code, course_name, department
            FROM courses
            WHERE p_department IS NULL OR department = p_department
            ORDER BY course_code
        ) LOOP
            SELECT
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_a THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_b AND score < reg_constants_pkg.c_grade_a THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_c AND score < reg_constants_pkg.c_grade_b THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_d AND score < reg_constants_pkg.c_grade_c THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score < reg_constants_pkg.c_grade_d THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN enrollment_id IS NOT NULL AND score IS NULL THEN 1 ELSE 0 END), 0)
            INTO v_a, v_b, v_c, v_d, v_f, v_ungraded
            FROM enrollments
            WHERE course_id = rec.course_id;

            DBMS_OUTPUT.PUT_LINE('------------------------------------');
            DBMS_OUTPUT.PUT_LINE('Course: ' || rec.course_code || ' - ' || rec.course_name);
            DBMS_OUTPUT.PUT_LINE('Department: ' || rec.department);
            DBMS_OUTPUT.PUT_LINE('Seats Left: ' || reg_util_pkg.seats_left(rec.course_id));
            DBMS_OUTPUT.PUT_LINE('Grade Distribution:');
            IF v_a > 0 THEN DBMS_OUTPUT.PUT_LINE('A: ' || v_a); END IF;
            IF v_b > 0 THEN DBMS_OUTPUT.PUT_LINE('B: ' || v_b); END IF;
            IF v_c > 0 THEN DBMS_OUTPUT.PUT_LINE('C: ' || v_c); END IF;
            IF v_d > 0 THEN DBMS_OUTPUT.PUT_LINE('D: ' || v_d); END IF;
            IF v_f > 0 THEN DBMS_OUTPUT.PUT_LINE('F: ' || v_f); END IF;
            IF v_ungraded > 0 THEN DBMS_OUTPUT.PUT_LINE('Not graded: ' || v_ungraded); END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('====================================');
    END course_report;

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- Explicit outer cursor over distinct audited enrollments since p_since
        CURSOR c_enrollments IS
            SELECT DISTINCT
                a.enrollment_id,
                NVL(reg_util_pkg.student_name(s.first_name, s.last_name), 'Unknown Student') AS student_name,
                NVL(c.course_code, 'N/A') AS course_code
            FROM enrollment_audit a
            LEFT JOIN students s ON a.student_id = s.student_id
            LEFT JOIN courses c ON a.course_id = c.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- Parameterized inner cursor over audit rows for a specific enrollment
        CURSOR c_audit_rows(cp_enrollment_id NUMBER) IS
            SELECT action,
                   old_status, new_status,
                   old_score, new_score,
                   old_grade, new_grade,
                   changed_by, changed_at
            FROM enrollment_audit
            WHERE enrollment_id = cp_enrollment_id
              AND changed_at >= p_since
            ORDER BY audit_id;

        v_enr_rec     c_enrollments%ROWTYPE;
        v_inserts     PLS_INTEGER := 0;
        v_updates     PLS_INTEGER := 0;
        v_deletes     PLS_INTEGER := 0;
        v_change_desc VARCHAR2(200);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since ' || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('============================================================');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr_rec;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr_rec.enrollment_id || ' | ' ||
                v_enr_rec.student_name || ' | ' ||
                v_enr_rec.course_code
            );

            FOR r_aud IN c_audit_rows(v_enr_rec.enrollment_id) LOOP
                CASE r_aud.action
                    WHEN 'I' THEN v_inserts := v_inserts + 1;
                    WHEN 'U' THEN v_updates := v_updates + 1;
                    WHEN 'D' THEN v_deletes := v_deletes + 1;
                END CASE;

                v_change_desc := '';

                IF r_aud.action = 'I' THEN
                    v_change_desc := 'status ' || NVL(r_aud.new_status, 'NULL') ||
                                     ' score ' || NVL(TO_CHAR(r_aud.new_score), 'NULL') ||
                                     ' grade ' || NVL(r_aud.new_grade, 'NULL');
                ELSIF r_aud.action = 'D' THEN
                    v_change_desc := 'status ' || NVL(r_aud.old_status, 'NULL') ||
                                     ' score ' || NVL(TO_CHAR(r_aud.old_score), 'NULL') ||
                                     ' grade ' || NVL(r_aud.old_grade, 'NULL');
                ELSE
                    IF NVL(r_aud.old_status, 'NULL') <> NVL(r_aud.new_status, 'NULL') THEN
                        v_change_desc := v_change_desc || 'status ' ||
                                         NVL(r_aud.old_status, 'NULL') || ' -> ' ||
                                         NVL(r_aud.new_status, 'NULL') || ' ';
                    END IF;

                    IF r_aud.old_score IS NOT NULL OR r_aud.new_score IS NOT NULL THEN
                        v_change_desc := v_change_desc || 'score ' ||
                                         NVL(TO_CHAR(r_aud.old_score), 'NULL') || ' -> ' ||
                                         NVL(TO_CHAR(r_aud.new_score), 'NULL') || ' ';
                    END IF;

                    IF r_aud.old_grade IS NOT NULL OR r_aud.new_grade IS NOT NULL THEN
                        v_change_desc := v_change_desc || 'grade ' ||
                                         NVL(r_aud.old_grade, 'NULL') || ' -> ' ||
                                         NVL(r_aud.new_grade, 'NULL') || ' ';
                    END IF;

                    IF v_change_desc IS NULL THEN
                        v_change_desc := 'no column delta ';
                    END IF;
                END IF;

                DBMS_OUTPUT.PUT_LINE(
                    '  ' || r_aud.action || ' ' || TRIM(v_change_desc) ||
                    ' | by ' || r_aud.changed_by ||
                    ' at ' || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Audit Summary: Inserts = ' || v_inserts ||
            ', Updates = ' || v_updates ||
            ', Deletes = ' || v_deletes
        );
        DBMS_OUTPUT.PUT_LINE('============================================================');
    END audit_report;

END report_pkg;
/
