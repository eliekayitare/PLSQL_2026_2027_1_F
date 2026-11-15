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
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_seats NUMBER;
BEGIN
    SELECT
        c.max_students - COUNT(e.enrollment_id)
    INTO v_seats
    FROM courses c
    LEFT JOIN enrollments e
        ON c.course_id = e.course_id
        AND e.status = 'Active'
    WHERE c.course_id = p_course_id
    GROUP BY c.max_students;

    RETURN v_seats;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
    AND score IS NOT NULL;

    RETURN v_average;
END;
/
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_student_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_enrollment_id enrollments.enrollment_id%TYPE;
BEGIN

    -- Check if student exists
    BEGIN
        SELECT status, gpa
        INTO v_student_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- Check if student is Active
    IF v_student_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check if course exists
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check if student is already enrolled
    BEGIN
        SELECT enrollment_id
        INTO v_enrollment_id
        FROM enrollments
        WHERE student_id = p_student_id
        AND course_id = p_course_id;

        RETURN 'ALREADY ENROLLED';

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            NULL;
    END;

    -- Check if course is full
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check GPA for 500-level courses
    IF REGEXP_LIKE(v_course_code, '(^|[^0-9])5[0-9][0-9]')
       AND NVL(v_gpa, 0) < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';

END;
/
SELECT
    score,
    fn_letter_grade(score) AS letter_grade
FROM enrollments
WHERE score IS NOT NULL;
SELECT
    student_id,
    fn_student_name(student_id) AS student_name
FROM students;
SELECT
    course_id,
    course_code,
    fn_seats_left(course_id) AS seats_left
FROM courses;
SELECT
    student_id,
    fn_student_average(student_id) AS student_average
FROM students;
SELECT
    s.student_id,
    c.course_id,
    fn_can_enroll(s.student_id, c.course_id) AS enrollment_result
FROM students s
CROSS JOIN courses c
WHERE ROWNUM = 1;

SELECT object_name, status
FROM user_objects
WHERE object_type = 'FUNCTION'
AND object_name IN (
    'FN_LETTER_GRADE',
    'FN_STUDENT_NAME',
    'FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE',
    'FN_CAN_ENROLL'
);
--Phase 2: Core Procedures
CREATE OR REPLACE PROCEDURE pr_log_action(
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
    INSERT INTO registrar_log (
        log_id,
        action,
        student_id,
        course_id,
        details
    )
    VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details
    );
END;
/
CREATE OR REPLACE PROCEDURE pr_round_score(
    p_score IN OUT NUMBER
) IS
BEGIN
    p_score := ROUND(p_score * 2) / 2;
END;
/
SET SERVEROUTPUT ON
DECLARE
    v_score NUMBER := 87.3;
BEGIN
    pr_round_score(v_score);

    DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
END;
/
CREATE OR REPLACE PROCEDURE pr_enroll_student(
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) IS
    v_result     VARCHAR2(100);
    v_student    VARCHAR2(100);
    v_course_code courses.course_code%TYPE;
BEGIN
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN

        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            grade,
            score,
            status
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            NULL,
            NULL,
            'Active'
        );

        v_student := fn_student_name(p_student_id);

        pr_log_action(
            'ENROLL',
            p_student_id,
            p_course_id,
            'Student enrolled in course ' || v_course_code
        );

        p_message := 'Enrolled: ' || v_student ||
                     ' in ' || v_course_code;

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
SET SERVEROUTPUT ON
DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(1010, 103, v_message);

    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/
