-- ============================================================================
-- Script : 03_procedures_master.sql
-- Purpose: Complete Phase 2 Core Procedures for AUCA Registrar Module
-- ============================================================================

-- 1. Log Action Procedure
CREATE OR REPLACE PROCEDURE pr_log_action (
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
    ) VALUES (
        registrar_log_seq.NEXTVAL,
        p_action,
        p_student_id,
        p_course_id,
        p_details
    );
END pr_log_action;
/

-- 2. Round Score Procedure
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- 3. Enroll Student Procedure
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER,
    p_message    OUT VARCHAR2
) IS
    v_check_result VARCHAR2(100);
    v_student_name VARCHAR2(100);
    v_course_code  VARCHAR2(20);
BEGIN
    v_check_result := fn_can_enroll(p_student_id, p_course_id);

    IF v_check_result = 'OK' THEN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id,
            enrollment_date,
            status
        ) VALUES (
            enrollment_seq.NEXTVAL,
            p_student_id,
            p_course_id,
            SYSDATE,
            'Active'
        );

        v_student_name := fn_student_name(p_student_id);
        
        SELECT course_code INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;

        pr_log_action(
            p_action     => 'ENROLL',
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => 'Enrolled successfully'
        );

        p_message := 'Enrolled: ' || v_student_name || ' in ' || v_course_code;
    ELSE
        pr_log_action(
            p_action     => 'ENROLL_REJECTED',
            p_student_id => p_student_id,
            p_course_id  => p_course_id,
            p_details    => v_check_result
        );

        p_message := 'Rejected: ' || v_check_result;
    END IF;
END pr_enroll_student;
/

-- 4. Record Score Procedure
CREATE OR REPLACE PROCEDURE pr_record_score (
    p_enrollment_id IN NUMBER,
    p_score         IN NUMBER,
    p_message       OUT VARCHAR2
) IS
    v_rounded_score NUMBER := p_score;
    v_grade         VARCHAR2(2);
    v_student_id    enrollments.student_id%TYPE;
    v_course_id     enrollments.course_id%TYPE;
BEGIN
    IF p_score < 0 OR p_score > 100 THEN
        BEGIN
            SELECT student_id, course_id INTO v_student_id, v_course_id
            FROM enrollments WHERE enrollment_id = p_enrollment_id;
            
            pr_log_action(
                p_action     => 'SCORE_REJECTED',
                p_student_id => v_student_id,
                p_course_id  => v_course_id,
                p_details    => 'Score ' || p_score || ' out of range (0-100)'
            );
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                NULL;
        END;
        
        p_message := 'Rejected, score unchanged';
        RETURN;
    END IF;

    pr_round_score(v_rounded_score);
    v_grade := fn_letter_grade(v_rounded_score);

    UPDATE enrollments
    SET score = v_rounded_score,
        grade = v_grade
    WHERE enrollment_id = p_enrollment_id;

    IF SQL%ROWCOUNT = 0 THEN
        p_message := 'Rejected, enrollment not found';
        RETURN;
    END IF;

    SELECT student_id, course_id INTO v_student_id, v_course_id
    FROM enrollments WHERE enrollment_id = p_enrollment_id;

    pr_log_action(
        p_action     => 'SCORE',
        p_student_id => v_student_id,
        p_course_id  => v_course_id,
        p_details    => 'Score updated to ' || v_rounded_score || ' (' || v_grade || ')'
    );

    p_message := 'Score saved: ' || v_rounded_score || ' (' || v_grade || ')';
END pr_record_score;
/

-- 5. Recalculate GPA Procedure
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
    p_student_id IN NUMBER,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
) IS
    v_avg_score NUMBER;
    v_calc_gpa  NUMBER;
BEGIN
    SELECT gpa INTO p_old_gpa
    FROM students
    WHERE student_id = p_student_id;

    v_avg_score := fn_student_average(p_student_id);

    IF v_avg_score IS NULL THEN
        p_new_gpa := p_old_gpa;
        RETURN;
    END IF;

    v_calc_gpa := LEAST(ROUND(v_avg_score / 25, 2), 4.00);
    p_new_gpa := v_calc_gpa;

    IF NVL(p_old_gpa, -1) <> NVL(p_new_gpa, -1) THEN
        UPDATE students
        SET gpa = p_new_gpa
        WHERE student_id = p_student_id;

        pr_log_action(
            p_action     => 'GPA_UPDATE',
            p_student_id => p_student_id,
            p_details    => 'GPA updated from ' || p_old_gpa || ' to ' || p_new_gpa
        );
    END IF;
END pr_recalculate_gpa;
/