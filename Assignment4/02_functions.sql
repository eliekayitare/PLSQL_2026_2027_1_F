-- =====================================================================
-- Phase 1 - Helper Functions 02_functions.sql  
-- These functions won't change any data
-- ============================================================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- purpose : converts a score to a letter grade
-- params  : p_score in number
-- returns : varchar2 (A-F), or null when p_score is null
-- rules   : R6
-- author  :Umulisa Rugira Cynthia | id: 29581
-- ===========================================


create or replace function fn_letter_grade (
    p_score in number
) return varchar2
is
    v_grade varchar2(1);
begin
    if p_score is null then
        v_grade := null;
    elsif p_score >= 90 then
        v_grade := 'A';
    elsif p_score >= 80 then
        v_grade := 'B';
    elsif p_score >= 70 then
        v_grade := 'C';
    elsif p_score >= 60 then
        v_grade := 'D';
    else
        v_grade := 'F';
    end if;

    return v_grade;
end fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' if the ID does not exist
-- Rules   : R9
-- Author  : Umulisa Rugira Cynthia | id: 29581
-- ===========================================#

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) return VARCHAR2
IS
    v_name VARCHAR2(120);
BEGIN
    select first_name || ' ' || last_name
    into   v_name
    from   students
    where  student_id = p_student_id;

    return v_name;
EXCEPTION
    when NO_DATA_FOUND then
        return 'Unknown student';
END fn_student_name;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- purpose : free places left in a course
-- params  : p_course_id in courses.course_id%type
-- returns : number = max_students - active enrollments, or null when
--           the course does not exist
-- rules   : R3
-- author  : Umulisa Rugira Cynthia | id: 29581
-- ===========================================

CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id in courses.course_id%type
) return number
is
    v_max_students courses.max_students%type;
    v_active       number;
BEGIN
    select max_students
    into   v_max_students
    from   courses
    where  course_id = p_course_id;

    select count(*)
    into   v_active
    from   enrollments
    where  course_id = p_course_id
    and    status    = 'Active';

    return v_max_students - v_active;
Exception
    when NO_DATA_FOUND then
        return null;
END fn_seats_left;
/


-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimal places), or NULL if nothing is graded
-- Rules   : R7, R9
-- Author  :Umulisa Rugira Cynthia | id: 29581
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) return NUMBER
IS
    v_average NUMBER;
BEGIN

    SELECT ROUND(AVG(score), 2)
    INTO   v_average
    FROM   enrollments                  -- students with ungraded courses have a null average, not 0.00
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    RETURN v_average;
END fn_student_average;
/


-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', or the first rule that fails:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Umulisa Rugira Cynthia | id: 29581
-- ===========================================

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_count       NUMBER;
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    
    SELECT COUNT(*) INTO v_count
    FROM   students
    WHERE  student_id = p_student_id;          --  Does the student exist?

    IF v_count = 0 THEN
        RETURN 'STUDENT NOT FOUND';
    END IF;

   
    SELECT status, gpa INTO v_status, v_gpa   --  Is the student Active? (R1)
    FROM   students
    WHERE  student_id = p_student_id;

    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

   
    SELECT COUNT(*) INTO v_count
    FROM   courses
    WHERE  course_id = p_course_id;         --  Does the course exist?

    IF v_count = 0 THEN
        RETURN 'COURSE NOT FOUND';
    END IF;

    
    select COUNT(*) into v_count
    from   enrollments
    where  student_id = p_student_id                  -- Is the student already in this course? (R2)
    and   course_id  = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;


    IF fn_seats_left(p_course_id) <= 0 THEN               -- Is there a free seat? (R3, reuses fn_seats_left)
        RETURN 'COURSE FULL';
    END IF;

    
    select course_code into v_course_code
    FROM   courses                                               --  500-level courses need a GPA of at least 3.0 (R4)
    WHERE  course_id = p_course_id;                              --  The third character from the end is the first digit: CS501 -> 5
    IF SUBSTR(v_course_code, -3, 1) = '5' AND v_gpa < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- ---------------------------------------------------------------------
-- proof that the five functions work inside sql (real rows)
-- ---------------------------------------------------------------------

SELECT e.enrollment_id,
       fn_student_name(e.student_id)             AS student_name,
       e.score,
       fn_letter_grade(e.score)                  AS letter_Grade,
       fn_student_average(e.student_id)          AS average_score,
       fn_seats_left(e.course_id)                AS seats_left,
       fn_can_enroll(e.student_id, e.course_id)  AS can_enroll
FROM   enrollments e
WHERE  e.enrollment_id <= 10
ORDER  BY e.enrollment_id;