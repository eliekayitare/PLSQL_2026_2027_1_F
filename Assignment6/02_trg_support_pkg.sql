
-- Assignment 6: Trigger Support Package
-- Purpose: Centralize trigger error messages and maintenance mode.
-- Author: Melissa Fred
-- Student ID: 20251SEN184

CREATE OR REPLACE PACKAGE trg_support_pkg AS

    c_err_invalid_student  CONSTANT PLS_INTEGER := -20101;
    c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
    c_err_course_full      CONSTANT PLS_INTEGER := -20103;
    c_err_invalid_score    CONSTANT PLS_INTEGER := -20104;
    c_err_grade_change     CONSTANT PLS_INTEGER := -20105;
    c_err_course_in_use    CONSTANT PLS_INTEGER := -20106;
    c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
    c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
    c_err_gpa_too_low      CONSTANT PLS_INTEGER := -20109;

    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    );

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

    FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

    g_maintenance_mode BOOLEAN := FALSE;

    FUNCTION error_message(p_code IN PLS_INTEGER)
        RETURN VARCHAR2
    IS
    BEGIN
        CASE p_code
            WHEN c_err_invalid_student THEN
                RETURN 'Invalid student information';
            WHEN c_err_student_not_active THEN
                RETURN 'Only active students can enroll';
            WHEN c_err_course_full THEN
                RETURN 'Course capacity has been reached';
            WHEN c_err_invalid_score THEN
                RETURN 'Score must be between 0 and 100';
            WHEN c_err_grade_change THEN
                RETURN 'Grade cannot change without a score change';
            WHEN c_err_course_in_use THEN
                RETURN 'Course cannot be deleted while enrollments exist';
            WHEN c_err_capacity_too_low THEN
                RETURN 'Maximum capacity cannot be below active enrollments';
            WHEN c_err_maintenance_mode THEN
                RETURN 'Enrollment changes are blocked during maintenance';
            WHEN c_err_gpa_too_low THEN
                RETURN 'GPA must be at least 3.0 for 500-level courses';
            ELSE
                RETURN 'Unknown trigger error';
        END CASE;
    END error_message;

    PROCEDURE raise_error(
        p_code   IN PLS_INTEGER,
        p_detail IN VARCHAR2 DEFAULT NULL
    )
    IS
        v_message VARCHAR2(4000);
    BEGIN
        v_message := error_message(p_code);

        IF p_detail IS NOT NULL THEN
            v_message := v_message || ': ' || p_detail;
        END IF;

        RAISE_APPLICATION_ERROR(p_code, v_message);
    END raise_error;

    PROCEDURE set_maintenance_mode(p_on IN BOOLEAN)
    IS
    BEGIN
        g_maintenance_mode := p_on;
    END set_maintenance_mode;

    FUNCTION is_maintenance_mode RETURN BOOLEAN
    IS
    BEGIN
        RETURN g_maintenance_mode;
    END is_maintenance_mode;

END trg_support_pkg;
/
