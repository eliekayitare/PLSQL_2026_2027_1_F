-- PHASE 3

-- Step 1: Create the package specification

CREATE OR REPLACE PACKAGE registrar_pkg AS

    -- Enroll a student using course ID
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_id IN NUMBER,
        p_message OUT VARCHAR2
    );

    -- Enroll a student using course code (overloaded)
    PROCEDURE enroll_student(
        p_student_id IN NUMBER,
        p_course_code IN VARCHAR2,
        p_message OUT VARCHAR2
    );

    -- Record a student's score
    PROCEDURE record_score(
        p_enrollment_id IN NUMBER,
        p_score IN NUMBER,
        p_message OUT VARCHAR2
    );

    -- Recalculate a student's GPA
    PROCEDURE recalculate_gpa(
        p_student_id IN NUMBER,
        p_old_gpa OUT NUMBER,
        p_new_gpa OUT NUMBER
    );

    -- Display registrar session summary
    PROCEDURE print_session_summary;

    -- Reset session counters
    PROCEDURE reset_session;

END registrar_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';

-- Phase 3 – Step 2: Check the log table structure

DESC REGISTRAR_LOG;

DESC ENROLLMENTS;
SELECT line, text
FROM user_source
WHERE name = 'PR_LOG_ACTION'
AND type = 'PROCEDURE'
ORDER BY line;

SELECT column_name, data_default
FROM user_tab_columns
WHERE table_name = 'REGISTRAR_LOG'
AND column_name IN ('LOGGED_BY', 'LOGGED_AT');