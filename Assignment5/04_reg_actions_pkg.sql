

CREATE OR REPLACE PACKAGE reg_actions_pkg IS

    PROCEDURE pr_log_event (
        p_action     IN registrar_log.action%TYPE,
        p_student_id IN registrar_log.student_id%TYPE,
        p_course_id  IN registrar_log.course_id%TYPE,
        p_details    IN registrar_log.details%TYPE
    );

    PROCEDURE pr_enroll_student (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE
    );

    PROCEDURE pr_record_score (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE,
        p_score      IN enrollments.score%TYPE
    );

    PROCEDURE pr_recalculate_gpa (
        p_student_id IN students.student_id%TYPE
    );

    PROCEDURE pr_recalculate_all_gpas;

END reg_actions_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_actions_pkg IS

    
    PROCEDURE pr_log_event (
        p_action     IN registrar_log.action%TYPE,
        p_student_id IN registrar_log.student_id%TYPE,
        p_course_id  IN registrar_log.course_id%TYPE,
        p_details    IN registrar_log.details%TYPE
    ) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
    BEGIN
        INSERT INTO registrar_log (
            log_id,
            action,
            student_id,
            course_id,
            details,
            logged_by,
            logged_at
        ) VALUES (
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            SUBSTR(p_details, 1, 400),
            USER,
            SYSDATE
        );
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END pr_log_event;

    
    PROCEDURE pr_enroll_student (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE
    ) IS
        v_stu_cnt    NUMBER;
        v_credits    courses.credits%TYPE;
        v_seats_left NUMBER;
        v_cur_cred   NUMBER;
        v_dup_cnt    NUMBER;
        v_next_id    enrollments.enrollment_id%TYPE;
    BEGIN
        SELECT COUNT(*)
          INTO v_stu_cnt
          FROM students
         WHERE student_id = p_student_id;

        IF v_stu_cnt = 0 THEN
            pr_log_event(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                'Student ID ' || p_student_id || ' not found'
            );
            RAISE reg_constants_pkg.e_student_not_found;
        END IF;

        BEGIN
            SELECT credits
              INTO v_credits
              FROM courses
             WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pr_log_event(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id,
                    p_course_id,
                    'Course ID ' || p_course_id || ' not found'
                );
                RAISE reg_constants_pkg.e_course_not_found;
        END;

        SELECT COUNT(*)
          INTO v_dup_cnt
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id = p_course_id
           AND UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

        IF v_dup_cnt > 0 THEN
            pr_log_event(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                'Student already actively enrolled in course ID ' || p_course_id
            );
            RAISE reg_constants_pkg.e_already_enrolled;
        END IF;

        v_seats_left := reg_queries_pkg.fn_seats_left(p_course_id);
        IF v_seats_left <= 0 THEN
            pr_log_event(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                'No seats remaining in course ID ' || p_course_id
            );
            RAISE reg_constants_pkg.e_course_full;
        END IF;

        v_cur_cred := reg_queries_pkg.fn_active_credits(p_student_id);
        IF (v_cur_cred + NVL(v_credits, 0)) > reg_constants_pkg.c_max_credits_per_semester THEN
            pr_log_event(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id,
                p_course_id,
                'Credit limit exceeded (' || (v_cur_cred + NVL(v_credits, 0)) ||
                ' > ' || reg_constants_pkg.c_max_credits_per_semester || ')'
            );
            RAISE reg_constants_pkg.e_credit_limit;
        END IF;

        SELECT NVL(MAX(enrollment_id), 0) + 1
          INTO v_next_id
          FROM enrollments;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            status
        ) VALUES (
            v_next_id,
            p_student_id,
            p_course_id,
            reg_constants_pkg.c_status_active
        );

        pr_log_event(
            reg_constants_pkg.c_log_enroll,
            p_student_id,
            p_course_id,
            'Enrolled student ' || p_student_id || ' in course ' || p_course_id ||
            ' (' || v_credits || ' cr)'
        );
    END pr_enroll_student;

    
    PROCEDURE pr_record_score (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE,
        p_score      IN enrollments.score%TYPE
    ) IS
        v_enr_status enrollments.status%TYPE;
        v_rows_upd   NUMBER := 0;
    BEGIN
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            pr_log_event(
                reg_constants_pkg.c_log_score_rejected,
                p_student_id,
                p_course_id,
                'Invalid score ' || NVL(TO_CHAR(p_score), 'NULL') ||
                ' (must be ' || reg_constants_pkg.c_min_score || '..' || reg_constants_pkg.c_max_score || ')'
            );
            RAISE reg_constants_pkg.e_invalid_score;
        END IF;

        BEGIN
            SELECT status
              INTO v_enr_status
              FROM enrollments
             WHERE student_id = p_student_id
               AND course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pr_log_event(
                    reg_constants_pkg.c_log_score_rejected,
                    p_student_id,
                    p_course_id,
                    'Enrollment not found for student ' || p_student_id || ' and course ' || p_course_id
                );
                RAISE reg_constants_pkg.e_enrollment_not_found;
        END;

        IF UPPER(v_enr_status) <> UPPER(reg_constants_pkg.c_status_active) THEN
            pr_log_event(
                reg_constants_pkg.c_log_score_rejected,
                p_student_id,
                p_course_id,
                'Cannot record score; enrollment status is ' || v_enr_status
            );
            RAISE reg_constants_pkg.e_inactive_enrollment;
        END IF;

        UPDATE enrollments
           SET score = p_score
         WHERE student_id = p_student_id
           AND course_id = p_course_id;

        v_rows_upd := SQL%ROWCOUNT;

        pr_log_event(
            reg_constants_pkg.c_log_score,
            p_student_id,
            p_course_id,
            'Recorded score ' || p_score || ' (' || reg_queries_pkg.fn_score_to_letter(p_score) ||
            ') for student ' || p_student_id || ' in course ' || p_course_id ||
            ' [rows=' || v_rows_upd || ']'
        );
    END pr_record_score;

    
    PROCEDURE pr_recalculate_gpa (
        p_student_id IN students.student_id%TYPE
    ) IS
        v_stu_cnt      NUMBER;
        v_total_pts    NUMBER := 0;
        v_total_cred   NUMBER := 0;
        v_gpa          NUMBER(3, 2) := 0;
        v_has_gpa_col  NUMBER := 0;
    BEGIN
        SELECT COUNT(*)
          INTO v_stu_cnt
          FROM students
         WHERE student_id = p_student_id;

        IF v_stu_cnt = 0 THEN
            RAISE reg_constants_pkg.e_student_not_found;
        END IF;

        FOR r IN (
            SELECT e.score,
                   c.credits
              FROM enrollments e
              JOIN courses c
                ON c.course_id = e.course_id
             WHERE e.student_id = p_student_id
               AND e.score IS NOT NULL
        ) LOOP
            v_total_pts  := v_total_pts + (reg_queries_pkg.fn_score_to_grade_points(r.score) * r.credits);
            v_total_cred := v_total_cred + r.credits;
        END LOOP;

        IF v_total_cred > 0 THEN
            v_gpa := ROUND(v_total_pts / v_total_cred, 2);
        ELSE
            v_gpa := 0;
        END IF;

        SELECT COUNT(*)
          INTO v_has_gpa_col
          FROM user_tab_columns
         WHERE table_name = 'STUDENTS'
           AND column_name = 'GPA';

        IF v_has_gpa_col > 0 THEN
            EXECUTE IMMEDIATE 'UPDATE students SET gpa = :1 WHERE student_id = :2'
                USING v_gpa, p_student_id;
        END IF;

        pr_log_event(
            reg_constants_pkg.c_log_gpa_update,
            p_student_id,
            NULL,
            'Calculated GPA ' || TO_CHAR(v_gpa, '0.00') ||
            ' (' || v_total_cred || ' graded credits)'
        );
    END pr_recalculate_gpa;

    
    PROCEDURE pr_recalculate_all_gpas IS
    BEGIN
        FOR s IN (
            SELECT student_id
              FROM students
             ORDER BY student_id
        ) LOOP
            pr_recalculate_gpa(s.student_id);
        END LOOP;
    END pr_recalculate_all_gpas;

END reg_actions_pkg;
/
