Phase 0: Setup and SQL baseline

-- PHASE 0.1: REGISTRAR LOG SETUP

BEGIN
    DECLARE
        v_count NUMBER;
    BEGIN
        SELECT COUNT(*)
        INTO v_count
        FROM USER_TABLES
        WHERE TABLE_NAME = 'REGISTRAR_LOG';

        IF v_count = 0 THEN
            EXECUTE IMMEDIATE '
                CREATE TABLE REGISTRAR_LOG (
                    LOG_ID NUMBER PRIMARY KEY,
                    ACTION VARCHAR2(30) NOT NULL,
                    STUDENT_ID NUMBER,
                    COURSE_ID NUMBER,
                    DETAILS VARCHAR2(400),
                    LOGGED_BY VARCHAR2(128) DEFAULT USER,
                    LOGGED_AT DATE DEFAULT SYSDATE,
                    CONSTRAINT CK_REGISTRAR_ACTION CHECK (
                        ACTION IN (
                            ''ENROLL'',
                            ''ENROLL_REJECTED'',
                            ''SCORE'',
                            ''SCORE_REJECTED'',
                            ''GPA_UPDATE''
                        )
                    )
                )';
        END IF;
    END;

    DECLARE
        v_count NUMBER;
    BEGIN
        SELECT COUNT(*)
        INTO v_count
        FROM USER_SEQUENCES
        WHERE SEQUENCE_NAME = 'REGISTRAR_LOG_SEQ';

        IF v_count = 0 THEN
            EXECUTE IMMEDIATE '
                CREATE SEQUENCE REGISTRAR_LOG_SEQ
                START WITH 1 INCREMENT BY 1';
        END IF;
    END;
END;
/

0.2 Baseline queries

SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.enrollment_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
   AND e.status = 'Active'
LEFT JOIN courses c
    ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

Query 2: Grade distribution

