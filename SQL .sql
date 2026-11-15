Phase 0: Setup and SQL Baseline
0.1 Create REGISTRAR_LOG table and sequence
CREATE TABLE REGISTRAR_LOG (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,
    CONSTRAINT chk_registrar_action
    CHECK (action IN (
        'ENROLL',
        'ENROLL_REJECTED',
        'SCORE',
        'SCORE_REJECTED',
        'GPA_UPDATE'
    ))
);
CREATE SEQUENCE REGISTRAR_LOG_SEQ
START WITH 1
INCREMENT BY 1;

SELECT column_name, data_type, nullable
FROM user_tab_columns
WHERE table_name = 'REGISTRAR_LOG'
ORDER BY column_id;

0.2 SQL baseline queries
Query 1: Capacity overview


SELECT
    c.course_id,
    c.course_code,
    c.course_name,
    c.credits,
    c.department,
    c.instructor,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id
    AND e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.credits,
    c.department,
    c.instructor
ORDER BY
    active_enrollments DESC;

Query 2: GPA check

SELECT
    s.student_id,
    s.gpa AS stored_gpa,
    ROUND(AVG(e.score) / 25, 2) AS calculated_gpa
FROM STUDENTS s
JOIN ENROLLMENTS e
    ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.gpa
HAVING ABS(
    s.gpa - ROUND(AVG(e.score) / 25, 2)
) > 0.5;

Query 3: Waiting for grades

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    (
        SELECT COUNT(*)
        FROM ENROLLMENTS e
        WHERE e.student_id = s.student_id
          AND e.score IS NULL
    ) AS ungraded_courses
FROM STUDENTS s
WHERE EXISTS (
    SELECT 1
    FROM ENROLLMENTS e
    WHERE e.student_id = s.student_id
      AND e.score IS NULL
);
Phase 1: Helper Functions
1. fn_letter_grade

CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
)
RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    ELSIF p_score >= 90 THEN
        RETURN 'A';
    ELSIF p_score >= 80 THEN
        RETURN 'B';
    ELSIF p_score >= 70 THEN
        RETURN 'C';
    ELSIF p_score >= 60 THEN
        RETURN 'D';
    ELSE
        RETURN 'F';
    END IF;
END;
/

2. fn_student_name

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN STUDENTS.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_name VARCHAR2(200);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_name
    FROM STUDENTS
    WHERE student_id = p_student_id;
    RETURN v_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/

3. fn_seats_left


CREATE OR REPLACE FUNCTION fn_active_enrollments (
    p_course_id IN COURSES.course_id%TYPE
)
RETURN NUMBER
IS
    v_active NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_active
    FROM ENROLLMENTS
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_active;
END;
/

4. fn_student_average

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN STUDENTS.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM ENROLLMENTS
    WHERE student_id = p_student_id
      AND score IS NOT NULL;

    RETURN v_average;
END;
/
5. fn_can_enroll

ALTER TABLE COURSES
ADD MAX_STUDENTS NUMBER;
UPDATE COURSES
SET MAX_STUDENTS = 40;

COMMIT;
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN COURSES.course_id%TYPE
)
RETURN NUMBER
IS
    v_max NUMBER;
    v_active NUMBER;
BEGIN
    SELECT max_students
    INTO v_max
    FROM COURSES
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active
    FROM ENROLLMENTS
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_max - v_active;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/

SELECT
    object_name,
    status
FROM user_objects
WHERE object_name IN (
    'FN_SEATS_LEFT',
    'FN_CAN_ENROLL'
);


testing if all functions work 


SELECT fn_letter_grade(87.3) FROM dual;

SELECT student_id, fn_student_name(student_id)
FROM STUDENTS;

SELECT course_code, fn_seats_left(course_id)
FROM COURSES;

SELECT student_id, fn_student_average(student_id)
FROM STUDENTS;

SELECT fn_can_enroll(1010, 103)
FROM dual;


Phase 2: Core Procedures
2.1 pr_log_action

CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action IN REGISTRAR_LOG.action%TYPE,
    p_student_id IN REGISTRAR_LOG.student_id%TYPE,
    p_course_id IN REGISTRAR_LOG.course_id%TYPE DEFAULT NULL,
    p_details IN REGISTRAR_LOG.details%TYPE DEFAULT NULL
)
IS
BEGIN
    INSERT INTO REGISTRAR_LOG (
        log_id,
        action,
        student_id,
        course_id,
        details,
        logged_by,
        logged_at
    )
    VALUES (
        REGISTRAR_LOG_SEQ.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details,
        USER,
        SYSDATE
    );
