-- ============================================================================
-- File: 04_seed_dsms_data.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Seed realistic operational DSMS data across Kigali driving school
--          entities (users, instructors, students, vehicles, lessons, tests)
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- 1. APP_USERS (Admin, Registrar, 3 Instructors, 1 Analyst)
INSERT INTO app_users (username, full_name, email, password_hash, role, is_active)
VALUES ('admin_shania', 'Shania Nyakare', 'shania.admin@dsms.rw', 'HASH_ADMIN_29700', 'ADMIN', 'Y');

INSERT INTO app_users (username, full_name, email, password_hash, role, is_active)
VALUES ('reg_cynthia', 'Uwase Cynthia', 'cynthia.reg@dsms.rw', 'HASH_REG_29582', 'REGISTRAR', 'Y');

INSERT INTO app_users (username, full_name, email, password_hash, role, is_active)
VALUES ('inst_habimana', 'Jean Claude Habimana', 'j.habimana@dsms.rw', 'HASH_INST_01', 'INSTRUCTOR', 'Y');

INSERT INTO app_users (username, full_name, email, password_hash, role, is_active)
VALUES ('inst_mukamana', 'Grace Mukamana', 'g.mukamana@dsms.rw', 'HASH_INST_02', 'INSTRUCTOR', 'Y');

INSERT INTO app_users (username, full_name, email, password_hash, role, is_active)
VALUES ('inst_mugisha', 'Eric Mugisha', 'e.mugisha@dsms.rw', 'HASH_INST_03', 'INSTRUCTOR', 'Y');

INSERT INTO app_users (username, full_name, email, password_hash, role, is_active)
VALUES ('analyst_elie', 'Elie Kayitare', 'e.kayitare@dsms.rw', 'HASH_ANALYST_01', 'ANALYST', 'Y');

-- 2. INSTRUCTORS (linked to user_id 3, 4, 5)
INSERT INTO instructors (user_id, license_number, phone, hire_date, specialization)
VALUES (3, 'RW-INST-2019-0041', '+250788110001', DATE '2019-03-15', 'MANUAL_AND_AUTO');

INSERT INTO instructors (user_id, license_number, phone, hire_date, specialization)
VALUES (4, 'RW-INST-2021-0088', '+250788110002', DATE '2021-07-01', 'AUTOMATIC');

INSERT INTO instructors (user_id, license_number, phone, hire_date, specialization)
VALUES (5, 'RW-INST-2020-0059', '+250788110003', DATE '2020-01-20', 'MANUAL');

-- 3. COURSE_PACKAGES
INSERT INTO course_packages (package_code, package_name, transmission_type, base_required_hours, tuition_fee, is_active)
VALUES ('CAT-B-MAN-20', 'Category B Standard Manual (20 Hrs)', 'MANUAL', 20.0, 250000, 'Y');

INSERT INTO course_packages (package_code, package_name, transmission_type, base_required_hours, tuition_fee, is_active)
VALUES ('CAT-B-AUT-20', 'Category B Standard Automatic (20 Hrs)', 'AUTOMATIC', 20.0, 280000, 'Y');

INSERT INTO course_packages (package_code, package_name, transmission_type, base_required_hours, tuition_fee, is_active)
VALUES ('CAT-B-INT-30', 'Category B Intensive Manual (30 Hrs)', 'MANUAL', 30.0, 350000, 'Y');

-- 4. STUDENTS (8 diverse learners across age groups and genders)
INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1199980012345001', 'Aline Uwimana', 'Female', DATE '2004-05-12', '+250788200001', 'aline.u@gmail.com', 'B', DATE '2026-09-01');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1200280056789002', 'Kevin Ndayishimiye', 'Male', DATE '2002-11-23', '+250788200002', 'kevin.n@gmail.com', 'B', DATE '2026-09-05');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1199570098765003', 'Sandrine Ingabire', 'Female', DATE '1995-02-14', '+250788200003', 'sandrine.i@gmail.com', 'B', DATE '2026-09-10');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1198880043210004', 'Patrick Rukundo', 'Male', DATE '1988-08-30', '+250788200004', 'patrick.r@gmail.com', 'B', DATE '2026-09-15');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1200670011223005', 'Divine Mutoni', 'Female', DATE '2006-01-19', '+250788200005', 'divine.m@gmail.com', 'B', DATE '2026-10-01');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1199280033445006', 'Samuel Tuyisenge', 'Male', DATE '1992-06-07', '+250788200006', 'samuel.t@gmail.com', 'B', DATE '2026-10-05');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1198070066778007', 'Claudine Nyirahabimana', 'Female', DATE '1980-12-03', '+250788200007', 'claudine.n@gmail.com', 'B', DATE '2026-10-12');

INSERT INTO students (national_id, full_name, gender, date_of_birth, phone, email, license_category, registration_date)
VALUES ('1200380099001008', 'Brian Gasana', 'Male', DATE '2003-04-25', '+250788200008', 'brian.g@gmail.com', 'B', DATE '2026-10-20');