SELECT
    c.course_code,
    SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS grade_a,
    SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS grade_b,
    SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS grade_c,
    SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS grade_d,
    SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS grade_f,
    SUM(CASE WHEN e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
WHERE UPPER(c.department) = 'COMPUTER SCIENCE'
GROUP BY c.course_code
ORDER BY c.course_code;


Query 3: Current functions and procedures

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

Phase 1: reg_constants_pkg


CREATE OR REPLACE PACKAGE reg_constants_pkg AS

    -- Grade boundaries
    c_grade_a NUMBER := 90;
    c_grade_b NUMBER := 80;
    c_grade_c NUMBER := 70;
    c_grade_d NUMBER := 60;

    -- Pass mark
    c_pass_mark NUMBER := 60;

    -- Score limits and rounding
    c_min_score NUMBER := 0;
    c_max_score NUMBER := 100;
    c_round_step NUMBER := 0.5;

    -- GPA values
    c_gpa_divisor NUMBER := 25;
    c_gpa_max NUMBER := 4;
    c_gpa_500_min NUMBER := 3.0;

    -- Tuition
    c_tuition_per_credit NUMBER := 150000;

    -- Status values
    c_student_active VARCHAR2(20) := 'Active';
    c_enrollment_active VARCHAR2(20) := 'Active';

    -- Log action names
    c_log_enroll VARCHAR2(30) := 'ENROLL';
    c_log_enroll_rejected VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score VARCHAR2(30) := 'SCORE';
    c_log_score_rejected VARCHAR2(30) := 'SCORE_REJECTED';
    c_log_gpa_update VARCHAR2(30) := 'GPA_UPDATE';

END reg_constants_pkg;
/
PHASE 2 – REG_UTIL_PKG

CREATE OR REPLACE PACKAGE reg_util_pkg AS

    FUNCTION letter_grade(p_score IN NUMBER)
    RETURN VARCHAR2;

    FUNCTION round_score(p_score IN NUMBER)
    RETURN NUMBER;

    FUNCTION student_name(p_student_id IN NUMBER)
    RETURN VARCHAR2;

    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2;

    FUNCTION seats_left(p_course_id IN NUMBER)
    RETURN NUMBER;

    FUNCTION seats_left(p_course_code IN VARCHAR2)
    RETURN NUMBER;

    FUNCTION format_rwf(p_amount IN NUMBER)
    RETURN VARCHAR2;

END reg_util_pkg;
/
Package body

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- Convert a score into a letter grade.
    FUNCTION letter_grade(p_score IN NUMBER)
    RETURN VARCHAR2 IS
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

    -- Round scores to the nearest 0.5.
    FUNCTION round_score(p_score IN NUMBER)
    RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(
            p_score / reg_constants_pkg.c_round_step
        ) * reg_constants_pkg.c_round_step;
    END round_score;

    -- Find a student's name using ID.
    FUNCTION student_name(p_student_id IN NUMBER)
    RETURN VARCHAR2 IS
        v_name VARCHAR2(200);
    BEGIN
        SELECT first_name || ' ' || last_name
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN v_name;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- Build a name using first and last names.
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(
            TRIM(p_first_name) || ' ' || TRIM(p_last_name)
        );
    END student_name;

    -- Find available seats using course ID.
    FUNCTION seats_left(p_course_id IN NUMBER)
    RETURN NUMBER IS
        v_max NUMBER;
        v_active NUMBER;
    BEGIN
        SELECT max_students
        INTO v_max
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_active
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_active;

        RETURN v_max - v_active;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Find available seats using course code.
    FUNCTION seats_left(p_course_code IN VARCHAR2)
    RETURN NUMBER IS
        v_course_id NUMBER;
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

    -- Format an amount in Rwandan francs.
    FUNCTION format_rwf(p_amount IN NUMBER)
    RETURN VARCHAR2 IS
    BEGIN
        RETURN 'RWF ' || TO_CHAR(
            p_amount,
            'FM999G999G999G999G990'
        );
    END format_rwf;

END reg_util_pkg;
/

PHASE 3 – REGISTRAR_PKG

CREATE OR REPLACE PACKAGE registrar_pkg AS

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    );

    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    );

    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    );

    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    );

    PROCEDURE print_session_summary;

    PROCEDURE reset_session;

