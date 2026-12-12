-- =====================================================================
-- ARMS - business rules in PL/SQL packages
-- ---------------------------------------------------------------------
-- R1  Only Active students can enroll.                          ORA-20401
-- R2  A student must pass a course's prerequisites first.       ORA-20402
-- R3  At most pkg_rules.c_max_credits_per_term credits a term.  ORA-20403
-- R4  Enrollment closes pkg_rules.c_enroll_deadline_days
--     after the term starts.                                    ORA-20404
-- R5  No double enrollment in a course and term, and no
--     re-enrolling in a course already passed.                  ORA-20405
-- R6  Only the instructor teaching the course that term grades
--     it, only for enrolled students, once the term started.    ORA-20406, ORA-20407, ORA-20413
-- R7  A grade must be A, B, C, D, F, P or W.                    ORA-20408
-- R8  Changing a grade after the term ended needs registrar
--     approval; a rejection needs a reason.                     ORA-20410, ORA-20411
--
-- Every procedure calls pkg_security.check_access first.
-- Run after instructorStudentRecords.sql (needs TERMS and
-- TEACHING_ASSIGNMENTS) and before auditTriggers.sql.
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------
-- Which course must be passed before another (rule R2)
CREATE TABLE Course_Prerequisites (
    course_id         INT CONSTRAINT fk_prereq_course  REFERENCES Courses(course_id),
    prereq_course_id  INT CONSTRAINT fk_prereq_required REFERENCES Courses(course_id),
    CONSTRAINT pk_course_prerequisites PRIMARY KEY (course_id, prereq_course_id),
    CONSTRAINT ck_prereq_not_self CHECK (course_id <> prereq_course_id)
);

-- Grade changes waiting for the registrar (rule R8)
CREATE TABLE Grade_Change_Requests (
    request_id     NUMBER GENERATED ALWAYS AS IDENTITY
                   CONSTRAINT pk_grade_change_requests PRIMARY KEY,
    grade_id       INT NOT NULL CONSTRAINT fk_gcr_grade REFERENCES Grades(grade_id),
    old_grade      VARCHAR2(2) NOT NULL,
    new_grade      VARCHAR2(2) NOT NULL
                   CONSTRAINT ck_gcr_new_grade CHECK (new_grade IN ('A', 'B', 'C', 'D', 'F', 'P', 'W')),
    reason         VARCHAR2(500),
    requested_by   INT NOT NULL CONSTRAINT fk_gcr_requested_by REFERENCES App_Users(user_id),
    requested_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    status         VARCHAR2(10) DEFAULT 'PENDING' NOT NULL
                   CONSTRAINT ck_gcr_status CHECK (status IN ('PENDING', 'APPROVED', 'REJECTED')),
    decided_by     INT CONSTRAINT fk_gcr_decided_by REFERENCES App_Users(user_id),
    decided_at     TIMESTAMP,
    decision_note  VARCHAR2(500),
    CONSTRAINT ck_gcr_decision CHECK (
           (status = 'PENDING' AND decided_by IS NULL AND decided_at IS NULL)
        OR (status <> 'PENDING' AND decided_by IS NOT NULL AND decided_at IS NOT NULL))
);

-- Only one pending request per grade at a time
CREATE UNIQUE INDEX ux_gcr_one_pending
    ON Grade_Change_Requests (CASE WHEN status = 'PENDING' THEN grade_id END);

-- ---------------------------------------------------------------------
-- 2. Data: prerequisites and the new permissions
-- ---------------------------------------------------------------------
-- Artificial Intelligence needs Data Structures and Algorithms
INSERT INTO Course_Prerequisites VALUES (3, 2);
-- Computer Networks needs Operating Systems
INSERT INTO Course_Prerequisites VALUES (5, 4);

INSERT INTO Role_Permissions VALUES ('STUDENT',    'ENROLL_SELF');
INSERT INTO Role_Permissions VALUES ('INSTRUCTOR', 'SUBMIT_GRADE');
INSERT INTO Role_Permissions VALUES ('REGISTRAR',  'MANAGE_ENROLLMENT');
INSERT INTO Role_Permissions VALUES ('REGISTRAR',  'APPROVE_GRADE_CHANGE');

