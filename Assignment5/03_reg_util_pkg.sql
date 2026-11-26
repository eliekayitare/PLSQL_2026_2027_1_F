-- Phase 2: REG_UTIL_PKG

CREATE OR REPLACE PACKAGE reg_util_pkg AS

    -- Converts a numerical score into a letter grade
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    -- Rounds a score to the nearest 0.5
    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER;

    -- Overload 1: Finds a student using their student ID
    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2;

    -- Overload 2: Builds a student name using first and last name
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2;

    -- Overload 1: Finds available seats using course ID
    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER;

    -- Overload 2: Finds available seats using course code
    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER;

    -- Formats an amount as Rwandan francs
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2;

END reg_util_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG';

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- 1. Convert score into a letter grade
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2
    IS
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


    -- 2. Round score to nearest 0.5
    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(
            p_score / reg_constants_pkg.c_rounding_step
        ) * reg_constants_pkg.c_rounding_step;
    END round_score;


    -- 3. Find student name using student ID
    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2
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
            RETURN 'Student Not Found';
    END student_name;


    -- 4. Build student name using first and last name
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN TRIM(p_first_name || ' ' || p_last_name);
    END student_name;


    -- 5. Find available seats using course ID
    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_max_students NUMBER;
        v_enrolled NUMBER;
    BEGIN
        SELECT max_students
        INTO v_max_students
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_enrolled
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_active;

        RETURN GREATEST(0, NVL(v_max_students, 0) - v_enrolled);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 0;
    END seats_left;


    -- 6. Find available seats using course code
    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER
    IS
        v_course_id NUMBER;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE course_code = p_course_code;

        RETURN seats_left(v_course_id);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 0;
    END seats_left;


    -- 7. Format amount in Rwandan francs
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN TO_CHAR(
            p_amount,
            'FM999G999G999G999G990'
        ) || ' RWF';
    END format_rwf;

END reg_util_pkg;
/
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG';


--Test 1: Grade, score rounding and RWF formatting

SELECT
    reg_util_pkg.letter_grade(95) AS grade,
    reg_util_pkg.letter_grade(85) AS grade_b,
    reg_util_pkg.round_score(87.3) AS rounded_score,
    reg_util_pkg.format_rwf(150000) AS tuition
FROM dual;

--Test 2: Student name overloads

SELECT
    reg_util_pkg.student_name(1001) AS name_by_id,
    reg_util_pkg.student_name('John', 'Doe') AS name_by_names
FROM dual;

-- Test 3: Available seats overloads

SELECT
    reg_util_pkg.seats_left(103) AS seats_by_id,
    reg_util_pkg.seats_left('CS202') AS seats_by_code
FROM dual;