END registrar_pkg;
/
3.2 and 3.3 Package body

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private session variables.
    v_enrolled NUMBER := 0;
    v_rejected NUMBER := 0;
    v_scores_saved NUMBER := 0;
    v_scores_rejected NUMBER := 0;
    v_gpas_updated NUMBER := 0;

    v_session_start TIMESTAMP;
    v_semester VARCHAR2(100);

    -- Check whether a student can enroll.
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER
    ) RETURN VARCHAR2 IS

        v_status VARCHAR2(30);
        v_gpa NUMBER;
        v_course_code VARCHAR2(30);
        v_count NUMBER;
        v_seats NUMBER;

    BEGIN
        BEGIN
            SELECT status, gpa
            INTO v_status, v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF v_status <> reg_constants_pkg.c_student_active THEN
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
        INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_active;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        v_seats := reg_util_pkg.seats_left(p_course_id);

        IF v_seats IS NULL OR v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        IF SUBSTR(v_course_code, 3, 1) = '5'
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_gpa_500_min THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Private logging procedure.
    PROCEDURE log_action(
        p_action IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_details IN VARCHAR2
    ) IS
    BEGIN
        INSERT INTO registrar_log(
            log_id, action, student_id,
            course_id, details
        )
        VALUES(
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details
        );
    END log_action;

    -- Enroll using course ID.
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    ) IS

        v_reason VARCHAR2(100);
        v_name VARCHAR2(200);
        v_code VARCHAR2(30);

    BEGIN
        v_reason := can_enroll(p_student_id, p_course_id);

        IF v_reason <> 'OK' THEN
            p_message := 'Rejected: ' || v_reason;
            v_rejected := v_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id, p_course_id, p_message
            );
            RETURN;
        END IF;

        SELECT first_name || ' ' || last_name
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        SELECT course_code
        INTO v_code
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments(
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        )
        VALUES(
            (SELECT NVL(MAX(enrollment_id),0)+1 FROM enrollments),
            p_student_id,
            p_course_id,
            SYSDATE,
            reg_constants_pkg.c_enrollment_active
        );

        p_message := 'Enrolled: ' || v_name ||
                     ' in ' || v_code ||
                     ' (' || v_semester || ')';

        v_enrolled := v_enrolled + 1;

        log_action(
            reg_constants_pkg.c_log_enroll,
            p_student_id, p_course_id, p_message
        );

    END enroll_student;

    -- Enroll using course code.
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    ) IS
        v_course_id NUMBER;
    BEGIN
        BEGIN
            SELECT course_id
            INTO v_course_id
            FROM courses
            WHERE UPPER(course_code) = UPPER(p_course_code);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                v_rejected := v_rejected + 1;

                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id, NULL, p_message
                );
                RETURN;
        END;

        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- Record a student's score.
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    ) IS
        v_student_id NUMBER;
        v_course_id NUMBER;
        v_rounded NUMBER;
        v_grade VARCHAR2(2);
    BEGIN
        IF p_score IS NULL OR
           p_score < reg_constants_pkg.c_min_score OR
           p_score > reg_constants_pkg.c_max_score THEN

            p_message := 'Rejected: INVALID SCORE';
            v_scores_rejected := v_scores_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                NULL, NULL, p_message
            );
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id
          AND status = reg_constants_pkg.c_enrollment_active;

        IF SQL%ROWCOUNT = 0 THEN
            p_message := 'Rejected: ENROLLMENT NOT FOUND';
            v_scores_rejected := v_scores_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                NULL, NULL, p_message
            );
            RETURN;
        END IF;

        SELECT student_id, course_id
        INTO v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' ||
                     TO_CHAR(v_rounded) ||
                     ' (' || v_grade || ')';

        v_scores_saved := v_scores_saved + 1;

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id, v_course_id, p_message
        );

    END record_score;

    -- Recalculate GPA using graded scores.
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    ) IS
        v_average NUMBER;
        v_count NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT COUNT(*), AVG(score)
        INTO v_count, v_average
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL
          AND status = reg_constants_pkg.c_enrollment_active;

        IF v_count = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := LEAST(
            ROUND(
                v_average / reg_constants_pkg.c_gpa_divisor,
                2
            ),
            reg_constants_pkg.c_gpa_max
        );

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        v_gpas_updated := v_gpas_updated + 1;

        log_action(
            reg_constants_pkg.c_log_gpa_update,
            p_student_id, NULL,
            'Old GPA: ' || p_old_gpa ||
            ', New GPA: ' || p_new_gpa
        );

    END recalculate_gpa;

    -- Print current session summary.
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Session started: ' ||
                             TO_CHAR(v_session_start));

        DBMS_OUTPUT.PUT_LINE('Students enrolled: ' || v_enrolled);
        DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || v_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved: ' || v_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected: ' || v_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPAs updated: ' || v_gpas_updated);
    END print_session_summary;

    -- Reset session counters.
    PROCEDURE reset_session IS
    BEGIN
        v_enrolled := 0;
        v_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;

        DBMS_OUTPUT.PUT_LINE('Session counters reset.');
    END reset_session;

    -- Package initialization section.
    BEGIN
        v_session_start := SYSTIMESTAMP;

        BEGIN
            SELECT MAX(semester)
            INTO v_semester
            FROM courses;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_semester := 'Unknown';
        END;

        DBMS_OUTPUT.PUT_LINE(
            'registrar_pkg loaded for ' || NVL(v_semester, 'Unknown')
        );

END registrar_pkg;
/

