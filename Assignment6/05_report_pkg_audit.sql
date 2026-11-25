-- ============================================================================
-- FILE: 05_report_pkg_audit.sql
-- Purpose: Extend report_pkg with audit_report procedure while preserving
--          Assignment 5 public interface.
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

CREATE OR REPLACE PACKAGE report_pkg IS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_total_credits
          FROM enrollments e
          JOIN courses c ON e.course_id = c.course_id
         WHERE e.student_id = p_student_id
           AND e.status     = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;

        CURSOR c_transcript IS
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score,
                   e.status
              FROM enrollments e
              JOIN courses c ON e.course_id = c.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code;
    BEGIN
        SELECT gpa
          INTO v_gpa
          FROM students
         WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('====================================================================');

        FOR rec IN c_transcript LOOP
            DBMS_OUTPUT.PUT_LINE(
                RPAD(rec.course_code, 8) || ' | ' ||
                RPAD(rec.course_name, 28) || ' | ' ||
                'Cr: ' || rec.credits || ' | ' ||
                'Score: ' || RPAD(NVL(TO_CHAR(rec.score, 'FM990.0'), 'Not graded'), 10) || ' | ' ||
                'Grade: ' || NVL(reg_util_pkg.letter_grade(rec.score), '-')
            );

            IF rec.status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + rec.credits;
            END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Active Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition Due   : ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
        DBMS_OUTPUT.PUT_LINE('====================================================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
    END student_transcript;

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department
              FROM courses
             WHERE p_department IS NULL
                OR UPPER(department) = UPPER(TRIM(p_department))
             ORDER BY course_code;

        CURSOR c_enr(cp_course_id NUMBER) IS
            SELECT score
              FROM enrollments
             WHERE course_id = cp_course_id;

        v_course   c_courses%ROWTYPE;
        v_enr      c_enr%ROWTYPE;
        v_grade    VARCHAR2(2);
        v_a        NUMBER;
        v_b        NUMBER;
        v_c        NUMBER;
        v_d        NUMBER;
        v_f        NUMBER;
        v_ungraded NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Course Report (' || NVL(p_department, 'ALL DEPARTMENTS') || ') ===');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

            OPEN c_enr(v_course.course_id);
            LOOP
                FETCH c_enr INTO v_enr;
                EXIT WHEN c_enr%NOTFOUND;

                v_grade := reg_util_pkg.letter_grade(v_enr.score);
                IF v_grade IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSIF v_grade = 'A' THEN
                    v_a := v_a + 1;
                ELSIF v_grade = 'B' THEN
                    v_b := v_b + 1;
                ELSIF v_grade = 'C' THEN
                    v_c := v_c + 1;
                ELSIF v_grade = 'D' THEN
                    v_d := v_d + 1;
                ELSE
                    v_f := v_f + 1;
                END IF;
            END LOOP;
            CLOSE c_enr;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 8) || ' (' || RPAD(v_course.course_name, 25) || ') | ' ||
                'Seats left: ' || LPAD(reg_util_pkg.seats_left(v_course.course_id), 2) || ' | ' ||
                'A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
                ' D:' || v_d || ' F:' || v_f || ' Ungraded:' || v_ungraded
            );
        END LOOP;
        CLOSE c_courses;
    END course_report;

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        CURSOR c_enr_audit IS
            SELECT DISTINCT a.enrollment_id,
                   a.student_id,
                   c.course_code
              FROM enrollment_audit a
              LEFT JOIN courses c ON a.course_id = c.course_id
             WHERE a.changed_at >= p_since
               AND a.enrollment_id IS NOT NULL
             ORDER BY a.enrollment_id;

        CURSOR c_rows(p_enrollment_id NUMBER) IS
            SELECT action,
                   old_status, new_status,
                   old_score,  new_score,
                   old_grade,  new_grade,
                   changed_by, changed_at
              FROM enrollment_audit
             WHERE enrollment_id = p_enrollment_id
               AND changed_at >= p_since
             ORDER BY audit_id;

        v_enr        c_enr_audit%ROWTYPE;
        v_ins_cnt    NUMBER := 0;
        v_upd_cnt    NUMBER := 0;
        v_del_cnt    NUMBER := 0;
        v_change_txt VARCHAR2(400);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Enrollment Audit Report (Since '
                             || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

        OPEN c_enr_audit;
        LOOP
            FETCH c_enr_audit INTO v_enr;
            EXIT WHEN c_enr_audit%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr.enrollment_id
                                 || ' | ' || reg_util_pkg.student_name(v_enr.student_id)
                                 || ' | ' || NVL(v_enr.course_code, 'N/A'));

            FOR r IN c_rows(v_enr.enrollment_id) LOOP
                v_ins_cnt := v_ins_cnt + CASE WHEN r.action = 'I' THEN 1 ELSE 0 END;
                v_upd_cnt := v_upd_cnt + CASE WHEN r.action = 'U' THEN 1 ELSE 0 END;
                v_del_cnt := v_del_cnt + CASE WHEN r.action = 'D' THEN 1 ELSE 0 END;

                v_change_txt := r.action;
                IF NVL(r.old_status, '~') <> NVL(r.new_status, '~') THEN
                    v_change_txt := v_change_txt || ' status ' || NVL(r.old_status, 'NULL')
                                    || ' -> ' || NVL(r.new_status, 'NULL');
                END IF;
                IF NVL(r.old_score, -1) <> NVL(r.new_score, -1) THEN
                    v_change_txt := v_change_txt || ' score ' || NVL(TO_CHAR(r.old_score), 'NULL')
                                    || ' -> ' || NVL(TO_CHAR(r.new_score), 'NULL');
                END IF;
                IF NVL(r.old_grade, '~') <> NVL(r.new_grade, '~') THEN
                    v_change_txt := v_change_txt || ' grade ' || NVL(r.old_grade, 'NULL')
                                    || ' -> ' || NVL(r.new_grade, 'NULL');
                END IF;

                DBMS_OUTPUT.PUT_LINE(
                    v_change_txt || ' | by ' || r.changed_by
                    || ' at ' || TO_CHAR(r.changed_at, 'HH24:MI:SS')
                );
            END LOOP;
        END LOOP;
        CLOSE c_enr_audit;

        DBMS_OUTPUT.PUT_LINE('Summary -> Inserts: ' || v_ins_cnt
                             || ', Updates: ' || v_upd_cnt
                             || ', Deletes: ' || v_del_cnt);
    END audit_report;

END report_pkg;
/