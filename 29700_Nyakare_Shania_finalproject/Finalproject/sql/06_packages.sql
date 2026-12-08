-- ============================================================================
-- File: 06_packages.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Modular PL/SQL packages for DSMS Operations, DVSA-Calibrated Pass
--          Prediction, and Executive DBMS_OUTPUT Reporting
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- ============================================================================
-- 1. PKG_DSMS_OPERATIONS
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_dsms_operations AS
    PROCEDURE register_and_enroll_student(
        p_national_id      IN  VARCHAR2,
        p_full_name        IN  VARCHAR2,
        p_gender           IN  VARCHAR2,
        p_dob              IN  DATE,
        p_phone            IN  VARCHAR2,
        p_email            IN  VARCHAR2,
        p_package_id       IN  NUMBER,
        p_initial_payment  IN  NUMBER,
        p_payment_method   IN  VARCHAR2,
        p_receipt_ref      IN  VARCHAR2,
        p_recorded_by      IN  NUMBER,
        p_enrollment_id    OUT NUMBER
    );

    PROCEDURE record_tuition_payment(
        p_enrollment_id  IN NUMBER,
        p_amount         IN NUMBER,
        p_payment_method IN VARCHAR2,
        p_receipt_ref    IN VARCHAR2,
        p_recorded_by    IN NUMBER
    );

    PROCEDURE schedule_practical_lesson(
        p_enrollment_id IN NUMBER,
        p_instructor_id IN NUMBER,
        p_vehicle_id    IN NUMBER,
        p_lesson_date   IN DATE,
        p_time_slot     IN VARCHAR2,
        p_duration_hrs  IN NUMBER DEFAULT 2.0
    );

    PROCEDURE complete_practical_lesson(
        p_lesson_id     IN NUMBER,
        p_driving_score IN NUMBER,
        p_notes         IN VARCHAR2
    );

    PROCEDURE record_mock_test(
        p_enrollment_id IN NUMBER,
        p_instructor_id IN NUMBER,
        p_score         IN NUMBER,
        p_remarks       IN VARCHAR2
    );

    PROCEDURE book_road_test(
        p_enrollment_id IN NUMBER,
        p_instructor_id IN NUMBER,
        p_vehicle_id    IN NUMBER,
        p_test_date     IN DATE,
        p_test_center   IN VARCHAR2 DEFAULT 'Kigali Traffic Police Test Center'
    );

    PROCEDURE scan_vehicle_compliance(p_days_threshold IN NUMBER DEFAULT 14);
END pkg_dsms_operations;
/

