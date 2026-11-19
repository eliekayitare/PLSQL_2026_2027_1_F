-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

    -- enroll by course ID
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2);

    -- enroll by course code, e.g. 'CS202'
    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2);

    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
                           p_message       OUT VARCHAR2);

    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;

END registrar_pkg;
/
CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- ===========================================
    -- PRIVATE session state (lives only in this session's memory)
    -- ===========================================
    g_enrolled        NUMBER := 0;   -- students enrolled
    g_rejected        NUMBER := 0;   -- enrollments rejected
    g_scores_saved    NUMBER := 0;   -- scores saved
    g_scores_rejected NUMBER := 0;   -- scores rejected
    g_gpa_updated     NUMBER := 0;   -- GPAs updated

    g_session_start   TIMESTAMP;              -- set in the initialization section
    g_semester        courses.semester%TYPE;  -- set in the initialization section

    -- -------------------------------------------
    -- log_action  (PRIVATE)
    -- Purpose : write one row to REGISTRAR_LOG
    -- Params  : p_action, p_student_id, p_course_id, p_details
    -- Rules   : R8 (log everything), R9 (no COMMIT)
    -- -------------------------------------------
    PROCEDURE log_action(p_action     VARCHAR2,
                         p_student_id NUMBER,
                         p_course_id  NUMBER,
                         p_details    VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
                p_course_id, SUBSTR(p_details, 1, 400));
    END log_action;

    -- -------------------------------------------
    -- can_enroll  (PRIVATE)
    -- Purpose : check if a student may enroll in a course
    -- Params  : p_student_id, p_course_id
    -- Returns : 'OK' or the first failing rule
    -- Rules   : R1, R2, R3, R4
    -- -------------------------------------------
    FUNCTION can_enroll(p_student_id NUMBER,
                        p_course_id  NUMBER) RETURN VARCHAR2 IS
        v_status students.status%TYPE;
        v_gpa    students.gpa%TYPE;
        v_code   courses.course_code%TYPE;
        v_count  NUMBER;
        v_level  NUMBER;
    BEGIN
        -- 1. does the student exist?
        BEGIN
            SELECT status, gpa INTO v_status, v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- 2. is the student Active? (R1)
        IF NVL(v_status, 'x') <> reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- 3. does the course exist?
        BEGIN
            SELECT course_code INTO v_code
            FROM courses
            WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. already enrolled? (R2)
        SELECT COUNT(*) INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id  = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. any seats left? (R3)
        IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. 500-level course needs GPA >= 3.0 (R4)
        v_level := TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+'));   -- 'CS501' -> 501

        IF v_level >= reg_constants_pkg.c_level_500
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- ===========================================
    -- PUBLIC routines (placeholders - filled in next steps)
    -- ===========================================
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2) IS
    BEGIN
        p_message := 'not built yet';
    END enroll_student;

    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2) IS
    BEGIN
        p_message := 'not built yet';
    END enroll_student;

    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
                           p_message       OUT VARCHAR2) IS
    BEGIN
        p_message := 'not built yet';
    END record_score;

    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
    BEGIN
        NULL;
    END recalculate_gpa;

    PROCEDURE print_session_summary IS
    BEGIN
        NULL;
    END print_session_summary;

    PROCEDURE reset_session IS
    BEGIN
        NULL;
    END reset_session;

END registrar_pkg;
/