CREATE OR REPLACE PACKAGE BODY registrar_pkg AS

    -- Private session variables.
    v_enrolled NUMBER := 0;
    v_rejected NUMBER := 0;
    v_scores_saved NUMBER := 0;
    v_scores_rejected NUMBER := 0;
    v_gpas_updated NUMBER := 0;

    v_session_start TIMESTAMP;
    v_semester VARCHAR2(100);

    -- Check whether a student can enroll.
    FUNCTION can_enroll(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER
    ) RETURN VARCHAR2 IS

        v_status VARCHAR2(30);
        v_gpa NUMBER;
        v_course_code VARCHAR2(30);
        v_count NUMBER;
        v_seats NUMBER;

    BEGIN
        BEGIN
            SELECT status, gpa
            INTO v_status, v_gpa
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RETURN 'STUDENT NOT FOUND';
        END;

        IF v_status <> reg_constants_pkg.c_student_active THEN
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
        INTO v_count
        FROM enrollments
        WHERE student_id = p_student_id
          AND course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_active;

        IF v_count > 0 THEN
            RETURN 'ALREADY ENROLLED';
        END IF;

        v_seats := reg_util_pkg.seats_left(p_course_id);

        IF v_seats IS NULL OR v_seats <= 0 THEN
            RETURN 'COURSE FULL';
        END IF;

        IF SUBSTR(v_course_code, 3, 1) = '5'
           AND NVL(v_gpa, 0) < reg_constants_pkg.c_gpa_500_min THEN
            RETURN 'GPA TOO LOW';
        END IF;

        RETURN 'OK';
    END can_enroll;

    -- Private logging procedure.
    PROCEDURE log_action(
        p_action IN VARCHAR2,
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_details IN VARCHAR2
    ) IS
    BEGIN
        INSERT INTO registrar_log(
            log_id, action, student_id,
            course_id, details
        )
        VALUES(
            registrar_log_seq.NEXTVAL,
            p_action,
            p_student_id,
            p_course_id,
            p_details
        );
    END log_action;

    -- Enroll using course ID.
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    ) IS

        v_reason VARCHAR2(100);
        v_name VARCHAR2(200);
        v_code VARCHAR2(30);

    BEGIN
        v_reason := can_enroll(p_student_id, p_course_id);

        IF v_reason <> 'OK' THEN
            p_message := 'Rejected: ' || v_reason;
            v_rejected := v_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_enroll_rejected,
                p_student_id, p_course_id, p_message
            );
            RETURN;
        END IF;

        SELECT first_name || ' ' || last_name
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        SELECT course_code
        INTO v_code
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments(
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        )
        VALUES(
            (SELECT NVL(MAX(enrollment_id),0)+1 FROM enrollments),
            p_student_id,
            p_course_id,
            SYSDATE,
            reg_constants_pkg.c_enrollment_active
        );

        p_message := 'Enrolled: ' || v_name ||
                     ' in ' || v_code ||
                     ' (' || v_semester || ')';

        v_enrolled := v_enrolled + 1;

        log_action(
            reg_constants_pkg.c_log_enroll,
            p_student_id, p_course_id, p_message
        );

    END enroll_student;

    -- Enroll using course code.
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    ) IS
        v_course_id NUMBER;
    BEGIN
        BEGIN
            SELECT course_id
            INTO v_course_id
            FROM courses
            WHERE UPPER(course_code) = UPPER(p_course_code);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                p_message := 'Rejected: COURSE NOT FOUND';
                v_rejected := v_rejected + 1;

                log_action(
                    reg_constants_pkg.c_log_enroll_rejected,
                    p_student_id, NULL, p_message
                );
                RETURN;
        END;

        enroll_student(p_student_id, v_course_id, p_message);
    END enroll_student;

    -- Record a student's score.
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    ) IS
        v_student_id NUMBER;
        v_course_id NUMBER;
        v_rounded NUMBER;
        v_grade VARCHAR2(2);
    BEGIN
        IF p_score IS NULL OR
           p_score < reg_constants_pkg.c_min_score OR
           p_score > reg_constants_pkg.c_max_score THEN

            p_message := 'Rejected: INVALID SCORE';
            v_scores_rejected := v_scores_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                NULL, NULL, p_message
            );
            RETURN;
        END IF;

        v_rounded := reg_util_pkg.round_score(p_score);
        v_grade := reg_util_pkg.letter_grade(v_rounded);

        UPDATE enrollments
        SET score = v_rounded,
            grade = v_grade
        WHERE enrollment_id = p_enrollment_id
          AND status = reg_constants_pkg.c_enrollment_active;

        IF SQL%ROWCOUNT = 0 THEN
            p_message := 'Rejected: ENROLLMENT NOT FOUND';
            v_scores_rejected := v_scores_rejected + 1;

            log_action(
                reg_constants_pkg.c_log_score_rejected,
                NULL, NULL, p_message
            );
            RETURN;
        END IF;

        SELECT student_id, course_id
        INTO v_student_id, v_course_id
        FROM enrollments
        WHERE enrollment_id = p_enrollment_id;

        p_message := 'Score saved: ' ||
                     TO_CHAR(v_rounded) ||
                     ' (' || v_grade || ')';

        v_scores_saved := v_scores_saved + 1;

        log_action(
            reg_constants_pkg.c_log_score,
            v_student_id, v_course_id, p_message
        );

    END record_score;

    -- Recalculate GPA using graded scores.
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    ) IS
        v_average NUMBER;
        v_count NUMBER;
    BEGIN
        SELECT gpa
        INTO p_old_gpa
        FROM students
        WHERE student_id = p_student_id;

        SELECT COUNT(*), AVG(score)
        INTO v_count, v_average
        FROM enrollments
        WHERE student_id = p_student_id
          AND score IS NOT NULL
          AND status = reg_constants_pkg.c_enrollment_active;

        IF v_count = 0 THEN
            p_new_gpa := p_old_gpa;
            RETURN;
        END IF;

        p_new_gpa := LEAST(
            ROUND(
                v_average / reg_constants_pkg.c_gpa_divisor,
                2
            ),
            reg_constants_pkg.c_gpa_max
        );

        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        v_gpas_updated := v_gpas_updated + 1;

        log_action(
            reg_constants_pkg.c_log_gpa_update,
            p_student_id, NULL,
            'Old GPA: ' || p_old_gpa ||
            ', New GPA: ' || p_new_gpa
        );

    END recalculate_gpa;

    -- Print current session summary.
    PROCEDURE print_session_summary IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('Session started: ' ||
                             TO_CHAR(v_session_start));

        DBMS_OUTPUT.PUT_LINE('Students enrolled: ' || v_enrolled);
        DBMS_OUTPUT.PUT_LINE('Enrollments rejected: ' || v_rejected);
        DBMS_OUTPUT.PUT_LINE('Scores saved: ' || v_scores_saved);
        DBMS_OUTPUT.PUT_LINE('Scores rejected: ' || v_scores_rejected);
        DBMS_OUTPUT.PUT_LINE('GPAs updated: ' || v_gpas_updated);
    END print_session_summary;

    -- Reset session counters.
    PROCEDURE reset_session IS
    BEGIN
        v_enrolled := 0;
        v_rejected := 0;
        v_scores_saved := 0;
        v_scores_rejected := 0;
        v_gpas_updated := 0;

        DBMS_OUTPUT.PUT_LINE('Session counters reset.');
    END reset_session;

    -- Package initialization section.
    BEGIN
        v_session_start := SYSTIMESTAMP;

        BEGIN
            SELECT MAX(semester)
            INTO v_semester
            FROM courses;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_semester := 'Unknown';
        END;

        DBMS_OUTPUT.PUT_LINE(
            'registrar_pkg loaded for ' || NVL(v_semester, 'Unknown')
        );

