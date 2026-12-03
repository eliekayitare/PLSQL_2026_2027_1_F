-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 3: REGISTRAR PACKAGE
-- Public interface contains exactly the required procedures.

CREATE OR REPLACE PACKAGE registrar_pkg AS
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_id   IN NUMBER,
                             p_message     OUT VARCHAR2);
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_code IN VARCHAR2,
                             p_message     OUT VARCHAR2);
    PROCEDURE record_score(p_enrollment_id IN NUMBER,
                           p_score         IN NUMBER,
                           p_message       OUT VARCHAR2);
    PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);
    PROCEDURE print_session_summary;
    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS
    -- Private session state. Package variables persist for this database session.
    g_session_started TIMESTAMP := SYSTIMESTAMP;
    g_current_semester COURSES.semester%TYPE;
    g_enrolled NUMBER := 0;
    g_enroll_rejected NUMBER := 0;
    g_scores_saved NUMBER := 0;
    g_scores_rejected NUMBER := 0;
    g_gpas_updated NUMBER := 0;

    -- Private helper: write a row to REGISTRAR_LOG (R8).
    PROCEDURE log_action(p_action IN VARCHAR2,
                         p_student_id IN NUMBER,
                         p_course_id IN NUMBER,
                         p_details IN VARCHAR2) IS
    BEGIN
        INSERT INTO REGISTRAR_LOG(log_id, action, student_id, course_id, details)
        VALUES (REGISTRAR_LOG_SEQ.NEXTVAL, p_action, p_student_id, p_course_id,
                SUBSTR(p_details, 1, 400));
    END log_action;

    -- Private helper: return the first enrollment rule failure (R1-R4).
    FUNCTION can_enroll(p_student_id IN NUMBER,
                        p_course_id IN NUMBER) RETURN VARCHAR2 IS
        v_status STUDENTS.status%TYPE;
        v_course_code COURSES.course_code%TYPE;
        v_count NUMBER;
    BEGIN
        BEGIN
            SELECT status INTO v_status
            FROM STUDENTS WHERE student_id = p_student_id;
        EXCEPTION WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
        END;

        IF v_status <> reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        BEGIN
            SELECT course_code INTO v_course_code
            FROM COURSES WHERE course_id = p_course_id;
        EXCEPTION WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
        END;

        SELECT COUNT(*) INTO v_count
        FROM ENROLLMENTS
        WHERE student_id = p_student_id AND course_id = p_course_id;
        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        IF SUBSTR(v_course_code, 3, 1) = '5' THEN
            SELECT gpa INTO v_count
            FROM STUDENTS WHERE student_id = p_student_id;
            IF v_count < reg_constants_pkg.c_500_gpa_min THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Public overload 1: enrollment by numeric course ID.
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_id IN NUMBER,
                             p_message OUT VARCHAR2) IS
        v_reason VARCHAR2(50);
        v_name VARCHAR2(120);
        v_code COURSES.course_code%TYPE;
        v_enrollment_id NUMBER;
    BEGIN
        v_reason := can_enroll(p_student_id, p_course_id);
        IF v_reason <> 'OK' THEN
            p_message := 'Rejected: ' || v_reason;
            g_enroll_rejected := g_enroll_rejected + 1;
            log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
                       p_course_id, p_message);
            RETURN;
        END IF;

        SELECT course_code INTO v_code FROM COURSES WHERE course_id = p_course_id;
        v_name := reg_util_pkg.student_name(p_student_id);

        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_enrollment_id
        FROM ENROLLMENTS;

        INSERT INTO ENROLLMENTS(enrollment_id, student_id, course_id,
                                enrollment_date, status, score, grade)
        VALUES (v_enrollment_id, p_student_id, p_course_id,
                SYSDATE, reg_constants_pkg.c_enrollment_active, NULL, NULL);

        p_message := 'Enrolled: ' || v_name || ' in ' || v_code ||
                     ' (' || NVL(g_current_semester, 'Current semester') || ')';
        g_enrolled := g_enrolled + 1;
        log_action(reg_constants_pkg.c_log_enroll, p_student_id, p_course_id, p_message);
    EXCEPTION
        WHEN OTHERS THEN
            p_message := 'Rejected: ' || SQLERRM;
            g_enroll_rejected := g_enroll_rejected + 1;
            log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
                       p_course_id, p_message);
    END enroll_student;

    -- Public overload 2: resolve course code, then call overload 1.
    PROCEDURE enroll_student(p_student_id IN NUMBER,
                             p_course_code IN VARCHAR2,
                             p_message OUT VARCHAR2) IS
        v_course_id NUMBER;
    BEGIN
        BEGIN
            SELECT course_id INTO v_course_id
            FROM COURSES
            WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));
        EXCEPTION WHEN NO_DATA_FOUND THEN
            p_message := 'Rejected: COURSE NOT FOUND';
            g_enroll_rejected := g_enroll_rejected + 1;
            log_action(reg_constants_pkg.c_log_enroll_rejected, p_student_id,
                       NULL, p_message);
            RETURN;
        END;
        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- Public procedure: validate, round, store score and calculated letter grade (R5/R6).
    PROCEDURE record_score(p_enrollment_id IN NUMBER,
                           p_score IN NUMBER,
                           p_message OUT VARCHAR2) IS
        v_student_id NUMBER;
        v_course_id NUMBER;
        v_rounded NUMBER;
        v_grade VARCHAR2(2);
    BEGIN
        SELECT student_id, course_id INTO v_student_id, v_course_id
        FROM ENROLLMENTS WHERE enrollment_id = p_enrollment_id;

        IF p_score IS NULL OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            p_message := 'Rejected: SCORE MUST BE BETWEEN 0 AND 100';
            g_scores_rejected := g_scores_rejected + 1;
            log_action(reg_constants_pkg.c_log_score_rejected, v_student_id,
                       v_course_id, p_message);
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_rounded);

        UPDATE ENROLLMENTS
        SET score = v_rounded, grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || TO_CHAR(v_rounded) || ' (' || v_grade || ')';
        g_scores_saved := g_scores_saved + 1;
        log_action(reg_constants_pkg.c_log_score, v_student_id, v_course_id, p_message);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_message := 'Rejected: ENROLLMENT NOT FOUND';
            g_scores_rejected := g_scores_rejected + 1;
            log_action(reg_constants_pkg.c_log_score_rejected, NULL, NULL, p_message);
    END record_score;

    -- Public procedure: GPA = average of graded scores / 25, capped at 4.00 (R7).
    PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                              p_old_gpa OUT NUMBER,
                              p_new_gpa OUT NUMBER) IS
        v_average NUMBER;
        v_count NUMBER;
    BEGIN
        SELECT gpa INTO p_old_gpa
        FROM STUDENTS WHERE student_id = p_student_id;

        SELECT COUNT(*), AVG(score)
        INTO v_count, v_average
        FROM ENROLLMENTS
        WHERE student_id = p_student_id AND score IS NOT NULL;

        IF v_count = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := LEAST(reg_constants_pkg.c_gpa_max,
                           ROUND(v_average / reg_constants_pkg.c_gpa_divisor, 2));

        UPDATE STUDENTS SET gpa = p_new_gpa WHERE student_id = p_student_id;
        IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN
            g_gpas_updated := g_gpas_updated + 1;
            log_action(reg_constants_pkg.c_log_gpa_update, p_student_id, NULL,
                       'GPA changed from ' || p_old_gpa || ' to ' || p_new_gpa);
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
    END recalculate_gpa;

    -- Print current-session counters; no database writes.
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Session started: ' || TO_CHAR(g_session_started, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Enrolled: ' || g_enrolled);
        DBMS_OUTPUT.PUT_LINE('Rejected: ' || g_enroll_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved: ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected: ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates: ' || g_gpas_updated);
    END print_session_summary;

    -- Reset counters only; session start time remains unchanged.
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled := 0;
        g_enroll_rejected := 0;
        g_scores_saved := 0;
        g_scores_rejected := 0;
        g_gpas_updated := 0;
    END reset_session;

BEGIN
    -- Package initialization executes once per database session on first reference.
    SELECT MIN(semester) INTO g_current_semester FROM COURSES;
    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || NVL(g_current_semester, 'semester not set'));
END registrar_pkg;
/

SHOW ERRORS PACKAGE registrar_pkg;
SHOW ERRORS PACKAGE BODY registrar_pkg;

-- README question 2 guidance:
-- Initialization runs the first time this package is referenced in a session.
-- It does not run again for subsequent calls in that same session. A new database
-- session gets a fresh package instance and runs initialization again.
