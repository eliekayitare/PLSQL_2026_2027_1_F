-- ==========================================
-- Phase 2: Core Procedures
-- ==========================================

-- PROCEDURE: pr_log_action
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER DEFAULT NULL,
    p_course_id  IN NUMBER DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
    INSERT INTO registrar_log (
        log_id, action, student_id, course_id, details
    ) VALUES (
        registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details
    );
END;
/

-- PROCEDURE: pr_enroll_student
CREATE OR REPLACE PROCEDURE pr_enroll_student (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE,
    p_message    OUT VARCHAR2
) IS
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM students WHERE student_id = p_student_id;
    IF v_count = 0 THEN
        p_message := 'Rejected: STUDENT NOT FOUND';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'STUDENT NOT FOUND');
        RETURN;
    END IF;

    SELECT COUNT(*) INTO v_count FROM courses WHERE course_id = p_course_id;
    IF v_count = 0 THEN
        p_message := 'Rejected: COURSE NOT FOUND';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'COURSE NOT FOUND');
        RETURN;
    END IF;

    SELECT COUNT(*) INTO v_count FROM students WHERE student_id = p_student_id AND status = 'Active';
    IF v_count = 0 THEN
        p_message := 'Rejected: STUDENT NOT ACTIVE';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'STUDENT NOT ACTIVE');
        RETURN;
    END IF;
    
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE student_id = p_student_id AND course_id = p_course_id;
    IF v_count > 0 THEN
        p_message := 'Rejected: ALREADY ENROLLED';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
        RETURN;
    END IF;
    
    IF fn_seats_left(p_course_id) <= 0 THEN
        p_message := 'Rejected: COURSE FULL';
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'COURSE FULL');
        RETURN;
    END IF;
    
    INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
    VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active');
    
    pr_log_action('ENROLL', p_student_id, p_course_id, 'Enrolled successfully');
    p_message := 'Enrolled';
END;
/

-- PROCEDURE: pr_assign_score
CREATE OR REPLACE PROCEDURE pr_assign_score (
    p_enrollment_id IN enrollments.enrollment_id%TYPE,
    p_score         IN enrollments.score%TYPE,
    p_message       OUT VARCHAR2
) IS
    v_student_id enrollments.student_id%TYPE;
    v_course_id  enrollments.course_id%TYPE;
BEGIN
    IF p_score < 0 OR p_score > 100 THEN
        p_message := 'Rejected, score unchanged';
        pr_log_action('SCORE_REJECTED', NULL, NULL, 'Invalid score: ' || p_score);
        RETURN;
    END IF;

    SELECT student_id, course_id INTO v_student_id, v_course_id 
    FROM enrollments WHERE enrollment_id = p_enrollment_id;

    UPDATE enrollments 
    SET score = p_score, grade = fn_letter_grade(p_score) 
    WHERE enrollment_id = p_enrollment_id;
    
    p_message := 'Score saved: ' || p_score || ' (' || fn_letter_grade(p_score) || ')';
    pr_log_action('SCORE', v_student_id, v_course_id, p_message);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_message := 'Rejected, enrollment not found';
        pr_log_action('SCORE_REJECTED', NULL, NULL, 'Enrollment not found');
END;
/

-- PROCEDURE: pr_recalc_gpa
CREATE OR REPLACE PROCEDURE pr_recalc_gpa (
    p_student_id IN students.student_id%TYPE,
    p_old_gpa    OUT NUMBER,
    p_new_gpa    OUT NUMBER
) IS
    v_avg_score NUMBER;
BEGIN
    SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;

    SELECT NVL(AVG(score), 0) INTO v_avg_score 
    FROM enrollments 
    WHERE student_id = p_student_id AND score IS NOT NULL;

    p_new_gpa := ROUND(v_avg_score / 25, 2);

    UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, NULL, 'GPA updated from ' || p_old_gpa || ' to ' || p_new_gpa);
END;
/