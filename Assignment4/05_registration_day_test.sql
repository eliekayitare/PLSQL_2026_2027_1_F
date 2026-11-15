SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 0. Base report procedure: pr_course_report
CREATE OR REPLACE PROCEDURE pr_course_report (
    p_department IN VARCHAR2
) IS
BEGIN
    DBMS_OUTPUT.PUT_LINE('Course Report for Department: ' || p_department);
    FOR r IN (
        SELECT c.course_code, c.course_name, COUNT(e.enrollment_id) AS enrolled_count
        FROM courses c
        LEFT JOIN enrollments e ON c.course_id = e.course_id AND UPPER(e.status) = 'ACTIVE'
        WHERE UPPER(c.department) = UPPER(p_department)
        GROUP BY c.course_code, c.course_name
        ORDER BY c.course_code
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('  -> ' || r.course_code || ': ' || r.course_name || ' (Active Enrollments: ' || r.enrolled_count || ')');
    END LOOP;
END pr_course_report;
/

-- 1. Helper function: fn_seats_left
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN NUMBER
) RETURN NUMBER IS
    v_max_seats NUMBER;
    v_enrolled  NUMBER;
BEGIN
    SELECT max_students
    INTO v_max_seats
    FROM courses
    WHERE course_id = p_course_id;

    SELECT COUNT(*)
    INTO v_enrolled
    FROM enrollments
    WHERE course_id = p_course_id
      AND UPPER(status) = 'ACTIVE';

    RETURN v_max_seats - v_enrolled;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END fn_seats_left;
/

-- 2. Logging procedure
CREATE OR REPLACE PROCEDURE pr_log_action (
    p_action     IN VARCHAR2,
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER DEFAULT NULL,
    p_details    IN VARCHAR2 DEFAULT NULL
) IS
BEGIN
    INSERT INTO registrar_log (
        log_id, action, student_id, course_id, details
    ) VALUES (
        registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details
    );
END pr_log_action;
/

-- 3. Round score procedure
CREATE OR REPLACE PROCEDURE pr_round_score (
    p_score IN OUT NUMBER
) IS
BEGIN
    IF p_score IS NOT NULL THEN
        p_score := ROUND(p_score * 2) / 2;
    END IF;
END pr_round_score;
/

-- 4. Function: fn_can_enroll
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN NUMBER,
    p_course_id  IN NUMBER
) RETURN VARCHAR2 IS
    v_exists    NUMBER;
    v_status    students.status%TYPE;
    v_seats     NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_exists
    FROM enrollments
    WHERE student_id = p_student_id
      AND course_id = p_course_id
      AND UPPER(status) = 'ACTIVE';

    IF v_exists > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    BEGIN
        SELECT status
        INTO v_status
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    IF UPPER(v_status) <> 'ACTIVE' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    v_seats := fn_seats_left(p_course_id);
    IF v_seats IS NULL THEN
        RETURN 'COURSE NOT FOUND';
    ELSIF v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- 5. Enroll Student Procedure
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
            enrollment_id, student_id, course_id, enrollment_date, status
        ) VALUES (
            enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active'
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

-- 6. Record Score Procedure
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

-- 7. Recalculate GPA Procedure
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

-- ============================================================================
-- INTEGRATION TEST BLOCK (Phase 4)
-- ============================================================================
DECLARE
    v_msg VARCHAR2(200);
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
    v_enr_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('============================================================');
    DBMS_OUTPUT.PUT_LINE('AUCA REGISTRAR MODULE - REGISTRATION DAY INTEGRATION TEST');
    DBMS_OUTPUT.PUT_LINE('============================================================');

    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('[Step 1] Test conditions applied.');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

    DBMS_OUTPUT.PUT_LINE('[Step 2] Processing Enrollment Requests:');
    FOR r IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
        SELECT 1001, 101 FROM dual UNION ALL
        SELECT 1016, 110 FROM dual UNION ALL
        SELECT 1049, 104 FROM dual UNION ALL
        SELECT 1020, 115 FROM dual UNION ALL
        SELECT 9999, 101 FROM dual UNION ALL
        SELECT 1030, 999 FROM dual
    ) LOOP
        pr_enroll_student(
            p_student_id => r.student_id,
            p_course_id  => r.course_id,
            p_message    => v_msg
        );
        DBMS_OUTPUT.PUT_LINE('  -> ' || v_msg);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

    DBMS_OUTPUT.PUT_LINE('[Step 3] Recording Scores:');
    BEGIN
        SELECT enrollment_id INTO v_enr_id
        FROM enrollments
        WHERE student_id = 1010 AND course_id = 103;
        
        pr_record_score(v_enr_id, 87.3, v_msg);
        DBMS_OUTPUT.PUT_LINE('  -> T8: ' || v_msg);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('  -> T8 Error: Enrollment not found');
    END;

    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('  -> T9: ' || v_msg);

    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('  -> T10: ' || v_msg);

    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('  -> T11: ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

    DBMS_OUTPUT.PUT_LINE('[Step 4] Recalculating GPAs:');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('  -> Student 1001 GPA: ' || v_old_gpa || ' -> ' || v_new_gpa);

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('  -> Student 1010 GPA: ' || v_old_gpa || ' -> ' || v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

    DBMS_OUTPUT.PUT_LINE('[Step 5] Generating Course Report for Computer Science:');
    pr_course_report('Computer Science');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

    DBMS_OUTPUT.PUT_LINE('[Step 6] Registrar Log Summary for this run:');
    FOR rec IN (
        SELECT action, COUNT(*) AS cnt
        FROM registrar_log
        GROUP BY action
        ORDER BY action
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('  -> Action: ' || rec.action || ' = ' || rec.cnt);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Test execution completed. Issuing ROLLBACK.');
    
    ROLLBACK;
END;
/