END registrar_pkg;
/
PHASE 4 – REPORT_PKG

CREATE OR REPLACE PACKAGE report_pkg AS

    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

END report_pkg;
/
4.2 Package body

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- Calculate tuition from total credits.
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits,0) *
               reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- Calculate tuition for one student.
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credits),0)
        INTO v_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_enrollment_active;

        RETURN tuition_for_credits(v_credits);
    END tuition_for_student;

    -- Print one student's transcript.
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    ) IS
        v_name VARCHAR2(200);
        v_gpa NUMBER;
        v_credits NUMBER := 0;

        CURSOR transcript_cursor IS
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score,
                   e.grade
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;

    BEGIN
        SELECT first_name || ' ' || last_name, gpa
        INTO v_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('Student: ' || v_name);

        FOR r IN transcript_cursor LOOP

            DBMS_OUTPUT.PUT_LINE(
                r.course_code || ' - ' ||
                r.course_name || ' - Credits: ' ||
                r.credits || ' - Score: ' ||
                NVL(TO_CHAR(r.score),'Not graded') ||
                ' - Grade: ' ||
                NVL(r.grade,'Not graded')
            );

            v_credits := v_credits + r.credits;

        END LOOP;

        DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa);
        DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_credits);

        DBMS_OUTPUT.PUT_LINE(
            'Tuition: ' ||
            reg_util_pkg.format_rwf(
                tuition_for_credits(v_credits)
            )
        );

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student not found.');

    END student_transcript;

    -- Print course reports using an outer and inner cursor.
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    ) IS

        CURSOR course_cursor IS
            SELECT course_id, course_code,
                   course_name, department
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(p_department)
            ORDER BY course_code;

        CURSOR enrollment_cursor(p_id NUMBER) IS
            SELECT score
            FROM enrollments
            WHERE course_id = p_id
              AND status = reg_constants_pkg.c_enrollment_active;

        v_score NUMBER;
        v_a NUMBER;
        v_b NUMBER;
        v_c NUMBER;
        v_d NUMBER;
        v_f NUMBER;
        v_ungraded NUMBER;

    BEGIN
        FOR c IN course_cursor LOOP

            v_a := 0;
            v_b := 0;
            v_c := 0;
            v_d := 0;
            v_f := 0;
            v_ungraded := 0;

            DBMS_OUTPUT.PUT_LINE(
                'Course: ' || c.course_code ||
                ' - ' || c.course_name
            );

            DBMS_OUTPUT.PUT_LINE(
                'Department: ' || c.department
            );

            DBMS_OUTPUT.PUT_LINE(
                'Seats left: ' ||
                NVL(TO_CHAR(reg_util_pkg.seats_left(c.course_id)),
                    'Unknown')
            );

            OPEN enrollment_cursor(c.course_id);

            LOOP
                FETCH enrollment_cursor INTO v_score;
                EXIT WHEN enrollment_cursor%NOTFOUND;

                IF v_score IS NULL THEN
                    v_ungraded := v_ungraded + 1;
                ELSE
                    CASE reg_util_pkg.letter_grade(v_score)
                        WHEN 'A' THEN v_a := v_a + 1;
                        WHEN 'B' THEN v_b := v_b + 1;
                        WHEN 'C' THEN v_c := v_c + 1;
                        WHEN 'D' THEN v_d := v_d + 1;
                        WHEN 'F' THEN v_f := v_f + 1;
                    END CASE;
                END IF;

            END LOOP;

            CLOSE enrollment_cursor;

            DBMS_OUTPUT.PUT_LINE(
                'A: ' || v_a ||
                ' B: ' || v_b ||
                ' C: ' || v_c ||
                ' D: ' || v_d ||
                ' F: ' || v_f ||
                ' Ungraded: ' || v_ungraded
            );

        END LOOP;

    END course_report;