-- 5. ENROLLMENTS
-- Student 1 (Aline): Fully paid, 22 hrs completed, ready for road test
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (1, 1, DATE '2026-09-02', 20.0, 22.0, 250000, 250000, 0, 'ACTIVE');

-- Student 2 (Kevin): Fully paid, 20 hrs completed, high mock scores
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (2, 2, DATE '2026-09-06', 20.0, 20.0, 280000, 280000, 0, 'ACTIVE');

-- Student 3 (Sandrine): Partial balance (50,000 RWF owing), 18 hrs completed
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (3, 1, DATE '2026-09-11', 20.0, 18.0, 250000, 200000, 50000, 'ACTIVE');

-- Student 4 (Patrick): Fully paid, 24 hrs required (already failed 2 mocks earlier), 20 hrs done
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (4, 1, DATE '2026-09-16', 24.0, 20.0, 250000, 250000, 0, 'ACTIVE');

-- Student 5 (Divine): Young learner (age 20), 12 hrs completed, 100,000 balance
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (5, 2, DATE '2026-10-02', 20.0, 12.0, 280000, 180000, 100000, 'ACTIVE');

-- Student 6 (Samuel): Intensive 30-hr manual, 28 hrs completed, fully paid
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (6, 3, DATE '2026-10-06', 30.0, 28.0, 350000, 350000, 0, 'ACTIVE');

-- Student 7 (Claudine): Age 46, 16 hrs completed, fully paid
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (7, 2, DATE '2026-10-13', 20.0, 16.0, 280000, 280000, 0, 'ACTIVE');

-- Student 8 (Brian): Recently enrolled, 6 hrs completed, 150,000 balance
INSERT INTO enrollments (student_id, package_id, enrolled_date, required_hours, completed_hours, total_fee, amount_paid, tuition_balance, status)
VALUES (8, 1, DATE '2026-10-21', 20.0, 6.0, 250000, 100000, 150000, 'ACTIVE');

-- 6. PAYMENTS
INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (1, 250000, 'MOBILE_MONEY', 'RCP-2026-0001', DATE '2026-09-02', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (2, 280000, 'BANK_TRANSFER', 'RCP-2026-0002', DATE '2026-09-06', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (3, 200000, 'MOBILE_MONEY', 'RCP-2026-0003', DATE '2026-09-11', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (4, 250000, 'CASH', 'RCP-2026-0004', DATE '2026-09-16', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (5, 180000, 'MOBILE_MONEY', 'RCP-2026-0005', DATE '2026-10-02', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (6, 350000, 'BANK_TRANSFER', 'RCP-2026-0006', DATE '2026-10-06', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (7, 280000, 'CARD', 'RCP-2026-0007', DATE '2026-10-13', 2);

INSERT INTO payments (enrollment_id, amount, payment_method, receipt_ref, payment_date, recorded_by)
VALUES (8, 100000, 'CASH', 'RCP-2026-0008', DATE '2026-10-21', 2);

-- 7. VEHICLES (5 training cars: 3 valid/available, 1 expiring soon, 1 needing repair)
INSERT INTO vehicles (plate_number, make_model, transmission_type, insurance_expiry, inspection_expiry, next_service_date, odometer_km, status)
VALUES ('RAD 401 A', 'Toyota Corolla Manual', 'MANUAL', TRUNC(SYSDATE) + 180, TRUNC(SYSDATE) + 120, TRUNC(SYSDATE) + 45, 68420, 'AVAILABLE');

INSERT INTO vehicles (plate_number, make_model, transmission_type, insurance_expiry, inspection_expiry, next_service_date, odometer_km, status)
VALUES ('RAE 512 B', 'Toyota Vitz Automatic', 'AUTOMATIC', TRUNC(SYSDATE) + 210, TRUNC(SYSDATE) + 150, TRUNC(SYSDATE) + 60, 52100, 'AVAILABLE');

INSERT INTO vehicles (plate_number, make_model, transmission_type, insurance_expiry, inspection_expiry, next_service_date, odometer_km, status)
VALUES ('RAF 623 C', 'Suzuki Swift Manual', 'MANUAL', TRUNC(SYSDATE) + 90, TRUNC(SYSDATE) + 10, TRUNC(SYSDATE) + 30, 41900, 'AVAILABLE');

INSERT INTO vehicles (plate_number, make_model, transmission_type, insurance_expiry, inspection_expiry, next_service_date, odometer_km, status)
VALUES ('RAG 734 D', 'Toyota Yaris Automatic', 'AUTOMATIC', TRUNC(SYSDATE) - 5, TRUNC(SYSDATE) + 80, TRUNC(SYSDATE) + 20, 74300, 'AVAILABLE');

INSERT INTO vehicles (plate_number, make_model, transmission_type, insurance_expiry, inspection_expiry, next_service_date, odometer_km, status)
VALUES ('RAH 845 E', 'Toyota Corolla Manual', 'MANUAL', TRUNC(SYSDATE) + 140, TRUNC(SYSDATE) + 110, TRUNC(SYSDATE) - 3, 89500, 'NEEDS_REPAIR');

-- 8. VEHICLE_MAINTENANCE_LOGS
INSERT INTO vehicle_maintenance_logs (vehicle_id, reported_by, issue_type, description, cost, reported_date, resolved_flag)
VALUES (5, 3, 'REPAIR_ISSUE', 'Clutch plate wear and brake pad replacement needed', 145000, TRUNC(SYSDATE) - 2, 'N');

-- 9. LESSONS (Completed lessons with driving scores)
INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status, driving_score, notes)
VALUES (1, 1, 1, TRUNC(SYSDATE) - 10, '08:00-10:00', 2.0, 'COMPLETED', 86.0, 'Smooth hill starts and parallel parking');

INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status, driving_score, notes)
VALUES (2, 2, 2, TRUNC(SYSDATE) - 8, '10:00-12:00', 2.0, 'COMPLETED', 89.5, 'Excellent roundabout lane discipline');

INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status, driving_score, notes)
VALUES (3, 3, 3, TRUNC(SYSDATE) - 7, '14:00-16:00', 2.0, 'COMPLETED', 74.0, 'Needs smoother gear downshifting');

INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status, driving_score, notes)
VALUES (4, 3, 1, TRUNC(SYSDATE) - 6, '08:00-10:00', 2.0, 'COMPLETED', 58.0, 'Struggled with reverse bay parking');

INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status, driving_score, notes)
VALUES (6, 1, 1, TRUNC(SYSDATE) - 5, '10:00-12:00', 2.0, 'COMPLETED', 82.0, 'Strong defensive driving in heavy traffic');

INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, time_slot, duration_hours, status, driving_score, notes)
VALUES (7, 2, 2, TRUNC(SYSDATE) - 4, '14:00-16:00', 2.0, 'COMPLETED', 76.5, 'Steady progress on urban intersections');