CREATE OR REPLACE PACKAGE BODY pkg_dsms_operations AS

    PROCEDURE register_and_enroll_student(
        p_national_id      IN  VARCHAR2,
        p_full_name        IN  VARCHAR2,
        p_gender           IN  VARCHAR2,
        p_dob              IN  DATE,
        p_phone            IN  VARCHAR2,
        p_email            IN  VARCHAR2,
        p_package_id       IN  NUMBER,
        p_initial_payment  IN  NUMBER,
        p_payment_method   IN  VARCHAR2,
        p_receipt_ref      IN  VARCHAR2,
        p_recorded_by      IN  NUMBER,
        p_enrollment_id    OUT NUMBER
    ) IS
        v_student_id students.student_id%TYPE;
        v_req_hours  course_packages.base_required_hours%TYPE;
        v_fee        course_packages.tuition_fee%TYPE;
    BEGIN
        SELECT base_required_hours, tuition_fee
        INTO v_req_hours, v_fee
        FROM course_packages
        WHERE package_id = p_package_id AND is_active = 'Y';

        INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email)
        VALUES (p_national_id, p_full_name, p_gender, p_dob, p_phone, p_email)
        RETURNING student_id INTO v_student_id;

        INSERT INTO enrollments (
            student_id, package_id, required_hours, completed_hours,
            total_fee, amount_paid, tuition_balance, status
        ) VALUES (
            v_student_id, p_package_id, v_req_hours, 0,
            v_fee, 0, v_fee, 'ACTIVE'
        )
        RETURNING enrollment_id INTO p_enrollment_id;

        IF NVL(p_initial_payment, 0) > 0 THEN
            INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, recorded_by)
            VALUES (p_enrollment_id, p_initial_payment, p_payment_method, p_receipt_ref, p_recorded_by);
        END IF;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Enrolled ' || p_full_name || ' (Enrollment ID #' || p_enrollment_id || ').');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END register_and_enroll_student;

    PROCEDURE record_tuition_payment(
        p_enrollment_id  IN NUMBER,
        p_amount         IN NUMBER,
        p_payment_method IN VARCHAR2,
        p_receipt_ref    IN VARCHAR2,
        p_recorded_by    IN NUMBER
    ) IS
    BEGIN
        INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, recorded_by)
        VALUES (p_enrollment_id, p_amount, p_payment_method, p_receipt_ref, p_recorded_by);

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Payment of ' || p_amount || ' RWF recorded for Enrollment #' || p_enrollment_id || '.');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END record_tuition_payment;

    PROCEDURE schedule_practical_lesson(
        p_enrollment_id IN NUMBER,
        p_instructor_id IN NUMBER,
        p_vehicle_id    IN NUMBER,
        p_lesson_date   IN DATE,
        p_time_slot     IN VARCHAR2,
        p_duration_hrs  IN NUMBER DEFAULT 2.0
    ) IS
    BEGIN
        INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status)
        VALUES (p_enrollment_id, p_instructor_id, p_vehicle_id, TRUNC(p_lesson_date), p_time_slot, p_duration_hrs, 'SCHEDULED');

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Lesson scheduled for Enrollment #' || p_enrollment_id || ' on ' || TO_CHAR(p_lesson_date, 'YYYY-MM-DD') || ' (' || p_time_slot || ').');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END schedule_practical_lesson;

    PROCEDURE complete_practical_lesson(
        p_lesson_id     IN NUMBER,
        p_driving_score IN NUMBER,
        p_notes         IN VARCHAR2
    ) IS
    BEGIN
        UPDATE lessons
        SET status        = 'COMPLETED',
            driving_score = p_driving_score,
            notes         = p_notes
        WHERE lesson_id = p_lesson_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20020, 'Lesson ID ' || p_lesson_id || ' not found.');
        END IF;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Lesson #' || p_lesson_id || ' completed (Score: ' || p_driving_score || ').');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END complete_practical_lesson;

    PROCEDURE record_mock_test(
        p_enrollment_id IN NUMBER,
        p_instructor_id IN NUMBER,
        p_score         IN NUMBER,
        p_remarks       IN VARCHAR2
    ) IS
        v_result VARCHAR2(10);
    BEGIN
        v_result := CASE WHEN p_score >= 70 THEN 'PASS' ELSE 'FAIL' END;

        INSERT INTO mock_tests (enrollment_id, instructor_id, score, result, remarks)
        VALUES (p_enrollment_id, p_instructor_id, p_score, v_result, p_remarks);

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Mock test recorded for Enrollment #' || p_enrollment_id || ': Score=' || p_score || ' (' || v_result || ').');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END record_mock_test;

    PROCEDURE book_road_test(
        p_enrollment_id IN NUMBER,
        p_instructor_id IN NUMBER,
        p_vehicle_id    IN NUMBER,
        p_test_date     IN DATE,
        p_test_center   IN VARCHAR2 DEFAULT 'Kigali Traffic Police Test Center'
    ) IS
        v_attempt NUMBER;
    BEGIN
        SELECT NVL(MAX(attempt_number), 0) + 1
        INTO v_attempt
        FROM road_tests
        WHERE enrollment_id = p_enrollment_id;

        INSERT INTO road_tests (enrollment_id, instructor_id, vehicle_id, test_date, test_center, attempt_number, status)
        VALUES (p_enrollment_id, p_instructor_id, p_vehicle_id, TRUNC(p_test_date), p_test_center, v_attempt, 'SCHEDULED');

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Road test booked for Enrollment #' || p_enrollment_id || ' (Attempt #' || v_attempt || ').');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END book_road_test;

    PROCEDURE scan_vehicle_compliance(p_days_threshold IN NUMBER DEFAULT 14) IS
        CURSOR c_vehicles IS
            SELECT vehicle_id, plate_number, make_model, insurance_expiry, inspection_expiry
            FROM vehicles
            WHERE status <> 'RETIRED'
              AND (insurance_expiry <= TRUNC(SYSDATE) + p_days_threshold
                   OR inspection_expiry <= TRUNC(SYSDATE) + p_days_threshold);
        v_count NUMBER := 0;
    BEGIN
        FOR r IN c_vehicles LOOP
            INSERT INTO alerts (alert_type, severity, reference_id, message)
            VALUES (
                'VEHICLE_DEADLINE',
                CASE WHEN r.insurance_expiry < TRUNC(SYSDATE) OR r.inspection_expiry < TRUNC(SYSDATE)
                     THEN 'CRITICAL' ELSE 'WARNING' END,
                r.vehicle_id,
                'Fleet Compliance Alert for ' || r.plate_number || ' (' || r.make_model ||
                '): Insurance exp=' || TO_CHAR(r.insurance_expiry, 'YYYY-MM-DD') ||
                ', Inspection exp=' || TO_CHAR(r.inspection_expiry, 'YYYY-MM-DD')
            );
            v_count := v_count + 1;
        END LOOP;
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Fleet compliance scan complete: ' || v_count || ' alert(s) generated.');
    END scan_vehicle_compliance;