END;
/

2.2 pr_round_score

CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/

// testing the procedure 

DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE(
        'Rounded score: ' || v_score
    );
END;
/


2.3 pr_enroll_student

CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN STUDENTS.student_id%TYPE,
    p_course_id IN COURSES.course_id%TYPE,
    p_message OUT VARCHAR2
)
IS
    v_result VARCHAR2(50);
    v_name VARCHAR2(200);
    v_code COURSES.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(
        p_student_id,
        p_course_id
    );

    IF v_result = 'OK' THEN

        INSERT INTO ENROLLMENTS (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status,
            score,
            grade
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active',
            NULL,
            NULL
        );

        SELECT course_code
        INTO v_code
        FROM COURSES
        WHERE course_id = p_course_id;

        v_name := fn_student_name(p_student_id);

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled successfully'
        );

        p_message := 'Enrolled: ' || v_name ||
                     ' in ' || v_code;

    ELSE

        pr_log_action(
            'ENROLL_REJECTED',
            p_student_id,
            p_course_id,
            v_result
        );

        p_message := 'Rejected: ' || v_result;

    END IF;
END;
/

2.4 pr_record_score

CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN ENROLLMENTS.enrollment_id%TYPE,
    p_score IN NUMBER,
    p_message OUT VARCHAR2
)
IS
    v_student_id ENROLLMENTS.student_id%TYPE;
    v_course_id ENROLLMENTS.course_id%TYPE;
    v_old_score ENROLLMENTS.score%TYPE;
    v_new_score NUMBER;
    v_grade ENROLLMENTS.grade%TYPE;
BEGIN
   
    BEGIN
        SELECT student_id, course_id, score
        INTO v_student_id, v_course_id, v_old_score
        FROM ENROLLMENTS
        WHERE enrollment_id = p_enrollment_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pr_log_action(
                'SCORE_REJECTED',
                NULL,
                NULL,
                'Enrollment not found: ' || p_enrollment_id
            );

            p_message := 'Rejected: enrollment not found';
            RETURN;
    END;
    IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN

        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Invalid score: ' || p_score
        );

        p_message := 'Rejected: invalid score';
        RETURN;

    END IF;
    v_new_score := p_score;
    pr_round_score(v_new_score);

    v_grade := fn_letter_grade(v_new_score);
    UPDATE ENROLLMENTS
    SET score = v_new_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        pr_log_action(
            'SCORE_REJECTED',
            v_student_id,
            v_course_id,
            'Enrollment not found'
        );

        p_message := 'Rejected: enrollment not found';
        RETURN;
    END IF;
    pr_log_action(
        'SCORE',
        v_student_id,
        v_course_id,
        'Old score: ' ||
        NVL(TO_CHAR(v_old_score), 'NULL') ||
        ', New score: ' || v_new_score
    );

    p_message := 'Score saved: ' || v_new_score ||
                 ' (' || v_grade || ')';

END;
/

2.5 pr_recalculate_gpa

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN STUDENTS.student_id%TYPE,
    p_old_gpa OUT NUMBER,
    p_new_gpa OUT NUMBER
)
IS
    v_average NUMBER;
    v_current_gpa STUDENTS.gpa%TYPE;
BEGIN
    SELECT gpa
    INTO v_current_gpa
    FROM STUDENTS
    WHERE student_id = p_student_id;

    p_old_gpa := v_current_gpa;
    p_new_gpa := v_current_gpa;

   
    v_average := fn_student_average(p_student_id);


    IF v_average IS NULL THEN
        RETURN;
    END IF;

    -- Calculate the new GPA
    p_new_gpa := LEAST(
        4.00,
        ROUND(v_average / 25, 2)
    );
    IF NVL(p_old_gpa, -1) <> p_new_gpa THEN

        UPDATE STUDENTS
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;
        pr_log_action(
            'GPA_UPDATE',
            p_student_id,
            NULL,
            'Old GPA: ' ||
            NVL(TO_CHAR(p_old_gpa), 'NULL') ||
            ', New GPA: ' || p_new_gpa
        );

    END IF;
END;
/
Phase 3: Batch Processing and Reports with Cursors

3.1 pr_recalculate_all_gpas

