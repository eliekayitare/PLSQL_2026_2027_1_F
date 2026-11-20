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
    -- PUBLIC routines 
    -- ===========================================
        -- -------------------------------------------
    -- enroll_student (by course ID)
    -- Purpose : enroll a student after checking all rules
    -- Params  : p_student_id, p_course_id, p_message (OUT)
    -- Rules   : R1-R4 (via can_enroll), R8 (log), R9 (no COMMIT)
    -- -------------------------------------------
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2) IS
        v_result VARCHAR2(50);
        v_code   courses.course_code%TYPE;
    BEGIN
        v_result := can_enroll(p_student_id, p_course_id);

        IF v_result = 'OK' THEN
            INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                     enrollment_date, status)
            VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                    SYSDATE, reg_constants_pkg.c_enroll_active);

            SELECT course_code INTO v_code
            FROM courses
            WHERE course_id = p_course_id;

            p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                         || ' in ' || v_code || ' (' || g_semester || ')';

            log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
            g_enrolled := g_enrolled + 1;
        ELSE
            p_message := 'Rejected: ' || v_result;

            log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
            g_rejected := g_rejected + 1;
        END IF;
    END enroll_student;

    -- -------------------------------------------
    -- enroll_student (by course code)
    -- Purpose : find the course_id from the code, then call the ID version
    -- Params  : p_student_id, p_course_code, p_message (OUT)
    -- Rules   : same as the ID version (logic exists only once)
    -- -------------------------------------------
    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        -- find the course ID
        BEGIN
            SELECT course_id INTO v_course_id
            FROM courses
            WHERE course_code = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, NULL,
                           p_message || ' (code ' || p_course_code || ')');
                g_rejected := g_rejected + 1;
                RETURN;   -- stop here
        END;

        -- course found: let the ID version do all the work
        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- -------------------------------------------
    -- record_score
    -- Purpose : save a score and its letter grade
    -- Params  : p_enrollment_id, p_score, p_message (OUT)
    -- Rules   : R5 (0-100, round to 0.5), R6 (grade), R8 (log), R9
    -- -------------------------------------------
    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
                           p_message       OUT VARCHAR2) IS
        v_student_id enrollments.student_id%TYPE;
        v_course_id  enrollments.course_id%TYPE;
        v_old_score  enrollments.score%TYPE;
        v_new_score  NUMBER;
        v_grade      VARCHAR2(2);
    BEGIN
        -- 1. find the enrollment
        BEGIN
            SELECT student_id, course_id, score
            INTO v_student_id, v_course_id, v_old_score
            FROM enrollments
            WHERE enrollment_id = p_enrollment_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
                           p_message || ' (id ' || p_enrollment_id || ')');
                g_scores_rejected := g_scores_rejected + 1;
                RETURN;
        END;

        -- 2. check the range (R5)
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN

            p_message := 'Rejected: score must be between '
                         || reg_constants_pkg.c_score_min || ' and '
                         || reg_constants_pkg.c_score_max;
            log_action(reg_constants_pkg.c_act_score_rejected, v_student_id, v_course_id,
                       p_message || ' (given ' || p_score || ')');
            g_scores_rejected := g_scores_rejected + 1;
            RETURN;
        END IF;

        -- 3. round, grade and save (R5, R6)
        v_new_score := reg_util_pkg.round_score(p_score);
        v_grade     := reg_util_pkg.letter_grade(v_new_score);

        UPDATE enrollments
        SET score = v_new_score,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || v_new_score || ' (' || v_grade || ')';

        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id,
                   p_message || ' - old score: ' || NVL(TO_CHAR(v_old_score), 'none'));
        g_scores_saved := g_scores_saved + 1;
    END record_score;

    -- -------------------------------------------
    -- recalculate_gpa
    -- Purpose : recalculate a student's GPA from graded scores
    -- Params  : p_student_id, p_old_gpa (OUT), p_new_gpa (OUT)
    -- Rules   : R7 (avg/25, 2 decimals, max 4.00, only if graded),
    --           R8 (log), R9
    -- -------------------------------------------
    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
        v_avg    NUMBER;
        v_graded NUMBER;
    BEGIN
        -- 1. current GPA (student must exist)
        BEGIN
            SELECT gpa INTO p_old_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_old_gpa := NULL;
                p_new_gpa := NULL;
                RETURN;
        END;

        -- 2. average of the graded scores
        SELECT AVG(score), COUNT(score)
        INTO v_avg, v_graded
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL;

        -- 3. nothing graded -> keep the old GPA (R7)
        IF v_graded = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        -- 4. new GPA, never above the maximum (R7)
        p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor,
                                 reg_constants_pkg.c_gpa_decimals),
                           reg_constants_pkg.c_gpa_max);

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
                   'GPA ' || TO_CHAR(p_old_gpa, 'FM0.00')
                   || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00'));
        g_gpa_updated := g_gpa_updated + 1;
    END recalculate_gpa;

       -- -------------------------------------------
    -- print_session_summary
    -- Purpose : show what happened in this session
    -- Params  : none
    -- Rules   : reads the private counters only (no DB writes)
    -- -------------------------------------------
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('===== Registrar session summary =====');
        DBMS_OUTPUT.PUT_LINE('Session started : '
                             || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updated);
    END print_session_summary;

    -- -------------------------------------------
    -- reset_session
    -- Purpose : set all session counters back to zero
    -- Params  : none
    -- -------------------------------------------
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled        := 0;
        g_rejected        := 0;
        g_scores_saved    := 0;
        g_scores_rejected := 0;
        g_gpa_updated     := 0;
        DBMS_OUTPUT.PUT_LINE('Session counters reset.');
    END reset_session;
-- ===========================================
-- INITIALIZATION SECTION
-- Runs ONCE per session, the first time the package is used
-- ===========================================
BEGIN
    g_session_start := SYSTIMESTAMP;

    -- current semester (MAX gives one value, no TOO_MANY_ROWS error)
    SELECT MAX(semester) INTO g_semester
    FROM courses;

    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);

END registrar_pkg;
/


-- 1st call in this session
BEGIN
    registrar_pkg.print_session_summary;
END;
/