END pkg_dsms_operations;
/

-- ============================================================================
-- 2. PKG_DSMS_PREDICTION (Calibrated on 122,400 UK DVSA Historical Rows)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_dsms_prediction AS
    FUNCTION predict_student_pass_prob(p_enrollment_id IN NUMBER) RETURN NUMBER;
    PROCEDURE score_all_active_candidates;
END pkg_dsms_prediction;
/

CREATE OR REPLACE PACKAGE BODY pkg_dsms_prediction AS

    FUNCTION get_age_group(p_dob IN DATE) RETURN VARCHAR2 IS
        v_age NUMBER;
    BEGIN
        v_age := FLOOR(MONTHS_BETWEEN(TRUNC(SYSDATE), p_dob) / 12);
        IF v_age <= 20 THEN RETURN '17-20';
        ELSIF v_age <= 25 THEN RETURN '21-25';
        ELSIF v_age <= 35 THEN RETURN '26-35';
        ELSIF v_age <= 50 THEN RETURN '36-50';
        ELSE RETURN '51+';
        END IF;
    END get_age_group;

    FUNCTION predict_student_pass_prob(p_enrollment_id IN NUMBER) RETURN NUMBER IS
        v_gender       students.gender%TYPE;
        v_dob          students.date_of_birth%TYPE;
        v_age_grp      VARCHAR2(15);
        v_req_hrs      NUMBER;
        v_comp_hrs     NUMBER;
        v_dvsa_base    NUMBER;
        v_avg_lesson   NUMBER;
        v_avg_mock     NUMBER;
        v_hrs_ratio    NUMBER;
        v_final_prob   NUMBER;
    BEGIN
        SELECT s.gender, s.date_of_birth, e.required_hours, e.completed_hours
        INTO v_gender, v_dob, v_req_hrs, v_comp_hrs
        FROM enrollments e
        JOIN students s ON s.student_id = e.student_id
        WHERE e.enrollment_id = p_enrollment_id;

        v_age_grp := get_age_group(v_dob);

        -- Query UK DVSA historical pass rate benchmark for matching gender & age group
        SELECT NVL(ROUND(SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) * 100, 2), 48.0)
        INTO v_dvsa_base
        FROM hist_gov_driving_tests
        WHERE gender = CASE WHEN v_gender IN ('Male', 'Female') THEN v_gender ELSE 'Male' END
          AND age_group = v_age_grp;

        -- Average practical lesson score
        SELECT NVL(AVG(driving_score), 65.0)
        INTO v_avg_lesson
        FROM lessons
        WHERE enrollment_id = p_enrollment_id
          AND status = 'COMPLETED'
          AND driving_score IS NOT NULL;

        -- Average mock exam score
        SELECT NVL(AVG(score), 60.0)
        INTO v_avg_mock
        FROM mock_tests
        WHERE enrollment_id = p_enrollment_id;

        v_hrs_ratio := LEAST(100, ROUND((v_comp_hrs / GREATEST(v_req_hrs, 1)) * 100, 2));

        -- Weighted hybrid score: 25% DVSA prior + 30% lesson score + 30% mock score + 15% practice completion
        v_final_prob := ROUND(
            (0.25 * v_dvsa_base) +
            (0.30 * v_avg_lesson) +
            (0.30 * v_avg_mock) +
            (0.15 * v_hrs_ratio),
            2
        );

        RETURN LEAST(99.0, GREATEST(5.0, v_final_prob));
    END predict_student_pass_prob;

    PROCEDURE score_all_active_candidates IS
        CURSOR c_active IS
            SELECT e.enrollment_id, s.full_name
            FROM enrollments e
            JOIN students s ON s.student_id = e.student_id
            WHERE e.status = 'ACTIVE'
            ORDER BY e.enrollment_id;

        v_prob NUMBER(5,2);
        v_risk VARCHAR2(15);
    BEGIN
        DELETE FROM pass_predictions;

        FOR r IN c_active LOOP
            v_prob := predict_student_pass_prob(r.enrollment_id);

            IF v_prob >= 75 THEN
                v_risk := 'LOW_RISK';
            ELSIF v_prob >= 62 THEN
                v_risk := 'MODERATE_RISK';
            ELSE
                v_risk := 'HIGH_RISK';
            END IF;

            INSERT INTO pass_predictions (enrollment_id, model_used, predicted_pass_prob, risk_level)
            VALUES (r.enrollment_id, 'DVSA_HYBRID_SCORER_V1', v_prob, v_risk);

            IF v_risk = 'HIGH_RISK' THEN
                INSERT INTO alerts (alert_type, severity, reference_id, message)
                VALUES (
                    'HIGH_RISK_CANDIDATE',
                    'WARNING',
                    r.enrollment_id,
                    'High road-test failure risk for ' || r.full_name || ' (Enrollment #' || r.enrollment_id ||
                    ', Predicted Pass Prob = ' || v_prob || '%). Recommend extra coaching.'
                );
            END IF;
        END LOOP;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('AI Pass Prediction scoring completed for all ACTIVE enrollments.');
    END score_all_active_candidates;

