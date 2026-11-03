-- ===========================================
-- PHASE 1: Helper Functions
-- Author : Nsabimana Gervais | ID: 29193
-- ===========================================

-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules : R6
CREATE OR REPLACE FUNCTION fn_letter_grade(p_score IN NUMBER)
RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    END IF;
    
    IF p_score >= 90 THEN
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
END fn_letter_grade;
/

-- FUNCTION: fn_student_name
-- Purpose : returns first and last name of a student
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, 'Unknown student' if the ID does not exist
CREATE OR REPLACE FUNCTION fn_student_name(p_student_id IN students.student_id%TYPE)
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
    WHEN OTHERS THEN
        RETURN 'Unknown student';
END fn_student_name;
/

-- FUNCTION: fn_seats_left
-- Purpose : returns seats left for a course
-- Params : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, NULL if the course does not exist
CREATE OR REPLACE FUNCTION fn_seats_left(p_course_id IN courses.course_id%TYPE)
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
    
    RETURN (v_max_students - v_active_count);
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
    WHEN OTHERS THEN
        RETURN NULL;
END fn_seats_left;
/

-- FUNCTION: fn_student_average
-- Purpose : returns average of student's graded scores
-- Params : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER(5,2), NULL if nothing is graded
CREATE OR REPLACE FUNCTION fn_student_average(p_student_id IN students.student_id%TYPE)
RETURN NUMBER
IS
    v_avg_score NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_avg_score
    FROM enrollments
    WHERE student_id = p_student_id
    AND score IS NOT NULL;
    
    RETURN v_avg_score;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
    WHEN OTHERS THEN
        RETURN NULL;
END fn_student_average;
/

-- FUNCTION: fn_can_enroll
-- Purpose : checks if student can enroll in course
-- Params : p_student_id IN students.student_id%TYPE, p_course_id IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK' or first rule that fails
-- Rules : R1, R2, R3, R4
CREATE OR REPLACE FUNCTION fn_can_enroll(
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_student_exists NUMBER;
    v_student_status students.status%TYPE;
    v_course_exists NUMBER;
    v_course_code courses.course_code%TYPE;
    v_student_gpa students.gpa%TYPE;
    v_already_enrolled NUMBER;
    v_seats_left NUMBER;
BEGIN
    -- Check if student exists
    SELECT COUNT(*), MAX(status)
    INTO v_student_exists, v_student_status
    FROM students
    WHERE student_id = p_student_id;
    
    IF v_student_exists = 0 THEN
        RETURN 'STUDENT NOT FOUND';
    END IF;
    
    -- Check if student is active (R1)
    IF v_student_status != 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;
    
    -- Check if course exists
    SELECT COUNT(*), MAX(course_code)
    INTO v_course_exists, v_course_code
    FROM courses
    WHERE course_id = p_course_id;
    
    IF v_course_exists = 0 THEN
        RETURN 'COURSE NOT FOUND';
    END IF;
    
    -- Check if already enrolled (R2)
    SELECT COUNT(*)
    INTO v_already_enrolled
    FROM enrollments
    WHERE student_id = p_student_id
    AND course_id = p_course_id;
    
    IF v_already_enrolled > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;
    
    -- Check if course is full (R3)
    v_seats_left := fn_seats_left(p_course_id);
    IF v_seats_left <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;
    
    -- Check GPA for 500-level courses (R4) - first digit of course number is 5
    IF SUBSTR(v_course_code, 3, 1) = '5' THEN
        SELECT gpa
        INTO v_student_gpa
        FROM students
        WHERE student_id = p_student_id;
        
        IF v_student_gpa < 3.0 THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;
    
    RETURN 'OK';
EXCEPTION
    WHEN OTHERS THEN
        RETURN 'ERROR';
END fn_can_enroll;
/

-- Test functions
SELECT course_id, course_code, fn_seats_left(course_id) AS seats_left FROM courses WHERE ROWNUM <= 5;
SELECT fn_student_name(1001) AS student_name FROM dual;
SELECT fn_letter_grade(87.5) AS grade FROM dual;
SELECT fn_student_average(1001) AS avg_score FROM dual;
SELECT fn_can_enroll(1001, 101) AS can_enroll FROM dual;