COMMIT;

-- ---------------------------------------------------------------------
-- 3. pkg_rules: every limit in one place.
--    To change a rule: edit the value, recompile this package.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rules AS
    c_max_credits_per_term  CONSTANT NUMBER := 18;   -- R3: most credits a student may take in one term
    c_enroll_deadline_days  CONSTANT NUMBER := 14;   -- R4: days after the term start that enrollment stays open
END pkg_rules;
/

-- ---------------------------------------------------------------------
-- 4. pkg_academic: enrollment, grading and grade-change approval
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_academic AS
    -- Registrar enrolls any student; a student enrolls only themselves
    PROCEDURE enroll (p_user_id    IN NUMBER,
                      p_student_id IN NUMBER,
                      p_course_id  IN NUMBER,
                      p_term       IN VARCHAR2);

    -- Instructor enters or changes a grade. After the term has ended,
    -- a change becomes a request for the registrar (rule R8).
    PROCEDURE submit_grade (p_user_id    IN NUMBER,
                            p_student_id IN NUMBER,
                            p_course_id  IN NUMBER,
                            p_term       IN VARCHAR2,
                            p_grade      IN VARCHAR2,
                            p_comments   IN VARCHAR2 DEFAULT NULL);

    -- Registrar decides on a grade change request
    PROCEDURE approve_grade_change (p_user_id IN NUMBER, p_request_id IN NUMBER,
                                    p_note    IN VARCHAR2 DEFAULT NULL);
    PROCEDURE reject_grade_change  (p_user_id IN NUMBER, p_request_id IN NUMBER,
                                    p_note    IN VARCHAR2);
    PROCEDURE list_pending_changes (p_user_id IN NUMBER);

    -- Credits a student has in a term (withdrawn courses not counted)
    FUNCTION term_credits (p_student_id IN NUMBER, p_term IN VARCHAR2) RETURN NUMBER;
END pkg_academic;
/

