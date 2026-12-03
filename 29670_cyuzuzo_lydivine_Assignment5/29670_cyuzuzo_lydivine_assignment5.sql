-- =============================================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

SET SERVEROUTPUT ON;

-- =============================================================================
-- PHASE 0.2: BASELINE QUERIES & OBJECT DISCOVERY
-- =============================================================================

-- PHASE 0.2: QUERY 1 - TUITION BASELINE
-- Student: Cyuzuzo Lydivine | ID: 29670
-- Purpose: Calculate tuition for students 1001-1010
-- Rule: R10
-- =============================================================================
SELECT s.student_id, s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS active_enrollments,
       COUNT(e.enrollment_id) AS active_enrollments,
       NVL(SUM(c.credits), 0) AS total_credits,
       NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e ON s.student_id = e.student_id AND e.status = 'Active'
LEFT JOIN courses c ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- TASK 0.2 (B): GRADE DISTRIBUTION
-- Purpose: Count A, B, C, D and F grades and ungraded enrollments
-- Rule: R6
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
SELECT c.course_code,
       SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS grade_A,
       SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS grade_B,
       SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS grade_C,
       SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS grade_D,
       SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS grade_F,
       SUM(CASE WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL THEN 1 ELSE 0 END) AS ungraded_enrollments
FROM courses c
LEFT JOIN enrollments e ON c.course_id = e.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_id, c.course_code
ORDER BY c.course_code;

-- TASK 0.2 (C): EXISTING PL/SQL OBJECTS
-- Purpose: Identify standalone functions and procedures before refactoring
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;


-- =============================================================================
-- PHASE 1: REG_CONSTANTS_PKG
-- Purpose: Centralize all business rule constants (R1, R4, R5, R6, R7, R10, Audit)
-- Author : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- -----------------------------------------
    -- R6: Letter grade lower boundaries
    -- -----------------------------------------
    c_grade_a           CONSTANT NUMBER(5,2) := 90;
    c_grade_b           CONSTANT NUMBER(5,2) := 80;
    c_grade_c           CONSTANT NUMBER(5,2) := 70;
    c_grade_d           CONSTANT NUMBER(5,2) := 60;

    -- Minimum score required to pass
    c_pass_mark         CONSTANT NUMBER(5,2) := 60;

    -- -----------------------------------------
    -- R5: Score validation and rounding
    -- -----------------------------------------
    c_score_min         CONSTANT NUMBER(5,2) := 0;
    c_score_max         CONSTANT NUMBER(5,2) := 100;
    c_score_round_step  CONSTANT NUMBER(3,1) := 0.5;

    -- -----------------------------------------
    -- R7: GPA calculation rules
    -- -----------------------------------------
    c_gpa_divisor       CONSTANT NUMBER(5,2) := 25;
    c_gpa_max           CONSTANT NUMBER(3,2) := 4.00;

    -- -----------------------------------------
    -- R4: 500-level course eligibility
    -- -----------------------------------------
    c_500_level_min_gpa CONSTANT NUMBER(3,2) := 3.00;

    -- -----------------------------------------
    -- R10: Tuition calculation
    -- -----------------------------------------
    c_tuition_per_credit CONSTANT NUMBER(10,2) := 150000;

    -- -----------------------------------------
    -- R1 and R10: Status values
    -- -----------------------------------------
    c_student_status_active
        CONSTANT VARCHAR2(20) := 'Active';

    c_enrollment_status_active
        CONSTANT VARCHAR2(20) := 'Active';

    -- -----------------------------------------
    -- Audit log action codes
    -- -----------------------------------------
    c_log_action_enroll
        CONSTANT VARCHAR2(30) := 'ENROLL';

    c_log_action_enroll_rejected
        CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';

    c_log_action_score
        CONSTANT VARCHAR2(30) := 'SCORE';

    c_log_action_score_rejected
        CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';

    c_log_action_gpa_update
        CONSTANT VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/

-- Phase 1 Verification Queries
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';

SELECT line, position, text
FROM user_errors
WHERE name = 'REG_CONSTANTS_PKG'
ORDER BY sequence;


-- =============================================================================
-- PHASE 2: REG_UTIL_PKG
-- Purpose : Provide shared utility functions and overloaded functions
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

