-- ============================================================================
-- PACKAGE: registrar_pkg
-- Purpose: Core transactional routines for student enrollment, score recording,
--          GPA recalculation, and session-level activity tracking (R1-R9).
-- Public : enroll_student (2 versions), record_score, recalculate_gpa,
--          print_session_summary, reset_session
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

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
                              p_message    OUT VARCHAR2,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER);

    PROCEDURE print_session_summary;
    PROCEDURE reset_session;
END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

    -- Private package state variables (persisted for duration of session)
    g_session_start     TIMESTAMP;
    g_current_semester  VARCHAR2(30);
    g_enrolled_cnt      NUMBER := 0;
    g_enroll_rej_cnt    NUMBER := 0;
    g_scores_saved_cnt  NUMBER := 0;
    g_scores_rej_cnt    NUMBER := 0;
    g_gpa_updated_cnt   NUMBER := 0;

    -- Purpose: Private audit logging routine (R8); never issues COMMIT/ROLLBACK (R9)
    -- Parameters: p_action, p_student_id, p_course_id, p_details
    -- Rules: R8, R9
    PROCEDURE log_action(p_action     IN VARCHAR2,
                         p_student_id IN NUMBER,
                         p_course_id  IN NUMBER,
                         p_details    IN VARCHAR2) IS
    BEGIN
        INSERT INTO registrar_log (
            log_id, action, student_id, course_id, details
        ) VALUES (
            registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, SUBSTR(p_details, 1, 400)
        );
    END log_action;

    -- Purpose: Private eligibility validator checking rules R1-R4 in strict order
    -- Parameters: p_student_id (IN NUMBER), p_course_id (IN NUMBER)
    -- Rules: R1, R2, R3, R4
    FUNCTION can_enroll(p_student_id IN NUMBER,
                        p_course_id  IN NUMBER) RETURN VARCHAR2 IS
        v_stu_status  students.status%TYPE;
        v_stu_gpa     students.gpa%TYPE;
        v_course_code courses.course_code%TYPE;
        v_dup_count   NUMBER;
        v_seats       NUMBER;
    BEGIN
        -- 1 & 2. Check student existence and Active status (R1)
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

        -- 3. Check course existence
        BEGIN
            SELECT course_code
              INTO v_course_code
              FROM courses
             WHERE course_id = p_course_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'COURSE NOT FOUND';
        END;

        -- 4. Check duplicate enrollment (R2)
        SELECT COUNT(*)
          INTO v_dup_count
          FROM enrollments
         WHERE student_id = p_student_id
           AND course_id  = p_course_id
           AND status     = reg_constants_pkg.c_status_active;

        IF v_dup_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        -- 5. Check seat capacity (R3)
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        -- 6. Check 500-level GPA requirement (R4)
        IF REGEXP_LIKE(v_course_code, '^[A-Za-z]+5[0-9]{2}') THEN
            IF NVL(v_stu_gpa, 0) < reg_constants_pkg.c_500_level_min_gpa THEN
                RETURN 'GPA TOO LOW';
            END IF;
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Purpose: Enroll a student using numeric course_id (R1-R4, R8, R9)
    -- Parameters: p_student_id (IN), p_course_id (IN), p_message (OUT)
    -- Rules: R1, R2, R3, R4, R8, R9
    PROCEDURE enroll_student(p_student_id IN  NUMBER,
                             p_course_id  IN  NUMBER,
                             p_message    OUT VARCHAR2) IS
        v_check       VARCHAR2(50);
        v_course_code courses.course_code%TYPE;
        v_semester    VARCHAR2(30);
        v_stu_name    VARCHAR2(120);
        v_new_enr_id  NUMBER;
    BEGIN
        v_check := can_enroll(p_student_id, p_course_id);

        IF v_check <> 'OK' THEN
            p_message := 'Rejected: ' || v_check;
            g_enroll_rej_cnt := g_enroll_rej_cnt + 1;
            log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        SELECT course_code, NVL(semester, g_current_semester)
          INTO v_course_code, v_semester
          FROM courses
         WHERE course_id = p_course_id;

        v_stu_name := reg_util_pkg.student_name(p_student_id);

        -- Generate next enrollment_id safely (handles tables with or without identity/sequence)
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_new_enr_id FROM enrollments;

        INSERT INTO enrollments (
            enrollment_id, student_id, course_id, enrollment_date, status
        ) VALUES (
            v_new_enr_id, p_student_id, p_course_id, SYSDATE, reg_constants_pkg.c_status_active
        );

        p_message := 'Enrolled: ' || v_stu_name || ' in ' || v_course_code || ' (' || v_semester || ')';
        g_enrolled_cnt := g_enrolled_cnt + 1;
        log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
    END enroll_student;

    -- Purpose: Enroll a student using course_code; delegates to course_id version
    -- Parameters: p_student_id (IN), p_course_code (IN), p_message (OUT)
    -- Rules: R1-R4, R8, R9
    PROCEDURE enroll_student(p_student_id  IN  NUMBER,
                             p_course_code IN  VARCHAR2,
                             p_message     OUT VARCHAR2) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        BEGIN
            SELECT course_id
              INTO v_course_id
              FROM courses
             WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                g_enroll_rej_cnt := g_enroll_rej_cnt + 1;
                log_action(reg_constants_pkg.c_act_enroll_rej, p_student_id, NULL,
                           p_message || ' (' || p_course_code || ')');
                RETURN;
        END;

        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- Purpose: Validate, round, and save a student's score and letter grade (R5, R6, R8, R9)
    -- Parameters: p_enrollment_id (IN), p_score (IN), p_message (OUT)
    -- Rules: R5, R6, R8, R9
    PROCEDURE record_score(p_enrollment_id IN  NUMBER,
                           p_score         IN  NUMBER,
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
                p_message := 'Rejected: ENROLLMENT NOT FOUND';
                g_scores_rej_cnt := g_scores_rej_cnt + 1;
                log_action(reg_constants_pkg.c_act_score_rej, NULL, NULL, p_message);
                RETURN;
        END;

        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_min_score
           OR p_score > reg_constants_pkg.c_max_score THEN
            p_message := 'Rejected: SCORE OUT OF RANGE';
            g_scores_rej_cnt := g_scores_rej_cnt + 1;
            log_action(reg_constants_pkg.c_act_score_rej, v_student_id, v_course_id,
                       p_message || ' (' || NVL(TO_CHAR(p_score), 'NULL') || ')');
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade   := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
           SET score = v_rounded,
               grade = v_grade
         WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_grade || ')';
        g_scores_saved_cnt := g_scores_saved_cnt + 1;
        log_action(reg_constants_pkg.c_act_score, v_student_id, v_course_id, p_message);
    END record_score;

    -- Purpose: Recalculate and update student GPA if at least one course is graded (R7, R8, R9)
    -- Parameters: p_student_id (IN), p_message (OUT), p_old_gpa (OUT), p_new_gpa (OUT)
    -- Rules: R7, R8, R9
    PROCEDURE recalculate_gpa(p_student_id IN  NUMBER,
                              p_message    OUT VARCHAR2,
                              p_old_gpa    OUT NUMBER,
                              p_new_gpa    OUT NUMBER) IS
        v_graded_count NUMBER;
        v_avg_score    NUMBER;
        v_calc_gpa     NUMBER;
    BEGIN
        SELECT gpa
          INTO p_old_gpa
          FROM students
         WHERE student_id = p_student_id;

        SELECT COUNT(score), AVG(score)
          INTO v_graded_count, v_avg_score
          FROM enrollments
         WHERE student_id = p_student_id
           AND score IS NOT NULL;

        IF v_graded_count = 0 THEN
            p_new_gpa := p_old_gpa;
            p_message := 'GPA unchanged: no graded courses';
            RETURN;
        END IF;

        v_calc_gpa := LEAST(
            ROUND(v_avg_score / reg_constants_pkg.c_gpa_divisor, 2),
            reg_constants_pkg.c_gpa_max
        );

        UPDATE students
           SET gpa = v_calc_gpa
         WHERE student_id = p_student_id;

        p_new_gpa := v_calc_gpa;
        p_message := 'GPA updated: ' || TO_CHAR(NVL(p_old_gpa, 0), 'FM0.00')
                     || ' -> ' || TO_CHAR(p_new_gpa, 'FM0.00');
        g_gpa_updated_cnt := g_gpa_updated_cnt + 1;
        log_action(reg_constants_pkg.c_act_gpa_upd, p_student_id, NULL, p_message);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;
            p_new_gpa := NULL;
            p_message := 'Rejected: STUDENT NOT FOUND';
    END recalculate_gpa;

    -- Purpose: Display current session counters and session initialization timestamp
    -- Parameters: None
    -- Rules: Session state reporting
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('--- Registrar Session Summary ---');
        DBMS_OUTPUT.PUT_LINE('Session started : ' || TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
        DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled_cnt);
        DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_enroll_rej_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved_cnt);
        DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rej_cnt);
        DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updated_cnt);
        DBMS_OUTPUT.PUT_LINE('---------------------------------');
    END print_session_summary;

    -- Purpose: Reset all session counters back to zero
    -- Parameters: None
    -- Rules: Session state management
    PROCEDURE reset_session IS
    BEGIN
        g_enrolled_cnt     := 0;
        g_enroll_rej_cnt   := 0;
        g_scores_saved_cnt := 0;
        g_scores_rej_cnt   := 0;
        g_gpa_updated_cnt  := 0;
    END reset_session;

-- Package Initialization Section (runs once per session on first package reference)
BEGIN
    g_session_start := SYSTIMESTAMP;
    BEGIN
        SELECT semester
          INTO g_current_semester
          FROM courses
         WHERE semester IS NOT NULL
           AND ROWNUM = 1;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_current_semester := 'Current Semester';
    END;
    DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/