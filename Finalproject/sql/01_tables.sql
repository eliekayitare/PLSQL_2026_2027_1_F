-- ============================================================================
-- File: 01_tables.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Create 15 normalized relational tables with PKs, FKs, and CHECKs
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- 1. APP_USERS: Staff and analyst accounts with role-based access & active lock
CREATE TABLE app_users (
    user_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username      VARCHAR2(50)  NOT NULL UNIQUE,
    full_name     VARCHAR2(100) NOT NULL,
    email         VARCHAR2(120) NOT NULL UNIQUE,
    password_hash VARCHAR2(256) NOT NULL,
    role          VARCHAR2(20)  NOT NULL
                  CONSTRAINT chk_users_role CHECK (role IN ('ADMIN', 'REGISTRAR', 'INSTRUCTOR', 'ANALYST')),
    is_active     CHAR(1)       DEFAULT 'Y' NOT NULL
                  CONSTRAINT chk_users_active CHECK (is_active IN ('Y', 'N')),
    created_at    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

-- 2. INSTRUCTORS: Driving teachers linked to APP_USERS
CREATE TABLE instructors (
    instructor_id    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id          NUMBER        NOT NULL UNIQUE
                     CONSTRAINT fk_inst_user REFERENCES app_users(user_id),
    license_number   VARCHAR2(30)  NOT NULL UNIQUE,
    phone            VARCHAR2(25)  NOT NULL,
    hire_date        DATE          DEFAULT TRUNC(SYSDATE) NOT NULL,
    specialization   VARCHAR2(30)  DEFAULT 'MANUAL_AND_AUTO' NOT NULL
                     CONSTRAINT chk_inst_spec CHECK (specialization IN ('MANUAL', 'AUTOMATIC', 'MANUAL_AND_AUTO'))
);

-- 3. STUDENTS: Learner profiles with demographic fields matching DVSA analytics
CREATE TABLE students (
    student_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    national_id       VARCHAR2(30)  NOT NULL UNIQUE,
    full_name         VARCHAR2(100) NOT NULL,
    gender            VARCHAR2(10)  NOT NULL
                      CONSTRAINT chk_stud_gender CHECK (gender IN ('Male', 'Female', 'Other')),
    date_of_birth     DATE          NOT NULL,
    phone             VARCHAR2(25)  NOT NULL,
    email             VARCHAR2(120),
    license_category  VARCHAR2(10)  DEFAULT 'B' NOT NULL
                      CONSTRAINT chk_stud_cat CHECK (license_category IN ('A', 'B', 'C', 'D')),
    registration_date DATE          DEFAULT TRUNC(SYSDATE) NOT NULL
);

-- 4. COURSE_PACKAGES: Driving course tiers, fees, and base required practice hours
CREATE TABLE course_packages (
    package_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    package_code        VARCHAR2(20)  NOT NULL UNIQUE,
    package_name        VARCHAR2(100) NOT NULL,
    transmission_type   VARCHAR2(15)  NOT NULL
                        CONSTRAINT chk_pkg_trans CHECK (transmission_type IN ('MANUAL', 'AUTOMATIC')),
    base_required_hours NUMBER(5,1)   DEFAULT 20 NOT NULL
                        CONSTRAINT chk_pkg_hours CHECK (base_required_hours >= 20),
    tuition_fee         NUMBER(12,2)  NOT NULL
                        CONSTRAINT chk_pkg_fee CHECK (tuition_fee > 0),
    is_active           CHAR(1)       DEFAULT 'Y' NOT NULL
                        CONSTRAINT chk_pkg_active CHECK (is_active IN ('Y', 'N'))
);

-- 5. ENROLLMENTS: Links students to course packages, tracks hours & tuition balance
CREATE TABLE enrollments (
    enrollment_id         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id            NUMBER       NOT NULL
                          CONSTRAINT fk_enr_student REFERENCES students(student_id),
    package_id            NUMBER       NOT NULL
                          CONSTRAINT fk_enr_package REFERENCES course_packages(package_id),
    enrolled_date         DATE         DEFAULT TRUNC(SYSDATE) NOT NULL,
    required_hours        NUMBER(5,1)  DEFAULT 20 NOT NULL
                          CONSTRAINT chk_enr_req_hrs CHECK (required_hours >= 20),
    completed_hours       NUMBER(5,1)  DEFAULT 0 NOT NULL
                          CONSTRAINT chk_enr_comp_hrs CHECK (completed_hours >= 0),
    total_fee             NUMBER(12,2) NOT NULL
                          CONSTRAINT chk_enr_tot_fee CHECK (total_fee > 0),
    amount_paid           NUMBER(12,2) DEFAULT 0 NOT NULL
                          CONSTRAINT chk_enr_amt_paid CHECK (amount_paid >= 0),
    tuition_balance       NUMBER(12,2) NOT NULL
                          CONSTRAINT chk_enr_balance CHECK (tuition_balance >= 0),
    status                VARCHAR2(20) DEFAULT 'ACTIVE' NOT NULL
                          CONSTRAINT chk_enr_status CHECK (status IN ('ACTIVE', 'COMPLETED', 'DROPPED')),
    CONSTRAINT uq_student_active_pkg UNIQUE (student_id, package_id)
);

-- 6. PAYMENTS: Tuition installments recorded by Registrars
CREATE TABLE payments (
    payment_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    enrollment_id   NUMBER       NOT NULL
                    CONSTRAINT fk_pay_enrollment REFERENCES enrollments(enrollment_id),
    amount          NUMBER(12,2) NOT NULL
                    CONSTRAINT chk_pay_amount CHECK (amount > 0),
    payment_method  VARCHAR2(25) NOT NULL
                    CONSTRAINT chk_pay_method CHECK (payment_method IN ('CASH', 'MOBILE_MONEY', 'BANK_TRANSFER', 'CARD')),
    receipt_ref     VARCHAR2(40) NOT NULL UNIQUE,
    payment_date    DATE         DEFAULT TRUNC(SYSDATE) NOT NULL,
    recorded_by     NUMBER       NOT NULL
                    CONSTRAINT fk_pay_user REFERENCES app_users(user_id)
);

-- 7. VEHICLES: School training cars with insurance, inspection, and repair gates
CREATE TABLE vehicles (
    vehicle_id         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    plate_number       VARCHAR2(20) NOT NULL UNIQUE,
    make_model         VARCHAR2(60) NOT NULL,
    transmission_type  VARCHAR2(15) NOT NULL
                       CONSTRAINT chk_veh_trans CHECK (transmission_type IN ('MANUAL', 'AUTOMATIC')),
    insurance_expiry   DATE         NOT NULL,
    inspection_expiry  DATE         NOT NULL,
    next_service_date  DATE         NOT NULL,
    odometer_km        NUMBER(10,1) DEFAULT 0 NOT NULL,
    status             VARCHAR2(20) DEFAULT 'AVAILABLE' NOT NULL
                       CONSTRAINT chk_veh_status CHECK (status IN ('AVAILABLE', 'IN_SERVICE', 'NEEDS_REPAIR', 'RETIRED'))
);

-- 8. VEHICLE_MAINTENANCE_LOGS: Repair reports and maintenance history
CREATE TABLE vehicle_maintenance_logs (
    log_id         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vehicle_id     NUMBER        NOT NULL
                   CONSTRAINT fk_maint_vehicle REFERENCES vehicles(vehicle_id),
    reported_by    NUMBER        NOT NULL
                   CONSTRAINT fk_maint_user REFERENCES app_users(user_id),
    issue_type     VARCHAR2(30)  NOT NULL
                   CONSTRAINT chk_maint_type CHECK (issue_type IN ('ROUTINE_SERVICE', 'INSPECTION_RENEWAL', 'INSURANCE_RENEWAL', 'REPAIR_ISSUE')),
    description    VARCHAR2(300) NOT NULL,
    cost           NUMBER(12,2)  DEFAULT 0 NOT NULL,
    reported_date  DATE          DEFAULT TRUNC(SYSDATE) NOT NULL,
    resolved_flag  CHAR(1)       DEFAULT 'N' NOT NULL
                   CONSTRAINT chk_maint_resolved CHECK (resolved_flag IN ('Y', 'N'))
);

-- 9. LESSONS: Scheduled & completed practical driving sessions
CREATE TABLE lessons (
    lesson_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    enrollment_id  NUMBER        NOT NULL
                   CONSTRAINT fk_les_enrollment REFERENCES enrollments(enrollment_id),
    instructor_id  NUMBER        NOT NULL
                   CONSTRAINT fk_les_instructor REFERENCES instructors(instructor_id),
    vehicle_id     NUMBER        NOT NULL
                   CONSTRAINT fk_les_vehicle REFERENCES vehicles(vehicle_id),
    lesson_date    DATE          NOT NULL,
    time_slot      VARCHAR2(20)  NOT NULL
                   CONSTRAINT chk_les_slot CHECK (time_slot IN ('08:00-10:00', '10:00-12:00', '14:00-16:00', '16:00-18:00')),
    duration_hours NUMBER(3,1)   DEFAULT 2.0 NOT NULL
                   CONSTRAINT chk_les_dur CHECK (duration_hours > 0 AND duration_hours <= 4),
    status         VARCHAR2(20)  DEFAULT 'SCHEDULED' NOT NULL
                   CONSTRAINT chk_les_status CHECK (status IN ('SCHEDULED', 'COMPLETED', 'CANCELLED')),
    driving_score  NUMBER(5,2)
                   CONSTRAINT chk_les_score CHECK (driving_score BETWEEN 0 AND 100),
    notes          VARCHAR2(300)
);

-- 10. MOCK_TESTS: Internal practice exams (2 failures trigger +4 remedial hours)
CREATE TABLE mock_tests (
    mock_test_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    enrollment_id  NUMBER        NOT NULL
                   CONSTRAINT fk_mock_enrollment REFERENCES enrollments(enrollment_id),
    instructor_id  NUMBER        NOT NULL
                   CONSTRAINT fk_mock_instructor REFERENCES instructors(instructor_id),
    test_date      DATE          DEFAULT TRUNC(SYSDATE) NOT NULL,
    score          NUMBER(5,2)   NOT NULL
                   CONSTRAINT chk_mock_score CHECK (score BETWEEN 0 AND 100),
    result         VARCHAR2(10)  NOT NULL
                   CONSTRAINT chk_mock_result CHECK (result IN ('PASS', 'FAIL')),
    remarks        VARCHAR2(300)
);

-- 11. ROAD_TESTS: Official national driving test bookings and outcomes
CREATE TABLE road_tests (
    road_test_id   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    enrollment_id  NUMBER        NOT NULL
                   CONSTRAINT fk_road_enrollment REFERENCES enrollments(enrollment_id),
    instructor_id  NUMBER        NOT NULL
                   CONSTRAINT fk_road_instructor REFERENCES instructors(instructor_id),
    vehicle_id     NUMBER        NOT NULL
                   CONSTRAINT fk_road_vehicle REFERENCES vehicles(vehicle_id),
    test_date      DATE          NOT NULL,
    test_center    VARCHAR2(80)  DEFAULT 'Kigali Traffic Police Test Center' NOT NULL,
    attempt_number NUMBER(2)     DEFAULT 1 NOT NULL
                   CONSTRAINT chk_road_attempt CHECK (attempt_number >= 1),
    status         VARCHAR2(20)  DEFAULT 'SCHEDULED' NOT NULL
                   CONSTRAINT chk_road_status CHECK (status IN ('SCHEDULED', 'PASS', 'FAIL', 'CANCELLED')),
    examiner_notes VARCHAR2(300)
);

-- 12. ALERTS: Automated notifications for remedial hours, vehicle deadlines & risk
CREATE TABLE alerts (
    alert_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    alert_type     VARCHAR2(30)  NOT NULL
                   CONSTRAINT chk_alert_type CHECK (alert_type IN ('VEHICLE_DEADLINE', 'VEHICLE_REPAIR', 'REMEDIAL_HOURS', 'HIGH_RISK_CANDIDATE')),
    severity       VARCHAR2(15)  DEFAULT 'WARNING' NOT NULL
                   CONSTRAINT chk_alert_sev CHECK (severity IN ('INFO', 'WARNING', 'CRITICAL')),
    reference_id   NUMBER        NOT NULL,
    message        VARCHAR2(400) NOT NULL,
    is_resolved    CHAR(1)       DEFAULT 'N' NOT NULL
                   CONSTRAINT chk_alert_res CHECK (is_resolved IN ('Y', 'N')),
    created_at     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

-- 13. AUDIT_LOG: Full WHO / WHAT / WHEN audit history for critical tables
CREATE TABLE audit_log (
    audit_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name     VARCHAR2(40)   NOT NULL,
    operation      VARCHAR2(10)   NOT NULL,
    record_id      VARCHAR2(50)   NOT NULL,
    old_values     VARCHAR2(1000),
    new_values     VARCHAR2(1000),
    changed_by     VARCHAR2(80)   NOT NULL,
    changed_at     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL
);

-- 14. HIST_GOV_DRIVING_TESTS: Cleaned public UK DVSA historical driving test records (>100k rows)
CREATE TABLE hist_gov_driving_tests (
    record_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    test_year       NUMBER(4)     NOT NULL,
    test_month      NUMBER(2)     NOT NULL,
    test_center     VARCHAR2(100) NOT NULL,
    gender          VARCHAR2(10)  NOT NULL
                    CONSTRAINT chk_hist_gender CHECK (gender IN ('Male', 'Female')),
    candidate_age   NUMBER(3)     NOT NULL
                    CONSTRAINT chk_hist_age CHECK (candidate_age BETWEEN 17 AND 95),
    age_group       VARCHAR2(15)  NOT NULL,
    tests_conducted NUMBER(8)     NOT NULL
                    CONSTRAINT chk_hist_cond CHECK (tests_conducted > 0),
    tests_passed    NUMBER(8)     NOT NULL
                    CONSTRAINT chk_hist_pass_nn CHECK (tests_passed >= 0),
    pass_rate_pct   NUMBER(5,2)   NOT NULL,
    CONSTRAINT chk_hist_pass CHECK (tests_passed <= tests_conducted)
);

SELECT COUNT(*) AS total_tables_created FROM user_tables; 

-- 15. PASS_PREDICTIONS: Stored model evaluations & student road-test pass predictions
CREATE TABLE pass_predictions (
    prediction_id       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    enrollment_id       NUMBER       NOT NULL
                        CONSTRAINT fk_pred_enrollment REFERENCES enrollments(enrollment_id),
    model_used          VARCHAR2(40) NOT NULL,
    predicted_pass_prob NUMBER(5,2)  NOT NULL,
    risk_level          VARCHAR2(15) NOT NULL
                        CONSTRAINT chk_pred_risk CHECK (risk_level IN ('LOW_RISK', 'MODERATE_RISK', 'HIGH_RISK')),
    predicted_at        TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL
);

-- Verify all 15 tables created cleanly
SELECT COUNT(*) AS total_tables_created FROM user_tables;
SELECT table_name FROM user_tables ORDER BY table_name;


SELECT table_name, num_rows
FROM user_tables
ORDER BY table_name;

SELECT COUNT(*) AS dvsa_rows,
       ROUND(SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) * 100, 2) AS overall_pass_pct
FROM hist_gov_driving_tests;