END pkg_dsms_prediction;
/

-- ============================================================================
-- 3. PKG_DSMS_REPORTS (Executive DBMS_OUTPUT Reporting)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_dsms_reports AS
    PROCEDURE print_executive_dashboard;
END pkg_dsms_reports;
/

CREATE OR REPLACE PACKAGE BODY pkg_dsms_reports AS

    PROCEDURE print_executive_dashboard IS
        v_students      NUMBER;
        v_active_enr    NUMBER;
        v_collected     NUMBER;
        v_outstanding   NUMBER;
        v_dvsa_rows     NUMBER;
        v_dvsa_pass_pct NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_students FROM students;
        SELECT COUNT(*) INTO v_active_enr FROM enrollments WHERE status = 'ACTIVE';
        SELECT NVL(SUM(amount_paid), 0), NVL(SUM(tuition_balance), 0)
        INTO v_collected, v_outstanding
        FROM enrollments;

        SELECT COUNT(*), ROUND(SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) * 100, 2)
        INTO v_dvsa_rows, v_dvsa_pass_pct
        FROM hist_gov_driving_tests;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('       DRIVING SCHOOL MANAGEMENT SYSTEM (DSMS) - EXECUTIVE REPORT   ');
        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('Total Registered Learners : ' || v_students);
        DBMS_OUTPUT.PUT_LINE('Active Enrollments        : ' || v_active_enr);
        DBMS_OUTPUT.PUT_LINE('Tuition Collected (RWF)   : ' || TO_CHAR(v_collected, '999,999,990'));
        DBMS_OUTPUT.PUT_LINE('Tuition Outstanding (RWF) : ' || TO_CHAR(v_outstanding, '999,999,990'));
        DBMS_OUTPUT.PUT_LINE('UK DVSA Benchmark Rows    : ' || TO_CHAR(v_dvsa_rows, '999,999,990') || ' (Overall Pass Rate: ' || v_dvsa_pass_pct || '%)');
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('CANDIDATE READINESS & PASS PROBABILITY RANKING:');

        FOR r IN (
            SELECT e.enrollment_id,
                   s.full_name,
                   e.completed_hours || '/' || e.required_hours AS hrs,
                   e.tuition_balance,
                   p.predicted_pass_prob,
                   p.risk_level
            FROM enrollments e
            JOIN students s ON s.student_id = e.student_id
            LEFT JOIN pass_predictions p ON p.enrollment_id = e.enrollment_id
            ORDER BY p.predicted_pass_prob DESC NULLS LAST
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                '  #' || r.enrollment_id || ' | ' || RPAD(r.full_name, 22) ||
                ' | Hrs: ' || RPAD(r.hrs, 8) ||
                ' | Bal: ' || LPAD(TO_CHAR(r.tuition_balance), 7) ||
                ' | PassProb: ' || LPAD(NVL(TO_CHAR(r.predicted_pass_prob), 'N/A'), 5) || '%' ||
                ' | ' || NVL(r.risk_level, 'UNSCORED')
            );
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('====================================================================');
    END print_executive_dashboard;

END pkg_dsms_reports;
/

-- Verify all 3 packages compiled with STATUS = VALID
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PKG_DSMS_OPERATIONS', 'PKG_DSMS_PREDICTION', 'PKG_DSMS_REPORTS')
ORDER BY object_name, object_type;