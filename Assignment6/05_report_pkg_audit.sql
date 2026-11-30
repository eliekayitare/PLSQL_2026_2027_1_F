-- =============================================================================
-- PACKAGE : report_pkg
-- Purpose : Tuition calculation, transcripts, course reports, and enrollment audit report
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report, audit_report
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PACKAGE report_pkg IS

    FUNCTION tuition_for_credits (
        p_credits IN NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_student (
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript (
        p_student_id IN NUMBER
    );

    PROCEDURE course_report (
        p_department IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE audit_report (
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    );

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- Purpose : Multiplies credit hours by c_tuition_per_credit constant (R10)
    -- Params  : p_credits IN NUMBER
    -- Rules   : R10
    FUNCTION tuition_for_credits (
        p_credits IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- Purpose : Calculates total Active tuition for a student via tuition_for_credits
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R10
    FUNCTION tuition_for_student (
        p_student_id IN NUMBER
    ) RETURN NUMBER IS
        v_total_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM ENROLLMENTS e
        JOIN COURSES c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- Purpose : Prints full academic transcript and formatted tuition for a student
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6, R10
    PROCEDURE student_transcript (
        p_student_id IN NUMBER
    ) IS
        v_gpa           STUDENTS.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER;
    BEGIN
        SELECT gpa
        INTO v_gpa
        FROM STUDENTS
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('========================================================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT FOR: ' || reg_util_pkg.student_name(p_student_id) ||
                             ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('========================================================================');

        FOR r_enr IN (
            SELECT c.course_code, c.course_name, c.credits, e.score, e.grade, e.status
            FROM ENROLLMENTS e
            JOIN COURSES c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code
        ) LOOP
            IF r_enr.status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + r_enr.credits;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(r_enr.course_code, 8) || ' | ' ||
                RPAD(r_enr.course_name, 32) || ' | ' ||
                'Cr: ' || r_enr.credits || ' | ' ||
                'Score: ' || RPAD(NVL(TO_CHAR(r_enr.score), 'Not graded'), 10) || ' | ' ||
                'Grade: ' || NVL(r_enr.grade, '-')
            );
        END LOOP;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Current GPA   : ' || NVL(TO_CHAR(v_gpa, '0.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Active Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Total Tuition : ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('========================================================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student ID ' || p_student_id || ' not found.');
    END student_transcript;

    -- Purpose : Prints department course report using explicit outer and inner cursors
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R3, R6
    PROCEDURE course_report (
        p_department IN VARCHAR2 DEFAULT NULL
    ) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, instructor
            FROM COURSES
            WHERE p_department IS NULL OR department = p_department
            ORDER BY course_code;

        CURSOR c_enrollments (cp_course_id NUMBER) IS
            SELECT score
            FROM ENROLLMENTS
            WHERE course_id = cp_course_id;

        r_course     c_courses%ROWTYPE;
        r_enroll     c_enrollments%ROWTYPE;
        v_seats_left NUMBER;
        v_letter     VARCHAR2(2);
        v_cnt_a NUMBER; v_cnt_b NUMBER; v_cnt_c NUMBER; v_cnt_d NUMBER; v_cnt_f NUMBER;
        v_ungraded   NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('========================================================================');
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT - DEPARTMENT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
        DBMS_OUTPUT.PUT_LINE('========================================================================');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO r_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_seats_left := reg_util_pkg.seats_left(r_course.course_id);
            v_cnt_a := 0; v_cnt_b := 0; v_cnt_c := 0; v_cnt_d := 0; v_cnt_f := 0;
            v_ungraded := 0;

            OPEN c_enrollments(r_course.course_id);
            LOOP
                FETCH c_enrollments INTO r_enroll;
                EXIT WHEN c_enrollments%NOTFOUND;

                IF r_enroll.score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    v_letter := reg_util_pkg.letter_grade(r_enroll.score);
                    CASE v_letter
                        WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                        WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                        WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                        WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                        WHEN 'F' THEN v_cnt_f := v_cnt_f + 1;
                        ELSE NULL;
                    END CASE;
                END IF;
            END LOOP;
            CLOSE c_enrollments;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(r_course.course_code, 8) || ' | ' ||
                RPAD(r_course.course_name, 30) || ' | Seats Left: ' || LPAD(v_seats_left, 2) ||
                ' | A:' || v_cnt_a || ' B:' || v_cnt_b || ' C:' || v_cnt_c ||
                ' D:' || v_cnt_d || ' F:' || v_cnt_f || ' Ungraded:' || v_ungraded
            );
        END LOOP;
        CLOSE c_courses;
        DBMS_OUTPUT.PUT_LINE('========================================================================');
    END course_report;

    -- Purpose : Prints chronological enrollment audit report since p_since (Rule R7)
    -- Params  : p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    -- Rules   : R7
    PROCEDURE audit_report (
        p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)
    ) IS
        CURSOR c_distinct_enr IS
            SELECT DISTINCT enrollment_id, student_id, course_id
            FROM ENROLLMENT_AUDIT
            WHERE changed_at >= p_since
            ORDER BY enrollment_id;

        CURSOR c_audit_rows (cp_enrollment_id NUMBER) IS
            SELECT action, old_status, new_status, old_score, new_score,
                   old_grade, new_grade, changed_by, changed_at
            FROM ENROLLMENT_AUDIT
            WHERE enrollment_id = cp_enrollment_id
              AND changed_at >= p_since
            ORDER BY audit_id;

        r_enr         c_distinct_enr%ROWTYPE;
        v_course_code COURSES.course_code%TYPE;
        v_ins_cnt     NUMBER := 0;
        v_upd_cnt     NUMBER := 0;
        v_del_cnt     NUMBER := 0;
        v_detail      VARCHAR2(300);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('========================================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since: ' ||
                             TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('========================================================================');

        OPEN c_distinct_enr;
        LOOP
            FETCH c_distinct_enr INTO r_enr;
            EXIT WHEN c_distinct_enr%NOTFOUND;

            BEGIN
                SELECT course_code
                INTO v_course_code
                FROM COURSES
                WHERE course_id = r_enr.course_id;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    v_course_code := 'UNKNOWN';
            END;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || r_enr.enrollment_id || ' | ' ||
                reg_util_pkg.student_name(r_enr.student_id) || ' | ' || v_course_code
            );

            FOR r_aud IN c_audit_rows(r_enr.enrollment_id) LOOP
                CASE r_aud.action
                    WHEN 'I' THEN v_ins_cnt := v_ins_cnt + 1;
                    WHEN 'U' THEN v_upd_cnt := v_upd_cnt + 1;
                    WHEN 'D' THEN v_del_cnt := v_del_cnt + 1;
                    ELSE NULL;
                END CASE;

                v_detail := '  ' || r_aud.action || ' | ';

                IF NVL(r_aud.old_status, '-') <> NVL(r_aud.new_status, '-') THEN
                    v_detail := v_detail || 'status ' || NVL(r_aud.old_status, 'NULL') ||
                                ' -> ' || NVL(r_aud.new_status, 'NULL') || ' | ';
                END IF;

                IF r_aud.old_score IS NOT NULL OR r_aud.new_score IS NOT NULL THEN
                    v_detail := v_detail || 'score ' || NVL(TO_CHAR(r_aud.old_score), 'NULL') ||
                                ' -> ' || NVL(TO_CHAR(r_aud.new_score), 'NULL') || ' | ';
                END IF;

                IF r_aud.old_grade IS NOT NULL OR r_aud.new_grade IS NOT NULL THEN
                    v_detail := v_detail || 'grade ' || NVL(r_aud.old_grade, 'NULL') ||
                                ' -> ' || NVL(r_aud.new_grade, 'NULL') || ' | ';
                END IF;

                v_detail := v_detail || 'by ' || r_aud.changed_by ||
                            ' at ' || TO_CHAR(r_aud.changed_at, 'HH24:MI:SS');

                DBMS_OUTPUT.PUT_LINE(v_detail);
            END LOOP;
        END LOOP;
        CLOSE c_distinct_enr;

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Audit Summary -> Inserts: ' || v_ins_cnt ||
                             ' | Updates: ' || v_upd_cnt ||
                             ' | Deletes: ' || v_del_cnt);
        DBMS_OUTPUT.PUT_LINE('========================================================================');
    END audit_report;

END report_pkg;
/