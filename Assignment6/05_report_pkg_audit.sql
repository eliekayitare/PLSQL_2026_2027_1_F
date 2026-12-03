-- ============================================================
-- SCRIPT: 05_report_pkg_audit.sql
-- PROJECT: Guarding the Registrar Data - Triggers
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 4 - Audit Report in report_pkg
-- ============================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE report_pkg AS

    -- Computes RWF tuition for a given credit count (Rule R10)
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    -- Computes total RWF tuition for a student's Active enrollments (Rule R10)
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    -- Prints a formatted academic transcript and tuition summary for a student
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    -- Prints course enrollment and grade distribution report by department
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

    -- Prints ENROLLMENT_AUDIT trail grouped by enrollment since p_since
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- ============================================================
    -- FUNCTION: tuition_for_credits
    -- ============================================================
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        IF p_credits IS NULL OR p_credits <= 0 THEN
            RETURN 0;
        END IF;

        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ============================================================
    -- FUNCTION: tuition_for_student
    -- ============================================================
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER IS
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

    -- ============================================================
    -- PROCEDURE: student_transcript
    -- ============================================================
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    ) IS
        v_stud_name     VARCHAR2(101);
        v_gpa           students.gpa%TYPE;
        v_status        students.status%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;
        v_course_count  NUMBER := 0;

        CURSOR c_transcript IS
            SELECT 
                c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.status AS enr_status
            FROM 
                enrollments e
            JOIN 
                courses c ON e.course_id = c.course_id
            WHERE 
                e.student_id = p_student_id
            ORDER BY 
                c.course_code;
    BEGIN
        BEGIN
            SELECT reg_util_pkg.student_name(student_id), gpa, status
            INTO v_stud_name, v_gpa, v_status
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ID ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('OFFICIAL ACADEMIC TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('Student : ' || v_stud_name || ' (ID: ' || p_student_id || ') | Status: ' || v_status);
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            RPAD('CODE', 9) || ' | ' ||
            RPAD('COURSE NAME', 30) || ' | ' ||
            RPAD('CREDITS', 7) || ' | ' ||
            RPAD('SCORE', 11) || ' | ' ||
            'GRADE'
        );
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');

        FOR r_item IN c_transcript LOOP
            v_course_count := v_course_count + 1;

            IF r_item.enr_status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + r_item.credits;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(r_item.course_code, 9) || ' | ' ||
                RPAD(SUBSTR(r_item.course_name, 1, 30), 30) || ' | ' ||
                LPAD(TO_CHAR(r_item.credits), 7) || ' | ' ||
                RPAD(NVL(TO_CHAR(r_item.score, 'FM990.0'), 'Not graded'), 11) || ' | ' ||
                NVL(reg_util_pkg.letter_grade(r_item.score), '-')
            );
        END LOOP;

        IF v_course_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments recorded.');
        END IF;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Cumulative GPA : ' || NVL(TO_CHAR(v_gpa, 'FM990.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Active Credits : ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Total Tuition  : ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('================================================================================' || CHR(10));
    END student_transcript;

    -- ============================================================
    -- PROCEDURE: course_report
    -- ============================================================
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    ) IS
        CURSOR c_courses IS
            SELECT 
                course_id,
                course_code,
                course_name,
                instructor,
                department
            FROM 
                courses
            WHERE 
                p_department IS NULL OR department = p_department
            ORDER BY 
                department, course_code;

        CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
            SELECT 
                score
            FROM 
                enrollments
            WHERE 
                course_id = p_course_id;

        v_course c_courses%ROWTYPE;

        v_seats_left   NUMBER;
        v_graded_cnt   NUMBER;
        v_ungraded_cnt NUMBER;
        v_sum_score    NUMBER(10, 2);
        v_avg_score    NUMBER(5, 2);
        v_cnt_a        NUMBER;
        v_cnt_b        NUMBER;
        v_cnt_c        NUMBER;
        v_cnt_d        NUMBER;
        v_cnt_f        NUMBER;
        v_grade        VARCHAR2(2);

        v_dept_courses NUMBER := 0;
        v_dept_graded  NUMBER := 0;
        v_dept_sum     NUMBER(10, 2) := 0;
        v_dept_a       NUMBER := 0;
        v_dept_b       NUMBER := 0;
        v_dept_c       NUMBER := 0;
        v_dept_d       NUMBER := 0;
        v_dept_f       NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('DEPARTMENT COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
        DBMS_OUTPUT.PUT_LINE('================================================================================');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_dept_courses := v_dept_courses + 1;
            v_graded_cnt   := 0;
            v_ungraded_cnt := 0;
            v_sum_score    := 0;
            v_cnt_a        := 0;
            v_cnt_b        := 0;
            v_cnt_c        := 0;
            v_cnt_d        := 0;
            v_cnt_f        := 0;

            v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

            FOR r_enr IN c_enrollments(v_course.course_id) LOOP
                IF r_enr.score IS NOT NULL THEN
                    v_graded_cnt := v_graded_cnt + 1;
                    v_sum_score  := v_sum_score + r_enr.score;
                    v_grade      := reg_util_pkg.letter_grade(r_enr.score);

                    CASE v_grade
                        WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                        WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                        WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                        WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                        WHEN 'F' THEN v_cnt_f := v_cnt_f + 1;
                        ELSE NULL;
                    END CASE;
                ELSE
                    v_ungraded_cnt := v_ungraded_cnt + 1;
                END IF;
            END LOOP;

            IF v_graded_cnt > 0 THEN
                v_avg_score := ROUND(v_sum_score / v_graded_cnt, 2);
            ELSE
                v_avg_score := NULL;
            END IF;

            v_dept_graded := v_dept_graded + v_graded_cnt;
            v_dept_sum    := v_dept_sum + v_sum_score;
            v_dept_a      := v_dept_a + v_cnt_a;
            v_dept_b      := v_dept_b + v_cnt_b;
            v_dept_c      := v_dept_c + v_cnt_c;
            v_dept_d      := v_dept_d + v_cnt_d;
            v_dept_f      := v_dept_f + v_cnt_f;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 8) || ' | ' ||
                RPAD(SUBSTR(v_course.course_name, 1, 22), 22) || ' | ' ||
                'Seats: ' || LPAD(TO_CHAR(v_seats_left), 2) || ' | ' ||
                'Grd/Ungrd: ' || LPAD(TO_CHAR(v_graded_cnt), 2) || '/' || v_ungraded_cnt || ' | ' ||
                'Avg: ' || LPAD(NVL(TO_CHAR(v_avg_score, 'FM990.00'), 'N/A'), 6) || ' | ' ||
                'Dist: ' || v_cnt_a || 'A ' || v_cnt_b || 'B ' || v_cnt_c || 'C ' || v_cnt_d || 'D ' || v_cnt_f || 'F'
            );
        END LOOP;
        CLOSE c_courses;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        IF v_dept_courses > 0 THEN
            DBMS_OUTPUT.PUT_LINE(
                'DEPT TOTAL: ' || v_dept_courses || ' Courses | Graded: ' || v_dept_graded ||
                ' | Avg: ' ||
                CASE
                    WHEN v_dept_graded > 0 THEN TO_CHAR(ROUND(v_dept_sum / v_dept_graded, 2), 'FM990.00')
                    ELSE 'N/A'
                END ||
                ' | Dist: ' || v_dept_a || 'A ' || v_dept_b || 'B ' || v_dept_c || 'C ' || v_dept_d || 'D ' || v_dept_f || 'F'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE('No courses found for department.');
        END IF;
        DBMS_OUTPUT.PUT_LINE('================================================================================' || CHR(10));
    EXCEPTION
        WHEN OTHERS THEN
            IF c_courses%ISOPEN THEN
                CLOSE c_courses;
            END IF;
            RAISE;
    END course_report;

    -- ============================================================
    -- PROCEDURE: audit_report
    -- Purpose : Prints ENROLLMENT_AUDIT entries grouped by enrollment
    --           since p_since using an explicit outer cursor and
    --           parameterized inner cursor FOR loop
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    -- Rules   : R7
    -- ============================================================
    PROCEDURE audit_report(
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    ) IS
        -- Explicit outer cursor over distinct enrollments modified since p_since
        CURSOR c_audited_enrollments IS
            SELECT DISTINCT
                a.enrollment_id,
                a.student_id,
                a.course_id
            FROM
                enrollment_audit a
            WHERE
                a.changed_at >= p_since
            ORDER BY
                a.enrollment_id ASC;

        -- Parameterized inner cursor over chronological audit entries for an enrollment
        CURSOR c_audit_entries (p_enr_id enrollment_audit.enrollment_id%TYPE) IS
            SELECT
                action,
                old_status,
                new_status,
                old_score,
                new_score,
                old_grade,
                new_grade,
                changed_by,
                changed_at
            FROM
                enrollment_audit
            WHERE
                enrollment_id = p_enr_id
              AND changed_at >= p_since
            ORDER BY
                audit_id ASC;

        v_enr_rec     c_audited_enrollments%ROWTYPE;
        v_stud_name   VARCHAR2(101);
        v_course_code courses.course_code%TYPE;
        v_ins_cnt     NUMBER := 0;
        v_upd_cnt     NUMBER := 0;
        v_del_cnt     NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since ' || TO_CHAR(p_since, 'DD-MON-YYYY HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('================================================================================');

        OPEN c_audited_enrollments;
        LOOP
            FETCH c_audited_enrollments INTO v_enr_rec;
            EXIT WHEN c_audited_enrollments%NOTFOUND;

            v_stud_name := reg_util_pkg.student_name(v_enr_rec.student_id);

            BEGIN
                SELECT course_code
                INTO v_course_code
                FROM courses
                WHERE course_id = v_enr_rec.course_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_course_code := 'UNKNOWN';
            END;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr_rec.enrollment_id || ' | ' ||
                v_stud_name || ' | ' || v_course_code
            );

            FOR r_aud IN c_audit_entries(v_enr_rec.enrollment_id) LOOP
                CASE r_aud.action
                    WHEN 'I' THEN v_ins_cnt := v_ins_cnt + 1;
                    WHEN 'U' THEN v_upd_cnt := v_upd_cnt + 1;
                    WHEN 'D' THEN v_del_cnt := v_del_cnt + 1;
                    ELSE NULL;
                END CASE;

                DBMS_OUTPUT.PUT_LINE(
                    '  ' || r_aud.action ||
                    ' status ' || NVL(r_aud.old_status, 'NULL') || ' -> ' || NVL(r_aud.new_status, 'NULL') ||
                    ' score '  || NVL(TO_CHAR(r_aud.old_score, 'FM990.0'), 'NULL') || ' -> ' || NVL(TO_CHAR(r_aud.new_score, 'FM990.0'), 'NULL') ||
                    ' grade '  || NVL(r_aud.old_grade, 'NULL') || ' -> ' || NVL(r_aud.new_grade, 'NULL') ||
                    ' | by '   || r_aud.changed_by ||
                    ' at '     || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;
        CLOSE c_audited_enrollments;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'AUDIT SUMMARY: Inserts = ' || v_ins_cnt ||
            ' | Updates = ' || v_upd_cnt ||
            ' | Deletes = ' || v_del_cnt
        );
        DBMS_OUTPUT.PUT_LINE('================================================================================');
    EXCEPTION
        WHEN OTHERS THEN
            IF c_audited_enrollments%ISOPEN THEN
                CLOSE c_audited_enrollments;
            END IF;
            RAISE;
    END audit_report;

END report_pkg;
/

-- ------------------------------------------------------------
-- Phase 4 Quick Smoke Test (Rolls back after verifying output)
-- ------------------------------------------------------------
BEGIN
    UPDATE enrollments SET score = score WHERE enrollment_id = 16;
    report_pkg.audit_report;
    ROLLBACK;
END;
/