-- Procedure to recalculate GPAs for active students
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
    p_min_graded IN NUMBER DEFAULT 1,
    p_changed OUT NUMBER,
    p_unchanged OUT NUMBER
)
IS
    CURSOR c_students IS
        SELECT s.student_id
        FROM STUDENTS s
        WHERE s.status = 'Active'
        AND (
            SELECT COUNT(*)
            FROM ENROLLMENTS e
            WHERE e.student_id = s.student_id
              AND e.score IS NOT NULL
        ) >= p_min_graded;

    v_old_gpa NUMBER;
    v_new_gpa NUMBER;

BEGIN
    p_changed := 0;
    p_unchanged := 0;

    FOR r IN c_students LOOP

        pr_recalculate_gpa(
            r.student_id,
            v_old_gpa,
            v_new_gpa
        );

        IF NVL(v_old_gpa, -1) <> NVL(v_new_gpa, -1) THEN
            p_changed := p_changed + 1;
        ELSE
            p_unchanged := p_unchanged + 1;
        END IF;

    END LOOP;

END;
/

3.2 pr_course_report

CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2 DEFAULT NULL
)
IS
    CURSOR c_courses IS
        SELECT
            c.course_id,
            c.course_code,
            c.course_name,
            c.instructor,
            c.department
        FROM COURSES c
        WHERE p_department IS NULL
           OR UPPER(c.department) = UPPER(p_department)
        ORDER BY c.course_code;

    CURSOR c_enrollments(p_course_id NUMBER) IS
        SELECT score
        FROM ENROLLMENTS
        WHERE course_id = p_course_id
          AND status = 'Active';

    v_seats NUMBER;
    v_graded NUMBER;
    v_total NUMBER;
    v_average NUMBER;

    v_a NUMBER;
    v_b NUMBER;
    v_c NUMBER;
    v_d NUMBER;
    v_f NUMBER;

    v_total_courses NUMBER := 0;
    v_total_graded NUMBER := 0;
    v_total_score NUMBER := 0;

    v_course c_courses%ROWTYPE;

