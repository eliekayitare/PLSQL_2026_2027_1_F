-- PACKAGE: registrar_pkg
-- Purpose: Core enrollment, scoring, GPA calculation, and session state tracking (R1-R9)
-- Public : enroll_student (2 versions), record_score, recalculate_gpa,
--          print_session_summary, reset_session
-- Author : Tuyumvire Elissa | ID: 29736

SET SERVEROUTPUT ON SIZE UNLIMITED;

CREATE OR REPLACE PACKAGE registrar_pkg IS
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_id  IN NUMBER,
                             p_message    OUT VARCHAR2);

    PROCEDURE enroll_student(p_student_id  IN NUMBER,
                             p_course_code IN VARCHAR2,
                             p_message     OUT VARCHAR2);

    PROCEDURE record_score(p_enrollment_id IN NUMBER,
                           p_score         IN NUMBER,
                           p_message       OUT VARCHAR2);

    PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                              p_message    OUT VARCHAR2,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);

    PROCEDURE print_session_summary;
    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- Private session state variables (stored in session PGA memory, not in DB tables)
    g_enrolled_cnt     NUMBER := 0;
    g_rejected_cnt     NUMBER := 0;
    g_score_saved_cnt  NUMBER := 0;
    g_score_rej_cnt    NUMBER := 0;
    g_gpa_upd_cnt      NUMBER := 0;
    g_session_start    TIMESTAMP;
    g_current_semester courses.semester%TYPE;

    -- Private | Purpose: Write one audit row to REGISTRAR_LOG | Rule: R8
    PROCEDURE log_action(p_action     IN VARCHAR2,
                         p_student_id IN NUMBER,
                         p_course_id  IN NUMBER,
                         p_details    IN VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
    END log_action;

    -- Private | Purpose: Check enrollment rules in exact order | Rules: R1-R4
    FUNCTION can_enroll(p_student_id IN NUMBER,
                        p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_stu_status  students.status%TYPE;
        v_stu_gpa     students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_dup_cnt     NUMBER := 0;
    BEGIN
        BEGIN
            SELECT status, gpa
              INTO v_stu_status, v_stu_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF v_stu_status <> reg_constants_pkg.c_status_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        BEGIN
            SELECT course_code
              INTO v_course_code
              FROM courses
             WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        SELECT COUNT(*)
          INTO v_dup_cnt
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id = p_course_id
           AND status = reg_constants_pkg.c_status_active;

        IF v_dup_cnt > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        IF NVL(reg_util_pkg.seats_left(p_course_id), 0) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        IF SUBSTR(REGEXP_REPLACE(v_course_code, '[^0-9]', ''), 1, 1) = '5'
           AND NVL(v_stu_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Public | Purpose: Enroll student by course_id | Params: p_student_id, p_course_id, p_message | Rules: R1-R4, R8, R9
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_id  IN NUMBER,
                             p_message    OUT VARCHAR2) IS
        v_check       VARCHAR2(50);
        v_course_code courses.course_code%TYPE;
        v_semester    courses.semester%TYPE;
        v_new_id      enrollments.enrollment_id%TYPE;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check <> 'OK' THEN
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: ' || v_check;
            log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        SELECT course_code, semester
          INTO v_course_code, v_semester
          FROM courses
         WHERE course_id = p_course_id;

        SELECT NVL(MAX(enrollment_id), 0) + 1
          INTO v_new_id
          FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
        VALUES (v_new_id, p_student_id, p_course_id, reg_constants_pkg.c_status_active);

        g_enrolled_cnt := g_enrolled_cnt + 1;
        p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id) ||
                     ' in ' || v_course_code || ' (' || NVL(v_semester, g_current_semester) || ')';
        log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
    END enroll_student;

    -- Public | Purpose: Enroll student by course_code | Params: p_student_id, p_course_code, p_message | Rules: R1-R4, R8, R9
    PROCEDURE enroll_student(p_student_id  IN NUMBER,
                             p_course_code IN VARCHAR2,
                             p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        registrar_pkg.enroll_student(p_student_id, v_course_id, p_message);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_rejected_cnt := g_rejected_cnt + 1;
            p_message := 'Rejected: COURSE NOT FOUND';
            log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, NULL,
                       p_message || ' (' || p_course_code || ')');
    END enroll_student;

    -- Public | Purpose: Validate, round, and save score | Params: p_enrollment_id, p_score, p_message | Rules: R5, R6, R8, R9
    PROCEDURE record_score(p_enrollment_id IN NUMBER,
                           p_score         IN NUMBER,
                           p_message       OUT VARCHAR2) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_rounded    NUMBER;
        v_grade      VARCHAR2(2);
    BEGIN
        BEGIN
            SELECT student_id, course_id
              INTO v_student_id, v_course_id
              FROM enrollments
             WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                g_score_rej_cnt := g_score_rej_cnt + 1;
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                log_action(reg_constants_pkg.c_act_score_rej, NULL, NULL, p_message);
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            g_score_rej_cnt := g_score_rej_cnt + 1;
            p_message := 'Rejected: SCORE OUT OF RANGE (' || NVL(TO_CHAR(p_score), 'NULL') || ')';
            log_action(reg_constants_pkg.c_act_score_rej, v_student_id, v_course_id, p_message);
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
           SET score = v_rounded,
               grade = v_grade
         WHERE enrollment_id = p_enrollment_id;

        g_score_saved_cnt := g_score_saved_cnt + 1;
        p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id, p_message);
    END record_score;

    -- Public | Purpose: Recalculate student GPA | Params: p_student_id, p_message, p_old_gpa, p_new_gpa | Rules: R7, R8, R9
    PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                              p_message    OUT VARCHAR2,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
        v_graded_cnt NUMBER := 0;
        v_avg_score  NUMBER;
    BEGIN
        SELECT gpa
          INTO p_old_gpa
          FROM students
         WHERE student_id = p_student_id;

        SELECT COUNT(score), AVG(score)
          INTO v_graded_cnt, v_avg_score
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        IF v_graded_cnt = 0 THEN
            p_new_gpa := p_old_gpa;
            p_message := 'No graded courses; GPA unchanged (' || TO_CHAR(NVL(p_old_gpa, 0), 'FM0.00') || ')';
            RETURN;
        END IF;

        p_new_gpa := LEAST(ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2),
                           reg_constants_pkg.c_max_gpa);

        UPDATE students
           SET gpa = p_new_gpa
         WHERE student_id = p_student_id;

        g_gpa_upd_cnt := g_gpa_upd_cnt + 1;
        p_message := 'GPA updated: ' || TO_CHAR(NVL(p_old_gpa, 0), 'FM0.00') ||
                     ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00');
        log_action(reg_constants_pkg.c_act_gpa, p_student_id, NULL, p_message);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
            p_message := 'Student not found';
    END recalculate_gpa;

    -- Public | Purpose: Print session counters and start time
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=== Registrar Session Summary (Started: ' ||
                             TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS') || ') ===');
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || g_enrolled_cnt ||
                             ', Rejected: ' || g_rejected_cnt ||
                             ', Scores saved: ' || g_score_saved_cnt ||
                             ', Scores rejected: ' || g_score_rej_cnt ||
                             ', GPA updates: ' || g_gpa_upd_cnt);
    END print_session_summary;

    -- Public | Purpose: Reset session counters to zero
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_cnt    := 0;
        g_rejected_cnt    := 0;
        g_score_saved_cnt := 0;
        g_score_rej_cnt   := 0;
        g_gpa_upd_cnt     := 0;
    END reset_session;

-- Package initialization block (runs once on first reference per session)
BEGIN
    g_session_start := SYSTIMESTAMP;

    SELECT semester
      INTO g_current_semester
      FROM courses
     WHERE semester IS NOT NULL
       AND ROWNUM = 1;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        g_current_semester := 'Current Semester';
        DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG';

BEGIN
    registrar_pkg.print_session_summary;
END;
/