-- ============================================================================
-- SCRIPT: 04_registrar_pkg.sql
-- PHASE : Phase 3 - Private routines, session state and initialization
-- ============================================================================

-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2);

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

    -- ------------------------------------------------------------------------
    -- Private session state (one copy per database session)
    -- ------------------------------------------------------------------------
    g_enrolled        NUMBER := 0;   -- students enrolled
    g_rejected        NUMBER := 0;   -- enrollments rejected
    g_scores_saved    NUMBER := 0;   -- scores saved
    g_scores_rejected NUMBER := 0;   -- scores rejected
    g_gpa_updates     NUMBER := 0;   -- GPAs updated
    g_session_start   TIMESTAMP WITH TIME ZONE;
    g_semester        courses.semester%TYPE;

    -- ========================================================================
    -- PROCEDURE: log_action (private)
    -- Purpose  : writes one row to REGISTRAR_LOG
    -- Params   : p_action     IN VARCHAR2 (one of the c_act_ constants)
    --            p_student_id IN NUMBER
    --            p_course_id  IN NUMBER
    --            p_details    IN VARCHAR2
    -- Rules    : R8, R9 (no COMMIT)
    -- ========================================================================
    PROCEDURE log_action(p_action     IN VARCHAR2,
                         p_student_id IN NUMBER,
                         p_course_id  IN NUMBER,
                         p_details    IN VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
        VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
                SUBSTR(p_details, 1, 400));
    END log_action;

    -- ========================================================================
    -- FUNCTION: can_enroll (private)
    -- Purpose : checks if a student may enroll in a course
    -- Params  : p_student_id IN NUMBER, p_course_id IN NUMBER
    -- Returns : 'OK' or the first failing rule, in this order:
    --           STUDENT NOT FOUND, STUDENT NOT ACTIVE, COURSE NOT FOUND,
    --           ALREADY ENROLLED, COURSE FULL, GPA TOO LOW
    -- Rules   : R1, R2, R3, R4
    -- ========================================================================
    FUNCTION can_enroll(p_student_id IN NUMBER,
                        p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_status      students.status%TYPE;
        v_gpa         students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_count       NUMBER;
        v_level       NUMBER;
    BEGIN
        -- student must exist
        BEGIN
            SELECT status, gpa
              INTO v_status, v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        -- R1: student must be Active
        IF v_status IS NULL OR v_status <> reg_constants_pkg.c_student_active THEN
            RETURN 'STUDENT NOT ACTIVE';
        END IF;

        -- course must exist
        BEGIN
            SELECT course_code
              INTO v_course_code
              FROM courses
             WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- R2: no double enrollment
        SELECT COUNT(*)
          INTO v_count
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id  = p_course_id;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- R3: course capacity
        IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- R4: 500-level courses need a minimum GPA
        -- the level is taken from the number in the code (CS501 -> 501 -> 500)
        v_level := TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_course_code, '[0-9]+')), -2);

        IF v_level = reg_constants_pkg.c_restricted_level THEN
            IF v_gpa IS NULL OR v_gpa < reg_constants_pkg.c_min_gpa_restricted THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- ========================================================================
    -- PROCEDURE: enroll_student (version 1, by course ID)
    -- Purpose  : enrolls a student if can_enroll returns 'OK',
    --            otherwise logs the rejection
    -- Params   : p_student_id IN NUMBER, p_course_id IN NUMBER,
    --            p_message OUT VARCHAR2
    -- Rules    : R1, R2, R3, R4, R8, R9
    -- ========================================================================
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2) IS
        v_result      VARCHAR2(50);
        v_course_code courses.course_code%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result = 'OK' THEN
            INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, grade, score, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    SYSDATE, NULL, NULL, reg_constants_pkg.c_enroll_active);

            SELECT course_code
              INTO v_course_code
              FROM courses
             WHERE course_id = p_course_id;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_course_code || ' (' || g_semester || ')';

            log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
            g_enrolled := g_enrolled + 1;
        ELSE
            p_message := 'Rejected: ' || v_result;

            log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, v_result);
            g_rejected := g_rejected + 1;
        END IF;
    END enroll_student;

    -- ========================================================================
    -- PROCEDURE: enroll_student (version 2, by course code)
    -- Purpose  : finds the course_id from the code, then calls version 1
    --            so the enrollment logic exists only once
    -- Params   : p_student_id IN NUMBER, p_course_code IN VARCHAR2,
    --            p_message OUT VARCHAR2
    -- Rules    : R1-R4 (through version 1), R8, R9
    -- ========================================================================
    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
              INTO v_course_id
              FROM courses
             WHERE course_code = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                           'COURSE NOT FOUND (' || p_course_code || ')');
                g_rejected := g_rejected + 1;
                RETURN;
        END;

        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- ========================================================================
    -- PROCEDURE: record_score
    -- Purpose  : checks the score, rounds it to 0.5, saves score and grade
    -- Params   : p_enrollment_id IN NUMBER, p_score IN NUMBER,
    --            p_message OUT VARCHAR2
    -- Rules    : R5, R6, R8, R9
    -- ========================================================================
    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
                           p_message       OUT VARCHAR2) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_new_score  NUMBER;
        v_grade      VARCHAR2(2);
    BEGIN
        -- find the enrollment first
        BEGIN
            SELECT student_id, course_id, score
              INTO v_student_id, v_course_id, v_old_score
              FROM enrollments
             WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                           'Enrollment ' || p_enrollment_id || ' not found');
                g_scores_rejected := g_scores_rejected + 1;
                RETURN;
        END;

        -- R5: score must be between 0 and 100
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            p_message := 'Rejected: score must be between '
                         || reg_constants_pkg.c_min_score || ' and '
                         || reg_constants_pkg.c_max_score || ', score unchanged';
            log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                       'Enrollment ' || p_enrollment_id || ': invalid score ' || NVL(TO_CHAR(p_score), 'NULL'));
            g_scores_rejected := g_scores_rejected + 1;
            RETURN;
        END IF;

        -- R5 and R6: round and get the letter
        v_new_score := reg_util_pkg.round_score(p_score);
        v_grade     := reg_util_pkg.letter_grade(v_new_score);

        UPDATE enrollments
           SET score = v_new_score,
               grade = v_grade
         WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || v_new_score || ' (' || v_grade || ')';

        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                   'Enrollment ' || p_enrollment_id || ': ' || NVL(TO_CHAR(v_old_score), 'NULL')
                   || ' -> ' || v_new_score || ' (' || v_grade || ')');
        g_scores_saved := g_scores_saved + 1;
    END record_score;

    -- ========================================================================
    -- PROCEDURE: recalculate_gpa
    -- Purpose  : GPA = average graded score / 25, 2 decimals, max 4.00;
    --            only when at least one course is graded
    -- Params   : p_student_id IN NUMBER,
    --            p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER
    --            (both NULL when the student does not exist)
    -- Rules    : R7, R8, R9
    -- ========================================================================
    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
        v_avg    NUMBER;
        v_graded NUMBER;
    BEGIN
        BEGIN
            SELECT gpa
              INTO p_old_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_old_gpa := NULL;
                p_new_gpa := NULL;
                RETURN;
        END;

        SELECT AVG(score), COUNT(score)
          INTO v_avg, v_graded
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        -- R7: no graded course, GPA stays the same
        IF v_graded = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
                           reg_constants_pkg.c_gpa_decimals);

        IF p_new_gpa > reg_constants_pkg.c_max_gpa THEN
            p_new_gpa := reg_constants_pkg.c_max_gpa;
        END IF;

        IF p_old_gpa IS NULL OR p_new_gpa <> p_old_gpa THEN
            UPDATE students
               SET gpa = p_new_gpa
             WHERE student_id = p_student_id;

            log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                       'GPA ' || NVL(TO_CHAR(p_old_gpa, 'FM0.00'), 'NULL')
                       || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
            g_gpa_updates := g_gpa_updates + 1;
        END IF;
    END recalculate_gpa;

    -- ========================================================================
    -- PROCEDURE: print_session_summary
    -- Purpose  : prints the session counters and when the session started
    -- Params   : none
    -- Rules    : reads package state only, writes nothing to the database
    -- ========================================================================
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('---------- Registrar session summary ----------');
        DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_session_start, 'DD-MON-YYYY HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Semester        : ' || g_semester);
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
        DBMS_OUTPUT.PUT_LINE('-----------------------------------------------');
    END print_session_summary;

    -- ========================================================================
    -- PROCEDURE: reset_session
    -- Purpose  : sets all session counters back to zero
    -- Params   : none
    -- ========================================================================
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled        := 0;
        g_rejected        := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updates     := 0;
    END reset_session;

-- ============================================================================
-- Initialization section: runs once per session, the first time the
-- package is used
-- ============================================================================
BEGIN
    g_session_start := SYSTIMESTAMP;

    SELECT MAX(semester)
      INTO g_semester
      FROM courses;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/

SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REGISTRAR_PKG';
