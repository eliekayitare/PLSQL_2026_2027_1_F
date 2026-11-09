
-- FUNCTION: fn_letter_grade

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

SELECT
    enrollment_id,
    score,
    fn_letter_grade(score) AS letter_grade
FROM enrollments
WHERE score IS NOT NULL
  AND ROWNUM <= 10;
  

-- FUNCTION: fn_student_name


CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_full_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_full_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_full_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/

SELECT
    student_id,
    fn_student_name(student_id) AS student_name
FROM students
WHERE ROWNUM <= 10;


-- FUNCTION: fn_seats_left

CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_max_students courses.max_students%TYPE;
    v_active_count NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
      AND status = 'Active';

    RETURN v_max_students - v_active_count;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/

SELECT
    course_id,
    course_code,
    course_name,
    max_students,
    fn_seats_left(course_id) AS seats_left
FROM courses
ORDER BY course_id;


-- FUNCTION: fn_student_average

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

SELECT
    student_id,
    first_name,
    last_name,
    fn_student_average(student_id) AS average_score
FROM students
ORDER BY student_id;


-- FUNCTION: fn_can_enroll

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_student_status students.status%TYPE;
    v_student_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_seats NUMBER;
    v_count NUMBER;
BEGIN
    -- Checking whether student exists
    BEGIN
        SELECT status, gpa
        INTO v_student_status, v_student_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- student is active
    IF v_student_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- course exists
    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- duplicate enrollment
    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Checking available seats using helper function
    v_seats := fn_seats_left(p_course_id);

    IF v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- GPA requirement for 500-level courses
    IF SUBSTR(v_course_code, 3, 1) = '5'
       AND (v_student_gpa IS NULL OR v_student_gpa < 3.0) THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END;
/

-- verification
SELECT 1016 AS student_id,
       110 AS course_id,
       fn_can_enroll(1016, 110) AS enrollment_result
FROM dual;




SELECT
    1010 AS student_id,
    103 AS course_id,
    fn_can_enroll(1010, 103) AS enrollment_result
FROM dual

UNION ALL

SELECT
    1001,
    101,
    fn_can_enroll(1001, 101)
FROM dual

UNION ALL

SELECT
    1016,
    110,
    fn_can_enroll(1016, 110)
FROM dual

UNION ALL

SELECT
    1049,
    104,
    fn_can_enroll(1049, 104)
FROM dual

UNION ALL

SELECT
    9999,
    101,
    fn_can_enroll(9999, 101)
FROM dual

UNION ALL

SELECT
    1030,
    999,
    fn_can_enroll(1030, 999)
FROM dual;



SELECT
    s.student_id,
    fn_student_name(s.student_id) AS student_name,
    fn_student_average(s.student_id) AS average_score,
    fn_seats_left(103) AS seats_left,
    fn_letter_grade(92) AS letter_grade,
    fn_can_enroll(1010, 103) AS enrollment_check
FROM students s
WHERE s.student_id = 1010;





SELECT
    line,
    text
FROM user_source
WHERE name = 'FN_CAN_ENROLL'
  AND type = 'FUNCTION'
ORDER BY line;

