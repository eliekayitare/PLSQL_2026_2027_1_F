-- ============================================================
-- File    : 03_procedures.sql
-- Phase   : 2 - Core procedures
-- Author  : Umulisa Rugira Cynthia | ID: 29581
-- Course  : INSY 8311 - Database Development with PL/SQL
-- ============================================================
SET SERVEROUTPUT ON;

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose  : inserts one row into REGISTRAR_LOG
-- Params   : p_action     IN registrar_log.action%TYPE
--            p_student_id IN registrar_log.student_id%TYPE
--            p_course_id  IN registrar_log.course_id%TYPE (default NULL)
--            p_details    IN registrar_log.details%TYPE   (default NULL)
-- Rules    : R8, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581
-- ===========================================

create or replace procedure pr_log_action (
    p_action     in registrar_log.action%type,
    p_student_id in registrar_log.student_id%type,
    p_course_id  in registrar_log.course_id%type default null,
    p_details    in registrar_log.details%type    default null
)
is
begin
    insert into registrar_log (log_id, action, student_id, course_id,
                               details, logged_by, logged_at)
    values (registrar_log_seq.nextval, p_action, p_student_id, p_course_id,
            p_details, user, sysdate);
end pr_log_action;
/


-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose  : rounds a score to the nearest 0.5
-- Params   : p_score IN OUT NUMBER
-- Rules    : R5, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
)
IS
BEGIN
    -- Double it, round to a whole number, halve it: 87.3 -> 174.6 -> 175 -> 87.5
    p_score := ROUND(p_score * 2) / 2;
END pr_round_score;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose  : enrolls a student in a course if all rules allow it
-- Params   : p_student_id IN  students.student_id%TYPE
--            p_course_id  IN  courses.course_id%TYPE
--            p_message    OUT VARCHAR2
-- Rules    : R1, R2, R3, R4 (through fn_can_enroll), R8, R9
-- Author   : Umulisa Rugira Cynthia | id: 29581
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN  students.student_id%TYPE,
    p_course_id  IN  courses.course_id%TYPE,
    p_message    OUT VARCHAR2
)
IS
    v_result      VARCHAR2(30);
    v_course_code courses.course_code%TYPE;
BEGIN
    -- Ask the function whether the enrollment is allowed
    v_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_result = 'OK' THEN
        -- New enrollment: today's date, Active, no grade or score yet
        INSERT INTO enrollments (enrollment_id, student_id, course_id,
                                 enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id,
                SYSDATE, 'Active');

        SELECT course_code INTO v_course_code
        FROM   courses
        WHERE  course_id = p_course_id;

        pr_log_action('ENROLL', p_student_id, p_course_id,
                      'Enrolled in ' || v_course_code);

        p_message := 'Enrolled: ' || fn_student_name(p_student_id)
                     || ' in ' || v_course_code;
    ELSE
        -- Nothing is inserted; the reason goes to the log
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_result);

        p_message := 'Rejected: ' || v_result;
    END IF;
END pr_enroll_student;
/