-- 10. MOCK_TESTS
INSERT INTO mock_tests (enrollment_id, instructor_id, test_date, score, result, remarks)
VALUES (1, 1, TRUNC(SYSDATE) - 5, 84.0, 'PASS', 'Cleared all traffic signs and parking maneuvers');

INSERT INTO mock_tests (enrollment_id, instructor_id, test_date, score, result, remarks)
VALUES (2, 2, TRUNC(SYSDATE) - 4, 88.0, 'PASS', 'High confidence and zero major faults');

INSERT INTO mock_tests (enrollment_id, instructor_id, test_date, score, result, remarks)
VALUES (4, 3, TRUNC(SYSDATE) - 9, 54.0, 'FAIL', 'Missed stop sign and stalled on incline');

INSERT INTO mock_tests (enrollment_id, instructor_id, test_date, score, result, remarks)
VALUES (4, 3, TRUNC(SYSDATE) - 3, 59.0, 'FAIL', 'Second fail - assigned 4 remedial hours');

INSERT INTO mock_tests (enrollment_id, instructor_id, test_date, score, result, remarks)
VALUES (6, 1, TRUNC(SYSDATE) - 2, 81.0, 'PASS', 'Ready for national exam');

-- 11. ROAD_TESTS
INSERT INTO road_tests (enrollment_id, instructor_id, vehicle_id, test_date, test_center, attempt_number, status, examiner_notes)
VALUES (1, 1, 1, TRUNC(SYSDATE) + 5, 'Kigali Traffic Police Test Center', 1, 'SCHEDULED', 'Eligible: 22/20 hrs, 0 balance, mock passed');

INSERT INTO road_tests (enrollment_id, instructor_id, vehicle_id, test_date, test_center, attempt_number, status, examiner_notes)
VALUES (2, 2, 2, TRUNC(SYSDATE) - 1, 'Kigali Traffic Police Test Center', 1, 'PASS', 'Passed on first attempt with distinction');

COMMIT;

-- Verify row counts across seeded operational tables
SELECT 'APP_USERS' AS table_name, COUNT(*) AS row_count FROM app_users
UNION ALL SELECT 'INSTRUCTORS', COUNT(*) FROM instructors
UNION ALL SELECT 'COURSE_PACKAGES', COUNT(*) FROM course_packages
UNION ALL SELECT 'STUDENTS', COUNT(*) FROM students
UNION ALL SELECT 'ENROLLMENTS', COUNT(*) FROM enrollments
UNION ALL SELECT 'PAYMENTS', COUNT(*) FROM payments
UNION ALL SELECT 'VEHICLES', COUNT(*) FROM vehicles
UNION ALL SELECT 'LESSONS', COUNT(*) FROM lessons
UNION ALL SELECT 'MOCK_TESTS', COUNT(*) FROM mock_tests
UNION ALL SELECT 'ROAD_TESTS', COUNT(*) FROM road_tests;

SELECT plate_number, make_model, status, days_to_insurance_expiry, compliance_state
FROM vw_fleet_compliance_status;

SELECT age_group, gender, total_tests_conducted, total_tests_passed, weighted_pass_rate_pct
FROM vw_dvsa_pass_rates_by_age_gender
ORDER BY weighted_pass_rate_pct DESC;