-- Run as MINDBRIDGE, after files 01-09.
-- The few rows the system needs before anyone can log in: roles, specializations and the first admin.

INSERT INTO roles (role_code, role_name, description) VALUES
  ('PATIENT', 'Patient', 'Registers, finds open sessions, books and cancels their own appointments');
INSERT INTO roles (role_code, role_name, description) VALUES
  ('THERAPIST', 'Therapist', 'Opens session slots, records attendance, writes session notes, sees their alerts');
INSERT INTO roles (role_code, role_name, description) VALUES
  ('RECEPTIONIST', 'Receptionist', 'Books and cancels for patients, records payments, sees alerts and screening results');
INSERT INTO roles (role_code, role_name, description) VALUES
  ('ADMIN', 'Administrator', 'Manages users and clinics, loads data, runs predictions, sees all history');

INSERT INTO specializations (spec_name) VALUES ('Mood and anxiety disorders');
INSERT INTO specializations (spec_name) VALUES ('Psychiatry (severe mental illness)');
INSERT INTO specializations (spec_name) VALUES ('Child and adolescent mental health');
INSERT INTO specializations (spec_name) VALUES ('Neurodevelopmental disorders');
INSERT INTO specializations (spec_name) VALUES ('Eating disorders');
INSERT INTO specializations (spec_name) VALUES ('General counselling');

-- What a patient can say their main concern is, and which kind of therapist treats it.
INSERT INTO concerns (concern_name, spec_id) SELECT 'Depression', spec_id FROM specializations WHERE spec_name = 'Mood and anxiety disorders';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Anxiety', spec_id FROM specializations WHERE spec_name = 'Mood and anxiety disorders';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Stress and burnout', spec_id FROM specializations WHERE spec_name = 'General counselling';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Sleep problems', spec_id FROM specializations WHERE spec_name = 'General counselling';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Relationships and family', spec_id FROM specializations WHERE spec_name = 'General counselling';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Bipolar disorder and psychosis', spec_id FROM specializations WHERE spec_name = 'Psychiatry (severe mental illness)';
INSERT INTO concerns (concern_name, spec_id) SELECT 'ADHD and autism', spec_id FROM specializations WHERE spec_name = 'Neurodevelopmental disorders';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Eating problems', spec_id FROM specializations WHERE spec_name = 'Eating disorders';
INSERT INTO concerns (concern_name, spec_id) SELECT 'Teenager or child', spec_id FROM specializations WHERE spec_name = 'Child and adolescent mental health';

-- Spelling mistakes found in the raw file's City column (one letter off a real city).
INSERT INTO city_corrections (wrong_name, right_name) VALUES ('Khaziabad', 'Ghaziabad');
INSERT INTO city_corrections (wrong_name, right_name) VALUES ('Nalyan', 'Kalyan');

-- The first admin has to be inserted directly: nobody is logged in yet to create them.
INSERT INTO app_users (username, password_hash, full_name, email, role_code)
VALUES ('admin', mb_core.hash_password('admin', 'Admin#2026'), 'MindBridge Administrator',
        'admin@mindbridge.rw', 'ADMIN');

COMMIT;