-- PACKAGE SPECIFICATION
CREATE OR REPLACE PACKAGE reg_util_pkg AS
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

-- PACKAGE BODY
CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= reg_constants_pkg.c_grade_a THEN
            RETURN 'A';
        ELSIF p_score >= reg_constants_pkg.c_grade_b THEN
            RETURN 'B';
        ELSIF p_score >= reg_constants_pkg.c_grade_c THEN
            RETURN 'C';
        ELSIF p_score >= reg_constants_pkg.c_grade_d THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END letter_grade;

    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN ROUND(p_score / reg_constants_pkg.c_score_round_step) * reg_constants_pkg.c_score_round_step;
    END round_score;

    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first_name students.first_name%TYPE;
        v_last_name  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
        INTO v_first_name, v_last_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN student_name(v_first_name, v_last_name);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END student_name;

    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(p_first_name || ' ' || p_last_name);
    END student_name;

    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max_capacity courses.max_capacity%TYPE;
        v_enrolled     NUMBER;
    BEGIN
        SELECT max_capacity
        INTO v_max_capacity
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_status_active;

        RETURN v_max_capacity - v_enrolled;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(course_code) = UPPER(p_course_code);

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;
        RETURN 'RWF ' || TRIM(TO_CHAR(p_amount, '999,999,999,990'));
    END format_rwf;

END reg_util_pkg;
/

-- PHASE 2: TEST ALL REG_UTIL_PKG FUNCTIONS
-- Purpose : Verify all public functions in SQL
-- Student : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
WITH sample_data AS (
    SELECT s.student_id, s.first_name, s.last_name,
           c.course_id, c.course_code, c.credits, e.score
    FROM students s
    JOIN enrollments e ON s.student_id = e.student_id
    JOIN courses c ON e.course_id = c.course_id
    WHERE e.score IS NOT NULL AND ROWNUM = 1
)
SELECT student_id, course_code, score,
       reg_util_pkg.letter_grade(score) AS letter_grade,
       reg_util_pkg.round_score(score) AS rounded_score,
       reg_util_pkg.student_name(student_id) AS name_using_id,
       reg_util_pkg.student_name(first_name, last_name) AS name_using_parts,
       reg_util_pkg.seats_left(course_id) AS seats_by_id,
       reg_util_pkg.seats_left(course_code) AS seats_by_code,
       reg_util_pkg.format_rwf(credits * 150000) AS formatted_tuition
FROM sample_data;


-- =============================================================================
-- PHASE 3: REGISTRAR_PKG
-- Purpose : Manage enrollment, scores, GPA and registrar session operations
-- Public  : enroll_student (2 versions), record_score, recalculate_gpa,
--           print_session_summary, reset_session
-- Author  : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

-- PACKAGE SPECIFICATION
CREATE OR REPLACE PACKAGE registrar_pkg AS

    -- PROCEDURE: enroll_student (Version 1)
    -- Purpose : Enroll a student using course ID
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_message    OUT VARCHAR2
    );

    -- PROCEDURE: enroll_student (Version 2)
    -- Purpose : Enroll a student using course code
    PROCEDURE enroll_student(
        p_student_id  IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message     OUT VARCHAR2
    );

    -- PROCEDURE: record_score
    -- Purpose : Validate, round, record score and update GPA
    PROCEDURE record_score(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_score      IN NUMBER,
        p_message    OUT VARCHAR2
    );

    -- PROCEDURE: recalculate_gpa
    -- Purpose : Recalculate student GPA from active enrollments
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER
    );

    -- PROCEDURE: print_session_summary
    -- Purpose : Display session counters for registrar operations
    PROCEDURE print_session_summary;

    -- PROCEDURE: reset_session
    -- Purpose : Reset session counters to zero
    PROCEDURE reset_session;

END registrar_pkg;
/