CREATE OR REPLACE PACKAGE BODY pkg_academic AS

    PROCEDURE not_found (p_what VARCHAR2) IS
    BEGIN
        RAISE_APPLICATION_ERROR(-20412, p_what || ' does not exist.');
    END not_found;

    FUNCTION course_title (p_course_id NUMBER) RETURN VARCHAR2 IS
        v_title Courses.title%TYPE;
    BEGIN
        SELECT title INTO v_title FROM Courses WHERE course_id = p_course_id;
        RETURN v_title;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN not_found('Course ' || p_course_id); RETURN NULL;
    END course_title;

    PROCEDURE get_term (p_term VARCHAR2, p_start OUT DATE, p_end OUT DATE) IS
    BEGIN
        SELECT start_date, end_date INTO p_start, p_end FROM Terms WHERE term_name = p_term;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN not_found('Term ' || NVL(p_term, '(none)'));
    END get_term;

    FUNCTION term_credits (p_student_id IN NUMBER, p_term IN VARCHAR2) RETURN NUMBER IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(c.credit_hours), 0)
        INTO   v_credits
        FROM   Enrollments e
        JOIN   Courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    e.term       = p_term
        AND    NOT EXISTS (SELECT 1 FROM Grades g
                           WHERE  g.student_id = e.student_id
                           AND    g.course_id  = e.course_id
                           AND    g.term       = e.term
                           AND    TRIM(g.grade) = 'W');
        RETURN v_credits;
    END term_credits;

    -- -----------------------------------------------------------------
    PROCEDURE enroll (p_user_id    IN NUMBER,
                      p_student_id IN NUMBER,
                      p_course_id  IN NUMBER,
                      p_term       IN VARCHAR2) IS
        v_name     Students.name%TYPE;
        v_status   Students.enrollment_status%TYPE;
        v_title    Courses.title%TYPE;
        v_credits  Courses.credit_hours%TYPE;
        v_start    DATE;
        v_end      DATE;
        v_count    NUMBER;
        v_missing  VARCHAR2(1000);
        v_current  NUMBER;
        v_id       NUMBER;
    BEGIN
        -- Who may enroll whom
        IF pkg_security.can_do(p_user_id, 'MANAGE_ENROLLMENT') = 1 THEN
            pkg_security.check_access(p_user_id, 'MANAGE_ENROLLMENT');
        ELSE
            pkg_security.check_access(p_user_id, 'ENROLL_SELF');
            IF NVL(pkg_security.student_id_of(p_user_id), -1) <> p_student_id THEN
                RAISE_APPLICATION_ERROR(-20409, 'Students can only enroll themselves.');
            END IF;
        END IF;

        BEGIN
            SELECT name, enrollment_status INTO v_name, v_status
            FROM   Students WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN not_found('Student ' || p_student_id);
        END;
        v_title := course_title(p_course_id);
        SELECT credit_hours INTO v_credits FROM Courses WHERE course_id = p_course_id;
        get_term(p_term, v_start, v_end);

        -- R1
        IF v_status <> 'Active' THEN
            RAISE_APPLICATION_ERROR(-20401, v_name || ' is ' || v_status
                || ' and cannot enroll. Only Active students can enroll (rule R1).');
        END IF;

        -- R4
        IF TRUNC(SYSDATE) > v_start + pkg_rules.c_enroll_deadline_days THEN
            RAISE_APPLICATION_ERROR(-20404, 'Enrollment for ' || p_term || ' closed on '
                || TO_CHAR(v_start + pkg_rules.c_enroll_deadline_days, 'DD-Mon-YYYY')
                || ', ' || pkg_rules.c_enroll_deadline_days || ' days after the term started (rule R4).');
        END IF;

        -- R5
        SELECT COUNT(*) INTO v_count
        FROM   Enrollments
        WHERE  student_id = p_student_id AND course_id = p_course_id AND term = p_term;
        IF v_count > 0 THEN
            RAISE_APPLICATION_ERROR(-20405, v_name || ' is already enrolled in ' || v_title
                || ' for ' || p_term || ' (rule R5).');
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM   Grades
        WHERE  student_id = p_student_id AND course_id = p_course_id
        AND    TRIM(grade) IN ('A', 'B', 'C', 'D', 'P');
        IF v_count > 0 THEN
            RAISE_APPLICATION_ERROR(-20405, v_name || ' has already passed ' || v_title
                || ' and cannot take it again (rule R5).');
        END IF;

        -- R2
        SELECT LISTAGG(c.title, ', ') WITHIN GROUP (ORDER BY c.title)
        INTO   v_missing
        FROM   Course_Prerequisites p
        JOIN   Courses c ON c.course_id = p.prereq_course_id
        WHERE  p.course_id = p_course_id
        AND    NOT EXISTS (SELECT 1 FROM Grades g
                           WHERE  g.student_id = p_student_id
                           AND    g.course_id  = p.prereq_course_id
                           AND    TRIM(g.grade) IN ('A', 'B', 'C', 'D', 'P'));
        IF v_missing IS NOT NULL THEN
            RAISE_APPLICATION_ERROR(-20402, v_name || ' must first pass: ' || v_missing
                || ' (rule R2).');
        END IF;

        -- R3
        v_current := term_credits(p_student_id, p_term);
        IF v_current + v_credits > pkg_rules.c_max_credits_per_term THEN
            RAISE_APPLICATION_ERROR(-20403, v_name || ' has ' || v_current || ' credits in ' || p_term
                || '; adding ' || v_title || ' (' || v_credits || ') would pass the limit of '
                || pkg_rules.c_max_credits_per_term || ' (rule R3).');
        END IF;

        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_id FROM Enrollments;
        INSERT INTO Enrollments (enrollment_id, student_id, course_id, enrollment_date, term)
        VALUES (v_id, p_student_id, p_course_id, TRUNC(SYSDATE), p_term);
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('Enrolled ' || v_name || ' in ' || v_title || ' for ' || p_term
            || ' (enrollment ' || v_id || '; ' || (v_current + v_credits) || ' of '
            || pkg_rules.c_max_credits_per_term || ' credits this term).');
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20405, 'Already enrolled in this course for ' || p_term || ' (rule R5).');
    END enroll;

    -- -----------------------------------------------------------------
    PROCEDURE submit_grade (p_user_id    IN NUMBER,
                            p_student_id IN NUMBER,
                            p_course_id  IN NUMBER,
                            p_term       IN VARCHAR2,
                            p_grade      IN VARCHAR2,
                            p_comments   IN VARCHAR2 DEFAULT NULL) IS
        v_grade      VARCHAR2(2) := UPPER(TRIM(p_grade));
        v_iid        NUMBER;
        v_title      Courses.title%TYPE;
        v_start      DATE;
        v_end        DATE;
        v_count      NUMBER;
        v_grade_id   Grades.grade_id%TYPE;
        v_old        VARCHAR2(2);
        v_request_id NUMBER;
    BEGIN
        pkg_security.check_access(p_user_id, 'SUBMIT_GRADE');
        v_iid := pkg_security.instructor_id_of(p_user_id);

        -- R7
        IF v_grade IS NULL OR v_grade NOT IN ('A', 'B', 'C', 'D', 'F', 'P', 'W') THEN
            RAISE_APPLICATION_ERROR(-20408, 'Grade ' || NVL(p_grade, '(empty)')
                || ' is not valid. Use A, B, C, D, F, P or W (rule R7).');
        END IF;

        v_title := course_title(p_course_id);
        get_term(p_term, v_start, v_end);

        -- R6
        IF TRUNC(SYSDATE) < v_start THEN
            RAISE_APPLICATION_ERROR(-20413, 'Grades for ' || p_term || ' can be entered once the term starts on '
                || TO_CHAR(v_start, 'DD-Mon-YYYY') || ' (rule R6).');
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM   Teaching_Assignments
        WHERE  instructor_id = v_iid AND course_id = p_course_id AND term_name = p_term;
        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20407, 'You do not teach ' || v_title || ' in ' || p_term
                || ', so you cannot grade it (rule R6).');
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM   Enrollments
        WHERE  student_id = p_student_id AND course_id = p_course_id AND term = p_term;
        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20406, 'Student ' || p_student_id || ' is not enrolled in '
                || v_title || ' for ' || p_term || ' (rule R6).');
        END IF;

        BEGIN
            SELECT grade_id, TRIM(grade) INTO v_grade_id, v_old
            FROM   Grades
            WHERE  student_id = p_student_id AND course_id = p_course_id AND term = p_term;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN v_grade_id := NULL;
        END;

        IF v_grade_id IS NULL THEN
            -- First grade for this course and term
            SELECT NVL(MAX(grade_id), 0) + 1 INTO v_grade_id FROM Grades;
            INSERT INTO Grades (grade_id, student_id, course_id, grade, term, comments)
            VALUES (v_grade_id, p_student_id, p_course_id, v_grade, p_term, p_comments);
            DBMS_OUTPUT.PUT_LINE('Grade ' || v_grade || ' saved for student ' || p_student_id
                                 || ' in ' || v_title || ' (' || p_term || ').');

        ELSIF v_old = v_grade THEN
            DBMS_OUTPUT.PUT_LINE('Grade is already ' || v_grade || '. Nothing changed.');

        ELSIF TRUNC(SYSDATE) <= v_end THEN
            -- Term still running: the instructor may correct the grade
            UPDATE Grades SET grade = v_grade, comments = NVL(p_comments, comments)
            WHERE  grade_id = v_grade_id;
            DBMS_OUTPUT.PUT_LINE('Grade changed from ' || v_old || ' to ' || v_grade || ' for student '
                                 || p_student_id || ' in ' || v_title || ' (' || p_term || ').');

        ELSE
            -- R8: term ended, the registrar must approve
            BEGIN
                INSERT INTO Grade_Change_Requests (grade_id, old_grade, new_grade, reason, requested_by)
                VALUES (v_grade_id, v_old, v_grade, p_comments, p_user_id)
                RETURNING request_id INTO v_request_id;
            EXCEPTION
                WHEN DUP_VAL_ON_INDEX THEN
                    RAISE_APPLICATION_ERROR(-20410, 'A change for this grade is already waiting for approval (rule R8).');
            END;
            DBMS_OUTPUT.PUT_LINE(p_term || ' ended on ' || TO_CHAR(v_end, 'DD-Mon-YYYY') || ': the change '
                || v_old || ' -> ' || v_grade || ' was sent to the registrar as request '
                || v_request_id || ' (rule R8).');
        END IF;
        COMMIT;
    END submit_grade;

    -- -----------------------------------------------------------------
    PROCEDURE decide (p_user_id NUMBER, p_request_id NUMBER, p_status VARCHAR2, p_note VARCHAR2) IS
        v_grade_id  Grade_Change_Requests.grade_id%TYPE;
        v_new       Grade_Change_Requests.new_grade%TYPE;
        v_old       Grade_Change_Requests.old_grade%TYPE;
    BEGIN
        pkg_security.check_access(p_user_id, 'APPROVE_GRADE_CHANGE');

        BEGIN
            SELECT grade_id, old_grade, new_grade INTO v_grade_id, v_old, v_new
            FROM   Grade_Change_Requests
            WHERE  request_id = p_request_id AND status = 'PENDING'
            FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20410, 'Request ' || p_request_id
                    || ' does not exist or is not waiting for approval (rule R8).');
        END;

        IF p_status = 'APPROVED' THEN
            UPDATE Grades SET grade = v_new WHERE grade_id = v_grade_id;
        END IF;

        UPDATE Grade_Change_Requests
        SET    status = p_status, decided_by = p_user_id, decided_at = SYSTIMESTAMP, decision_note = p_note
        WHERE  request_id = p_request_id;
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('Request ' || p_request_id || ' ' || p_status || ': grade '
            || CASE WHEN p_status = 'APPROVED' THEN 'is now ' || v_new ELSE 'stays ' || v_old END || '.');
    END decide;

    PROCEDURE approve_grade_change (p_user_id IN NUMBER, p_request_id IN NUMBER,
                                    p_note    IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        decide(p_user_id, p_request_id, 'APPROVED', p_note);
    END approve_grade_change;

    PROCEDURE reject_grade_change (p_user_id IN NUMBER, p_request_id IN NUMBER,
                                   p_note    IN VARCHAR2) IS
    BEGIN
        pkg_security.check_access(p_user_id, 'APPROVE_GRADE_CHANGE');
        IF TRIM(p_note) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20411, 'A reason is required to reject a grade change (rule R8).');
        END IF;
        decide(p_user_id, p_request_id, 'REJECTED', p_note);
    END reject_grade_change;

    PROCEDURE list_pending_changes (p_user_id IN NUMBER) IS
        v_found PLS_INTEGER := 0;
    BEGIN
        pkg_security.check_access(p_user_id, 'APPROVE_GRADE_CHANGE');
        DBMS_OUTPUT.PUT_LINE('GRADE CHANGES WAITING FOR APPROVAL');
        DBMS_OUTPUT.PUT_LINE(RPAD('REQ', 5) || RPAD('STUDENT', 20) || RPAD('COURSE', 32)
                             || RPAD('TERM', 12) || RPAD('CHANGE', 9) || 'ASKED BY');
        FOR r IN (SELECT q.request_id, s.name AS student, c.title, g.term,
                         q.old_grade, q.new_grade, u.username
                  FROM   Grade_Change_Requests q
                  JOIN   Grades    g ON g.grade_id   = q.grade_id
                  JOIN   Students  s ON s.student_id = g.student_id
                  JOIN   Courses   c ON c.course_id  = g.course_id
                  JOIN   App_Users u ON u.user_id    = q.requested_by
                  WHERE  q.status = 'PENDING'
                  ORDER  BY q.request_id)
        LOOP
            v_found := v_found + 1;
            DBMS_OUTPUT.PUT_LINE(RPAD(r.request_id, 5) || RPAD(r.student, 20) || RPAD(r.title, 32)
                || RPAD(r.term, 12) || RPAD(r.old_grade || ' -> ' || r.new_grade, 9) || r.username);
        END LOOP;
        IF v_found = 0 THEN
            DBMS_OUTPUT.PUT_LINE('(none)');
        END IF;
    END list_pending_changes;

END pkg_academic;
/
