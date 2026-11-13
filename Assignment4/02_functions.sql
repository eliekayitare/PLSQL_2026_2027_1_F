-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (p_score IN NUMBER) RETURN VARCHAR2
IS
BEGIN
RETURN CASE
WHEN p_score IS NULL THEN NULL
WHEN p_score >= 90   THEN 'A'
WHEN p_score >= 80   THEN 'B'
WHEN p_score >= 70   THEN 'C'
WHEN p_score >= 60   THEN 'D'
ELSE 'F'
END;
END;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 ('First Last'), or 'Unknown student'
--           when the ID does not exist
-- Rules   : none (supports R8 messages)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE) 
RETURN VARCHAR2 IS
v_name VARCHAR2(200);
BEGIN
SELECT first_name || ' ' || last_name
INTO v_name FROM students
WHERE student_id = p_student_id;
RETURN v_name;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'Unknown student';
END;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still available in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students - Active enrollments),
--           NULL if the course does not exist
-- Rules   : R3
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE) 
RETURN NUMBER IS
v_max courses.max_students%TYPE;
v_active NUMBER;
BEGIN
SELECT max_students INTO v_max
FROM courses WHERE course_id = p_course_id;
SELECT COUNT(*) INTO v_active
FROM enrollments WHERE course_id = p_course_id
AND status = 'Active';
RETURN v_max - v_active;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN NULL;
END;
/
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimals), NULL if nothing is graded
-- Rules   : R7 (input to the GPA calculation)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE) 
RETURN NUMBER IS
v_avg NUMBER;
BEGIN
-- AVG ignores NULL scores and returns NULL when no row qualifies
SELECT ROUND(AVG(score), 2)
INTO v_avg
FROM enrollments
WHERE student_id = p_student_id
AND score IS NOT NULL;
RETURN v_avg;
END;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK' or the first failing rule, in order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED',
--           'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (p_student_id IN students.student_id%TYPE,
p_course_id  IN courses.course_id%TYPE) RETURN VARCHAR2
IS
v_status   students.status%TYPE;
v_gpa      students.gpa%TYPE;
v_code     courses.course_code%TYPE;
v_exists   NUMBER;
v_seats    NUMBER;
BEGIN
-- 1. student must exist
BEGIN
SELECT status, gpa INTO v_status, v_gpa
FROM students WHERE student_id = p_student_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'STUDENT NOT FOUND';
END;
-- 2. R1: student must be Active
IF v_status <> 'Active' OR v_status IS NULL THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;
-- 3. course must exist
BEGIN
SELECT course_code INTO v_code
FROM courses WHERE course_id = p_course_id;
EXCEPTION
WHEN NO_DATA_FOUND THEN
RETURN 'COURSE NOT FOUND';
END; 
-- 4. R2: not already enrolled
SELECT COUNT(*) INTO v_exists
FROM enrollments
WHERE student_id = p_student_id AND course_id  = p_course_id;
IF v_exists > 0 THEN
RETURN 'ALREADY ENROLLED';
END IF; 
-- 5. R3: seats available (reuse fn_seats_left)
v_seats := fn_seats_left(p_course_id);
IF v_seats <= 0 THEN
RETURN 'COURSE FULL'; 
END IF;
 
-- 6. R4: 500-level courses need GPA >= 3.0
--    first digit found in the course code (e.g. CS501 -> 5)
IF TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]')) = 5
AND NVL(v_gpa, 0) < 3.0 THEN
RETURN 'GPA TOO LOW';
END IF;
RETURN 'OK';
END;
/


-- ===========================================
-- PROOF: every function called from a SELECT on real rows
-- ===========================================
SELECT student_id,fn_student_name(student_id)  AS full_name,gpa,
fn_student_average(student_id) AS avg_score
FROM students
ORDER BY student_id;
SELECT course_code, max_students,fn_seats_left(course_id) AS seats_left
FROM courses
ORDER BY course_code; 
SELECT enrollment_id, score,fn_letter_grade(score) AS letter
FROM enrollments WHERE score IS NOT NULL
ORDER BY enrollment_id; 
SELECT student_id,course_id,
fn_can_enroll(student_id, course_id) AS result
FROM (SELECT 1010 AS student_id, 103 AS course_id FROM dual
UNION ALL SELECT 1001, 101 FROM dual
UNION ALL SELECT 1016, 110 FROM dual
UNION ALL SELECT 9999, 101 FROM dual
UNION ALL SELECT 1030, 999 FROM dual);
 
-- Check that everything compiled
SELECT object_name, status
FROM user_objects
WHERE object_name IN ('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT',
'FN_STUDENT_AVERAGE','FN_CAN_ENROLL');