BEGIN
    DBMS_OUTPUT.PUT_LINE('AUCA COURSE REPORT');

    OPEN c_courses;

    LOOP
        FETCH c_courses INTO v_course;
        EXIT WHEN c_courses%NOTFOUND;

        v_total_courses := v_total_courses + 1;

        v_seats := fn_seats_left(v_course.course_id);

        v_graded := 0;
        v_total := 0;

        v_a := 0;
        v_b := 0;
        v_c := 0;
        v_d := 0;
        v_f := 0;

        FOR r IN c_enrollments(v_course.course_id) LOOP

            IF r.score IS NOT NULL THEN

                v_graded := v_graded + 1;
                v_total := v_total + r.score;

                CASE
                    WHEN r.score >= 90 THEN v_a := v_a + 1;
                    WHEN r.score >= 80 THEN v_b := v_b + 1;
                    WHEN r.score >= 70 THEN v_c := v_c + 1;
                    WHEN r.score >= 60 THEN v_d := v_d + 1;
                    ELSE v_f := v_f + 1;
                END CASE;

            END IF;

        END LOOP;

        IF v_graded > 0 THEN
            v_average := ROUND(v_total / v_graded, 2);
        ELSE
            v_average := NULL;
        END IF;

        v_total_graded := v_total_graded + v_graded;
        v_total_score := v_total_score + v_total;

        DBMS_OUTPUT.PUT_LINE('--------------------------');
        DBMS_OUTPUT.PUT_LINE('Course: ' || v_course.course_code);
        DBMS_OUTPUT.PUT_LINE('Name: ' || v_course.course_name);
        DBMS_OUTPUT.PUT_LINE('Department: ' || v_course.department);
        DBMS_OUTPUT.PUT_LINE('Instructor: ' ||
            NVL(v_course.instructor, 'Not assigned'));
        DBMS_OUTPUT.PUT_LINE('Seats left: ' ||
            NVL(TO_CHAR(v_seats), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Graded students: ' || v_graded);
        DBMS_OUTPUT.PUT_LINE('Average: ' ||
            NVL(TO_CHAR(v_average), 'N/A'));

        DBMS_OUTPUT.PUT_LINE(
            'A: ' || v_a ||
            ' B: ' || v_b ||
            ' C: ' || v_c ||
            ' D: ' || v_d ||
            ' F: ' || v_f
        );

    END LOOP;

    CLOSE c_courses;

    DBMS_OUTPUT.PUT_LINE('--------------------------');
    DBMS_OUTPUT.PUT_LINE('DEPARTMENT TOTAL');
    DBMS_OUTPUT.PUT_LINE('Total courses: ' || v_total_courses);
    DBMS_OUTPUT.PUT_LINE('Total graded: ' || v_total_graded);

    IF v_total_graded > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Overall average: ' ||
            ROUND(v_total_score / v_total_graded, 2)
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE('Overall average: N/A');
    END IF;

END;
/

Phase 4: Registration Day Integration Test

SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(400);
    v_enrollment_id NUMBER;

    v_old_gpa NUMBER;
    v_new_gpa NUMBER;

    v_count NUMBER;

BEGIN
    DBMS_OUTPUT.PUT_LINE('REGISTRATION DAY TEST');

    -- Step 1: Prepare the test
    UPDATE STUDENTS
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE COURSES
    SET max_students = 3
    WHERE course_id = 115;

    -- Step 2: Test student enrollment
    DBMS_OUTPUT.PUT_LINE('STEP 2: ENROLLMENT');

    FOR r IN (
        SELECT 1010 student_id, 103 course_id FROM dual
        UNION ALL
        SELECT 1001, 101 FROM dual
        UNION ALL
        SELECT 1016, 110 FROM dual
        UNION ALL
        SELECT 1049, 104 FROM dual
        UNION ALL
        SELECT 1020, 115 FROM dual
        UNION ALL
        SELECT 9999, 101 FROM dual
        UNION ALL
        SELECT 1030, 999 FROM dual
    )
    LOOP
        pr_enroll_student(
            r.student_id,
            r.course_id,
            v_message
        );

        DBMS_OUTPUT.PUT_LINE(v_message);
    END LOOP;

    -- Step 3: Record student scores
    DBMS_OUTPUT.PUT_LINE('STEP 3: SCORES');

    -- Find the enrollment ID of student 1010
    SELECT enrollment_id
    INTO v_enrollment_id
    FROM ENROLLMENTS
    WHERE student_id = 1010
      AND course_id = 103
      AND status = 'Active';

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    -- Step 4: Update student GPAs
    DBMS_OUTPUT.PUT_LINE('STEP 4: GPA');

    pr_recalculate_gpa(
        1001,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1001: ' || v_old_gpa ||
        ' -> ' || v_new_gpa
    );

    pr_recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Student 1010: ' || v_old_gpa ||
        ' -> ' || v_new_gpa
    );

    -- Step 5: Display course report
    DBMS_OUTPUT.PUT_LINE('STEP 5: COURSE REPORT');

    pr_course_report('Computer Science');

    -- Step 6: Check the log records
    DBMS_OUTPUT.PUT_LINE('STEP 6: LOG RECORDS');

    FOR r IN (
        SELECT action, COUNT(*) AS total
        FROM REGISTRAR_LOG
        GROUP BY action
        ORDER BY action
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(
            r.action || ': ' || r.total
        );
    END LOOP;

    -- Check valid functions and procedures
    SELECT COUNT(*)
    INTO v_count
    FROM USER_OBJECTS
    WHERE object_name IN (
        'FN_LETTER_GRADE',
        'FN_STUDENT_NAME',
        'FN_SEATS_LEFT',
        'FN_STUDENT_AVERAGE',
        'FN_CAN_ENROLL',
        'PR_LOG_ACTION',
        'PR_ROUND_SCORE',
        'PR_ENROLL_STUDENT',
        'PR_RECORD_SCORE',
        'PR_RECALCULATE_GPA',
        'PR_RECALCULATE_ALL_GPAS',
        'PR_COURSE_REPORT'
    )
    AND status = 'VALID';

    DBMS_OUTPUT.PUT_LINE(
        'Valid objects: ' || v_count || ' out of 12'
    );

    -- Step 7: Undo all test changes
    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE('STEP 7: AFTER ROLLBACK');

    SELECT COUNT(*)
    INTO v_count
    FROM ENROLLMENTS;

    DBMS_OUTPUT.PUT_LINE(
        'Total enrollments: ' || v_count
    );

    SELECT COUNT(*)
    INTO v_count
    FROM REGISTRAR_LOG;

    DBMS_OUTPUT.PUT_LINE(
        'Remaining log records: ' || v_count
    );

    DBMS_OUTPUT.PUT_LINE('TEST COMPLETED');

END;
/

SELECT COUNT(*)
FROM ENROLLMENTS;

SELECT COUNT(*)
FROM REGISTRAR_LOG;