END report_pkg;
/
PHASE 5 – Integration Testing

SET SERVEROUTPUT ON;

-- Check package compilation.
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY object_name, object_type;

-- Prepare test conditions.
SAVEPOINT before_assignment_test;

UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

-- P1: Enroll student using course ID.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1010,103,v_message);
    DBMS_OUTPUT.PUT_LINE('P1: ' || v_message);
END;
/

-- P2: Duplicate enrollment.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1001,'CS101',v_message);
    DBMS_OUTPUT.PUT_LINE('P2: ' || v_message);
END;
/

-- P3: GPA too low.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1016,'CS501',v_message);
    DBMS_OUTPUT.PUT_LINE('P3: ' || v_message);
END;
/

-- P4: Student not active.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1049,104,v_message);
    DBMS_OUTPUT.PUT_LINE('P4: ' || v_message);
END;
/

-- P5: Course full.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1020,'ENG101',v_message);
    DBMS_OUTPUT.PUT_LINE('P5: ' || v_message);
END;
/

-- P6: Course not found.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.enroll_student(1030,'XX999',v_message);
    DBMS_OUTPUT.PUT_LINE('P6: ' || v_message);
END;
/

-- P7: Seats left.
BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'Seats by ID: ' || reg_util_pkg.seats_left(103)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Seats by code: ' || reg_util_pkg.seats_left('CS202')
    );
