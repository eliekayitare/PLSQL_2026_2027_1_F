-- ============================================================================


CREATE OR REPLACE PACKAGE reg_queries_pkg IS

    FUNCTION fn_student_full_name (
        p_student_id IN students.student_id%TYPE
    ) RETURN VARCHAR2;

    FUNCTION fn_seats_left (
        p_course_id IN courses.course_id%TYPE
    ) RETURN NUMBER;

    FUNCTION fn_active_credits (
        p_student_id IN students.student_id%TYPE
    ) RETURN NUMBER;

    FUNCTION fn_can_enroll (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE
    ) RETURN VARCHAR2;

    FUNCTION fn_score_to_grade_points (
        p_score IN enrollments.score%TYPE
    ) RETURN NUMBER;

    FUNCTION fn_score_to_letter (
        p_score IN enrollments.score%TYPE
    ) RETURN VARCHAR2;

    FUNCTION fn_student_tuition_rwf (
        p_student_id IN students.student_id%TYPE
    ) RETURN NUMBER;

    PROCEDURE pr_course_report (
        p_department IN VARCHAR2
    );

END reg_queries_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_queries_pkg IS

    FUNCTION fn_student_full_name (
        p_student_id IN students.student_id%TYPE
    ) RETURN VARCHAR2 IS
        v_full_name VARCHAR2(250);
    BEGIN
        SELECT first_name || ' ' || last_name
          INTO v_full_name
          FROM students
         WHERE student_id = p_student_id;

        RETURN v_full_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END fn_student_full_name;

    FUNCTION fn_seats_left (
        p_course_id IN courses.course_id%TYPE
    ) RETURN NUMBER IS
        v_capacity NUMBER;
        v_enrolled NUMBER;
    BEGIN
        SELECT reg_constants_pkg.c_default_course_capacity
          INTO v_capacity
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_enrolled
          FROM enrollments
         WHERE course_id = p_course_id
           AND UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

        RETURN GREATEST(v_capacity - v_enrolled, 0);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 0;
    END fn_seats_left;

    FUNCTION fn_active_credits (
        p_student_id IN students.student_id%TYPE
    ) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_credits
          FROM enrollments e
          JOIN courses c
            ON c.course_id = e.course_id
         WHERE e.student_id = p_student_id
           AND UPPER(e.status) = UPPER(reg_constants_pkg.c_status_active);

        RETURN NVL(v_credits, 0);
    END fn_active_credits;

    FUNCTION fn_can_enroll (
        p_student_id IN students.student_id%TYPE,
        p_course_id  IN courses.course_id%TYPE
    ) RETURN VARCHAR2 IS
        v_dummy      NUMBER;
        v_seats      NUMBER;
        v_cur_cred   NUMBER;
        v_add_cred   NUMBER;
        v_dup_cnt    NUMBER;
    BEGIN
        SELECT 1
          INTO v_dummy
          FROM students
         WHERE student_id = p_student_id;

        SELECT credits
          INTO v_add_cred
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_dup_cnt
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id = p_course_id
           AND UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

        IF v_dup_cnt > 0 THEN
            RETURN 'NO: Already enrolled';
        END IF;

        v_seats := fn_seats_left(p_course_id);
        IF v_seats <= 0 THEN
            RETURN 'NO: Course full';
        END IF;

        v_cur_cred := fn_active_credits(p_student_id);
        IF (v_cur_cred + v_add_cred) > reg_constants_pkg.c_max_credits_per_semester THEN
            RETURN 'NO: Exceeds credit limit (' || reg_constants_pkg.c_max_credits_per_semester || ')';
        END IF;

        RETURN 'YES';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'NO: Student or course not found';
    END fn_can_enroll;

    FUNCTION fn_score_to_grade_points (
        p_score IN enrollments.score%TYPE
    ) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= reg_constants_pkg.c_grade_a_min THEN
            RETURN reg_constants_pkg.c_gpa_a;
        ELSIF p_score >= reg_constants_pkg.c_grade_b_min THEN
            RETURN reg_constants_pkg.c_gpa_b;
        ELSIF p_score >= reg_constants_pkg.c_grade_c_min THEN
            RETURN reg_constants_pkg.c_gpa_c;
        ELSIF p_score >= reg_constants_pkg.c_grade_d_min THEN
            RETURN reg_constants_pkg.c_gpa_d;
        ELSE
            RETURN reg_constants_pkg.c_gpa_f;
        END IF;
    END fn_score_to_grade_points;

    FUNCTION fn_score_to_letter (
        p_score IN enrollments.score%TYPE
    ) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN 'UNGRADED';
        ELSIF p_score >= reg_constants_pkg.c_grade_a_min THEN
            RETURN 'A';
        ELSIF p_score >= reg_constants_pkg.c_grade_b_min THEN
            RETURN 'B';
        ELSIF p_score >= reg_constants_pkg.c_grade_c_min THEN
            RETURN 'C';
        ELSIF p_score >= reg_constants_pkg.c_grade_d_min THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END fn_score_to_letter;

    FUNCTION fn_student_tuition_rwf (
        p_student_id IN students.student_id%TYPE
    ) RETURN NUMBER IS
    BEGIN
        RETURN fn_active_credits(p_student_id) * reg_constants_pkg.c_tuition_per_credit_rwf;
    END fn_student_tuition_rwf;

    PROCEDURE pr_course_report (
        p_department IN VARCHAR2
    ) IS
        v_count NUMBER := 0;
        v_cap   NUMBER := reg_constants_pkg.c_default_course_capacity;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Course Report: ' || NVL(p_department, 'ALL') || ' ===');
        FOR r IN (
            SELECT c.course_id,
                   c.course_code,
                   c.course_name,
                   c.credits,
                   COUNT(CASE WHEN UPPER(e.status) = UPPER(reg_constants_pkg.c_status_active) THEN 1 END) AS active_cnt
              FROM courses c
              LEFT JOIN enrollments e
                     ON e.course_id = c.course_id
             WHERE p_department IS NULL
                OR UPPER(c.department) = UPPER(p_department)
                OR UPPER(c.department) LIKE '%' || UPPER(p_department) || '%'
             GROUP BY c.course_id, c.course_code, c.course_name, c.credits
             ORDER BY c.course_code
        ) LOOP
            v_count := v_count + 1;
            DBMS_OUTPUT.PUT_LINE(
                '  [' || r.course_code || '] ' || r.course_name ||
                ' | Credits: ' || r.credits ||
                ' | Active: ' || r.active_cnt || '/' || v_cap ||
                ' | Seats Left: ' || GREATEST(v_cap - r.active_cnt, 0)
            );
        END LOOP;

        IF v_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('  No courses found for department: ' || NVL(p_department, 'NULL'));
        END IF;
    END pr_course_report;

END reg_queries_pkg;
/


SET SERVEROUTPUT ON SIZE UNLIMITED
SELECT reg_queries_pkg.fn_student_full_name(1001) AS student_1001,
       reg_queries_pkg.fn_active_credits(1001) AS credits_1001,
       reg_queries_pkg.fn_student_tuition_rwf(1001) AS tuition_1001
  FROM dual;

BEGIN
    reg_queries_pkg.pr_course_report('Computer Science');
END;
/