-- PACKAGE BODY
CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private package state variables for session tracking
    g_enrollments_count NUMBER := 0;
    g_rejections_count  NUMBER := 0;
    g_scores_count      NUMBER := 0;

    -- Private helper: log_event
    PROCEDURE log_event(
        p_action     IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_details    IN VARCHAR2
    ) IS
    BEGIN
        pr_log_action(
            p_action     => p_action,
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => p_details
        );
    END log_event;

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_student_status students.status%TYPE;
        v_student_gpa    students.gpa%TYPE;
        v_course_code    courses.course_code%TYPE;
        v_seats          NUMBER;
        v_existing       NUMBER;
    BEGIN
        -- Validate student exists and is Active (R1)
        SELECT status, NVL(gpa, 0)
        INTO v_student_status, v_student_gpa
        FROM students
        WHERE student_id = p_student_id;

        IF v_student_status <> reg_constants_pkg.c_student_status_active THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Enrollment rejected: Student is not Active.';
            log_event(reg_constants_pkg.c_log_action_enroll_rejected, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        -- Validate course exists
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        -- R4: 500-level course eligibility check
        IF REGEXP_LIKE(v_course_code, '5[0-9]{2}$')
           AND v_student_gpa < reg_constants_pkg.c_500_level_min_gpa THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Enrollment rejected: GPA below 3.00 for 500-level course.';
            log_event(reg_constants_pkg.c_log_action_enroll_rejected, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        -- Duplicate active enrollment check
        SELECT COUNT(*)
        INTO v_existing
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_status_active;

        IF v_existing > 0 THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Enrollment rejected: Student already enrolled in course.';
            log_event(reg_constants_pkg.c_log_action_enroll_rejected, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        -- Seat availability check
        v_seats := reg_util_pkg.seats_left(p_course_id);
        IF v_seats <= 0 THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Enrollment rejected: Course is full.';
            log_event(reg_constants_pkg.c_log_action_enroll_rejected, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        -- Insert enrollment record
        INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, reg_constants_pkg.c_enrollment_status_active);

        g_enrollments_count := g_enrollments_count + 1;
        p_message := 'Student ' || p_student_id || ' successfully enrolled in ' || v_course_code || '.';
        log_event(reg_constants_pkg.c_log_action_enroll, p_student_id, p_course_id, p_message);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Enrollment rejected: Student or course not found.';
            log_event(reg_constants_pkg.c_log_action_enroll_rejected, p_student_id, p_course_id, p_message);
    END enroll_student;

    -- PROCEDURE: enroll_student (Version 2 - by course_code)
    PROCEDURE enroll_student(
        p_student_id  IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message     OUT VARCHAR2
    ) IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(course_code) = UPPER(p_course_code);

        enroll_student(
            p_student_id => p_student_id,
            p_course_id  => v_course_id,
            p_message    => p_message
        );
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Enrollment rejected: Course code ' || p_course_code || ' not found.';
            log_event(reg_constants_pkg.c_log_action_enroll_rejected, p_student_id, NULL, p_message);
    END enroll_student;

    -- PROCEDURE: recalculate_gpa
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER
    ) IS
        v_old_gpa        students.gpa%TYPE;
        v_new_gpa        NUMBER(3,2);
        v_weighted_sum   NUMBER := 0;
        v_total_credits  NUMBER := 0;
    BEGIN
        SELECT gpa
        INTO v_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT NVL(SUM((e.score / reg_constants_pkg.c_gpa_divisor) * c.credits), 0),
               NVL(SUM(c.credits), 0)
        INTO v_weighted_sum, v_total_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_status_active
          AND e.score IS NOT NULL;

        IF v_total_credits > 0 THEN
            v_new_gpa := LEAST(ROUND(v_weighted_sum / v_total_credits, 2), reg_constants_pkg.c_gpa_max);
        ELSE
            v_new_gpa := NULL;
        END IF;

        UPDATE students
        SET gpa = v_new_gpa
        WHERE student_id = p_student_id;

        log_event(
            reg_constants_pkg.c_log_action_gpa_update,
            p_student_id,
            NULL,
            'Old GPA: ' || NVL(TO_CHAR(v_old_gpa), 'NULL') || ', New GPA: ' || NVL(TO_CHAR(v_new_gpa), 'NULL')
        );
    END recalculate_gpa;

    -- PROCEDURE: record_score
    PROCEDURE record_score(
        p_student_id IN NUMBER,
        p_course_id  IN NUMBER,
        p_score      IN NUMBER,
        p_message    OUT VARCHAR2
    ) IS
        v_old_score     enrollments.score%TYPE;
        v_rounded_score NUMBER;
        v_grade         VARCHAR2(2);
    BEGIN
        -- R5: Validate score boundaries
        IF p_score IS NULL
           OR p_score < reg_constants_pkg.c_score_min
           OR p_score > reg_constants_pkg.c_score_max THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Invalid score: ' || NVL(TO_CHAR(p_score), 'NULL');
            log_event(reg_constants_pkg.c_log_action_score_rejected, p_student_id, p_course_id, p_message);
            RETURN;
        END IF;

        SELECT score
        INTO v_old_score
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_status_active;

        v_rounded_score := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_rounded_score);

        UPDATE enrollments
        SET score = v_rounded_score
        WHERE student_id = p_student_id
          AND course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_status_active;

        g_scores_count := g_scores_count + 1;
        p_message := 'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
                     ', New score: ' || TO_CHAR(v_rounded_score) ||
                     ', Grade: ' || v_grade;

        log_event(reg_constants_pkg.c_log_action_score, p_student_id, p_course_id, p_message);

        recalculate_gpa(p_student_id);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            g_rejections_count := g_rejections_count + 1;
            p_message := 'Score rejected: Active enrollment not found.';
            log_event(reg_constants_pkg.c_log_action_score_rejected, p_student_id, p_course_id, p_message);
    END record_score;

    -- PROCEDURE: print_session_summary
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('====================================');
        DBMS_OUTPUT.PUT_LINE('REGISTRAR SESSION SUMMARY');
        DBMS_OUTPUT.PUT_LINE('====================================');
        DBMS_OUTPUT.PUT_LINE('Successful Enrollments : ' || g_enrollments_count);
        DBMS_OUTPUT.PUT_LINE('Scores Recorded        : ' || g_scores_count);
        DBMS_OUTPUT.PUT_LINE('Rejected Operations    : ' || g_rejections_count);
        DBMS_OUTPUT.PUT_LINE('====================================');
    END print_session_summary;

    -- PROCEDURE: reset_session
    PROCEDURE reset_session IS
    BEGIN
        g_enrollments_count := 0;
        g_scores_count      := 0;
        g_rejections_count  := 0;
    END reset_session;

END registrar_pkg;
/

-- PHASE 3B & 3D & 3E & 3F: VERIFICATION QUERIES
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';

-- PHASE 3D: RETRIEVE PACKAGE SPECIFICATION
SELECT line, text
FROM user_source
WHERE name = 'REGISTRAR_PKG' AND type = 'PACKAGE'
ORDER BY line;

-- PHASE 3E: VERIFY STUDENTS AND AUDIT TABLES
DESC STUDENTS;
DESC REGISTRAR_LOG;
SELECT * FROM REGISTRAR_LOG FETCH FIRST 5 ROWS ONLY;

-- PHASE 3E: SEQUENCE AND PROCEDURE CHECK
SELECT sequence_name FROM user_sequences
WHERE sequence_name IN ('ENROLLMENT_SEQ', 'REGISTRAR_LOG_SEQ');

SELECT object_name, object_type, status FROM user_objects
WHERE object_name IN ('PR_LOG_ACTION', 'REGISTRAR_PKG')
ORDER BY object_type;

-- PHASE 3F: INSPECT AUDIT PROCEDURE
SELECT argument_name, position, in_out, data_type
FROM user_arguments
WHERE object_name = 'PR_LOG_ACTION'
  AND package_name IS NULL
ORDER BY sequence;


-- =============================================================================
-- PHASE 4: REPORT_PKG
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

-- PHASE 4.1: REPORT_PKG SPECIFICATION
CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

-- PHASE 4.1: REPORT_PKG BODY
CREATE OR REPLACE PACKAGE BODY report_pkg AS

    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_full_name     VARCHAR2(100);
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;
    BEGIN
        SELECT reg_util_pkg.student_name(first_name, last_name), gpa
        INTO v_full_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('Student: ' || v_full_name);
        DBMS_OUTPUT.PUT_LINE('Student ID: ' || p_student_id);
        DBMS_OUTPUT.PUT_LINE('------------------------------------');
        DBMS_OUTPUT.PUT_LINE('COURSE DETAILS');
        DBMS_OUTPUT.PUT_LINE('------------------------------------');

        FOR rec IN (
            SELECT c.course_code, c.course_name, c.credits, e.score
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
              AND e.status = reg_constants_pkg.c_enrollment_status_active
            ORDER BY c.course_code
        ) LOOP
            v_total_credits := v_total_credits + rec.credits;
            DBMS_OUTPUT.PUT_LINE(
                'Course: ' || rec.course_code ||
                ' | Name: ' || rec.course_name ||
                ' | Credits: ' || rec.credits
            );
            DBMS_OUTPUT.PUT_LINE(
                'Score: ' || NVL(TO_CHAR(rec.score), 'Not graded') ||
                ' | Grade: ' || NVL(reg_util_pkg.letter_grade(rec.score), 'N/A')
            );
        END LOOP;

        v_tuition := tuition_for_credits(v_total_credits);

        DBMS_OUTPUT.PUT_LINE('------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA: ' || NVL(TO_CHAR(v_gpa, 'FM0.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(v_tuition));
    END student_transcript;

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        v_a        NUMBER;
        v_b        NUMBER;
        v_c        NUMBER;
        v_d        NUMBER;
        v_f        NUMBER;
        v_ungraded NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('COURSE REPORT');
        DBMS_OUTPUT.PUT_LINE('Department: ' || NVL(p_department, 'All Departments'));
        DBMS_OUTPUT.PUT_LINE('====================================');

        FOR rec IN (
            SELECT course_id, course_code, course_name, department
            FROM courses
            WHERE p_department IS NULL OR department = p_department
            ORDER BY course_code
        ) LOOP
            SELECT
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_a THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_b AND score < reg_constants_pkg.c_grade_a THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_c AND score < reg_constants_pkg.c_grade_b THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score >= reg_constants_pkg.c_grade_d AND score < reg_constants_pkg.c_grade_c THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN score < reg_constants_pkg.c_grade_d THEN 1 ELSE 0 END), 0),
                NVL(SUM(CASE WHEN enrollment_id IS NOT NULL AND score IS NULL THEN 1 ELSE 0 END), 0)
            INTO v_a, v_b, v_c, v_d, v_f, v_ungraded
            FROM enrollments
            WHERE course_id = rec.course_id;

            DBMS_OUTPUT.PUT_LINE('------------------------------------');
            DBMS_OUTPUT.PUT_LINE('Course: ' || rec.course_code || ' - ' || rec.course_name);
            DBMS_OUTPUT.PUT_LINE('Department: ' || rec.department);
            DBMS_OUTPUT.PUT_LINE('Seats Left: ' || reg_util_pkg.seats_left(rec.course_id));
            DBMS_OUTPUT.PUT_LINE('Grade Distribution:');
            IF v_a > 0 THEN DBMS_OUTPUT.PUT_LINE('A: ' || v_a); END IF;
            IF v_b > 0 THEN DBMS_OUTPUT.PUT_LINE('B: ' || v_b); END IF;
            IF v_c > 0 THEN DBMS_OUTPUT.PUT_LINE('C: ' || v_c); END IF;
            IF v_d > 0 THEN DBMS_OUTPUT.PUT_LINE('D: ' || v_d); END IF;
            IF v_f > 0 THEN DBMS_OUTPUT.PUT_LINE('F: ' || v_f); END IF;
            IF v_ungraded > 0 THEN DBMS_OUTPUT.PUT_LINE('Not graded: ' || v_ungraded); END IF;
        END LOOP;

        DBMS_OUTPUT.PUT_LINE('====================================');
    END course_report;

END report_pkg;
/

-- PHASE 4.2: TEST STUDENT TRANSCRIPT
SET SERVEROUTPUT ON;
BEGIN
    report_pkg.student_transcript(1001);
END;
/

-- PHASE 4.3: TEST COURSE REPORT
BEGIN
    report_pkg.course_report('Computer Science');
END;
/


-- =============================================================================
-- PHASE 5: FINAL VERIFICATION & VALIDATION
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

-- PHASE 5.1: INSPECT REG_CONSTANTS_PKG SOURCE
SELECT line, text
FROM user_source
WHERE name = 'REG_CONSTANTS_PKG' AND type = 'PACKAGE'
ORDER BY line;

-- PHASE 5.2: VERIFY ALL PACKAGES & PACKAGE BODIES ARE VALID
SELECT object_name, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
  AND object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REPORT_PKG', 'REGISTRAR_PKG')
ORDER BY object_name, object_type;