END;
/

-- P8: Record score.
DECLARE
    v_message VARCHAR2(4000);
    v_enrollment_id NUMBER;
BEGIN
    SELECT MAX(enrollment_id)
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    registrar_pkg.record_score(
        v_enrollment_id,87.3,v_message
    );

    DBMS_OUTPUT.PUT_LINE('P8: ' || v_message);
END;
/

-- P9: Invalid score.
DECLARE
    v_message VARCHAR2(4000);
BEGIN
    registrar_pkg.record_score(5,105,v_message);
    DBMS_OUTPUT.PUT_LINE('P9: ' || v_message);
END;
/

-- P10: Recalculate GPA.
DECLARE
    v_old NUMBER;
    v_new NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(1010,v_old,v_new);

    DBMS_OUTPUT.PUT_LINE(
        'P10: Old GPA = ' || v_old ||
        ', New GPA = ' || v_new
    );
END;
/

-- P11: Tuition.
SELECT
    report_pkg.tuition_for_student(1001) AS tuition_1001,
    report_pkg.tuition_for_student(1010) AS tuition_1010
FROM dual;

-- P12: Session summary.
BEGIN
    registrar_pkg.print_session_summary;
END;
/

-- P13: Reset session.
BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
END;
/

-- P14: Test private function.
-- This call is expected to produce a compilation error.
-- Keep it commented out after capturing the error separately.
-- BEGIN
--     DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010,103));
-- END;
-- /

-- P15: Roll back test data and log entries.
ROLLBACK;

-- Verify enrollment count.
SELECT COUNT(*) AS enrollment_count
FROM enrollments;

-- Verify test logs have been rolled back.
SELECT *
FROM registrar_log
ORDER BY log_id;

-- Session counters remain in package memory after ROLLBACK.
BEGIN
    registrar_pkg.print_session_summary;
END;
/

PHASE 5 – Package Management

-- List all four packages and their status.

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_type IN ('PACKAGE','PACKAGE BODY')
AND object_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY object_name, object_type;

-- Count source lines.

SELECT name,
       type,
       COUNT(*) AS source_lines
FROM user_source
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
GROUP BY name, type
ORDER BY name, type;

-- Check package dependencies.

SELECT name,
       type,
       referenced_name,
       referenced_type
FROM user_dependencies
WHERE referenced_name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG'
)
ORDER BY name, referenced_name;

-- Recompile registrar package body.

ALTER PACKAGE registrar_pkg COMPILE BODY;

-- Verify compilation.

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';

-- Check compilation errors.

SELECT name, type, line, position, text
FROM user_errors
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG'
)
ORDER BY name, sequence;

-- Check old standalone dependencies before dropping.

SELECT name,
       type,
       referenced_name
FROM user_dependencies
WHERE referenced_type IN ('FUNCTION','PROCEDURE')
ORDER BY name, referenced_name;

-- List old standalone functions and procedures.

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION','PROCEDURE')
ORDER BY object_name;



SELECT object_name, object_type, status
FROM user_objects
ORDER BY object_type, object_name;




DESC STUDENTS;
DESC COURSES;
DESC ENROLLMENTS;
DESC EMPLOYEES;
DESC DEPARTMENTS;


