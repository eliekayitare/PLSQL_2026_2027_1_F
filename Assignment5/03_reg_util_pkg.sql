-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 2: SHARED UTILITY PACKAGE

CREATE OR REPLACE PACKAGE reg_util_pkg AS
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name(p_first_name IN VARCHAR2,
                           p_last_name  IN VARCHAR2) RETURN VARCHAR2;

    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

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
        RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
               * reg_constants_pkg.c_round_step;
    END round_score;

    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_name VARCHAR2(120);
    BEGIN
        SELECT TRIM(first_name || ' ' || last_name)
        INTO v_name
        FROM STUDENTS
        WHERE student_id = p_student_id;
        RETURN v_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    FUNCTION student_name(p_first_name IN VARCHAR2,
                          p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name) || ' ' || TRIM(p_last_name));
    END student_name;

    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max NUMBER;
        v_active NUMBER;
    BEGIN
        SELECT max_students INTO v_max
        FROM COURSES
        WHERE course_id = p_course_id;

        SELECT COUNT(*) INTO v_active
        FROM ENROLLMENTS
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_enrollment_active;

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id NUMBER;
    BEGIN
        SELECT course_id INTO v_course_id
        FROM COURSES
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        -- Delegate the calculation to the NUMBER overload.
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
        RETURN 'RWF ' || TO_CHAR(ROUND(p_amount), 'FM999G999G999G999G990');
    END format_rwf;
END reg_util_pkg;
/

SHOW ERRORS PACKAGE reg_util_pkg;
SHOW ERRORS PACKAGE BODY reg_util_pkg;

-- Overloading note:
-- Oracle selects an overload from the number and datatypes of the arguments.
-- student_name(NUMBER) is distinct from student_name(VARCHAR2, VARCHAR2);
-- seats_left(NUMBER) is distinct from seats_left(VARCHAR2). Two one-argument
-- NUMBER overloads would have the same signature and cannot be distinguished.

-- SELECT proof: functions are called on real rows and do not modify data.
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id) AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
       reg_util_pkg.letter_grade(e.score) AS calculated_grade,
       reg_util_pkg.round_score(e.score) AS rounded_score,
       reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
       reg_util_pkg.format_rwf(150000) AS sample_amount
FROM STUDENTS s
JOIN ENROLLMENTS e ON e.student_id = s.student_id
JOIN COURSES c ON c.course_id = e.course_id
WHERE ROWNUM <= 10;
