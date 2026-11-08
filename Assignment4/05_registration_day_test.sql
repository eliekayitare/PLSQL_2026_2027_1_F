
SET SERVEROUTPUT ON;

-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
-- Student: Dushimimana Rukundo Bless
-- ID: 20251SEN476

SAVEPOINT phase4_start;

DECLARE
    v_message       VARCHAR2(400);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;
    v_start_log_id  registrar_log.log_id%TYPE;
    v_count         NUMBER;
BEGIN
    SELECT NVL(MAX(log_id), 0)
    INTO v_start_log_id
    FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('===== PHASE 4 INTEGRATION TEST =====');

    -- 1. Prepare test conditions
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1142;

    UPDATE courses
    SET max_students = (
        SELECT COUNT(*)
        FROM enrollments
        WHERE course_id = 190
          AND status = 'Active'
    )
    WHERE course_id = 190;

    DBMS_OUTPUT.PUT_LINE('Test conditions prepared.');

    -- 2. Enrollment tests

    -- Successful enrollment
    pr_enroll_student(1141, 180, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 1: ' || v_message);

    -- Duplicate enrollment
    pr_enroll_student(1141, 176, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 2: ' || v_message);

    -- GPA too low for 500-level course
    pr_enroll_student(1150, 185, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 3: ' || v_message);

    -- Suspended student
    pr_enroll_student(1142, 180, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 4: ' || v_message);

    -- Course full
    pr_enroll_student(1141, 190, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 5: ' || v_message);

    -- Student not found
    pr_enroll_student(9999, 176, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 6: ' || v_message);

    -- Course not found
    pr_enroll_student(1141, 999, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 7: ' || v_message);

    -- 3. Score recording tests

    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1141
      AND course_id = 180;

    -- Score rounding: 87.3 should become 87.5
    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 8: ' || v_message);

    -- Valid score update on existing enrollment
    pr_record_score(936, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 9: ' || v_message);

    -- Invalid score
    pr_record_score(947, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 10: ' || v_message);

    -- Nonexistent enrollment
    pr_record_score(999999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('Test 11: ' || v_message);

    -- 4. GPA recalculation
    pr_recalculate_gpa(
        1141,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE(
        'Test 12: Student 1141 GPA: ' ||
        v_old_gpa || ' -> ' || v_new_gpa
    );

    -- 5. Course report
    DBMS_OUTPUT.PUT_LINE('===== COMPUTER SCIENCE REPORT =====');
    pr_course_report('Computer Science');

    -- 6. Registrar log summary
    DBMS_OUTPUT.PUT_LINE('===== REGISTRAR LOG SUMMARY =====');

    FOR r IN (
        SELECT action, COUNT(*) AS total
        FROM registrar_log
        WHERE log_id > v_start_log_id
        GROUP BY action
        ORDER BY action
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(r.action || ': ' || r.total);
    END LOOP;

    SELECT COUNT(*)
    INTO v_count
    FROM registrar_log
    WHERE log_id > v_start_log_id;

    DBMS_OUTPUT.PUT_LINE('Total test log entries: ' || v_count);

    -- 7. Roll back all test changes
    ROLLBACK TO phase4_start;

    DBMS_OUTPUT.PUT_LINE('===== TEST DATA ROLLED BACK =====');

END;
/