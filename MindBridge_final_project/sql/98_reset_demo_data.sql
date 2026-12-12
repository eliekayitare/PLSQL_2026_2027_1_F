-- Run as MINDBRIDGE when you want to practise the demo again.
-- Removes the demo people, clinics, bookings, intakes and alerts, but keeps the loaded survey data,
-- the prediction and the history log (history is never deleted). Then run 11_load_and_setup.sql again.
-- 11 will print "[ERROR] The dataset is already loaded": that is expected, the survey stays as it is.

ALTER TRIGGER trg_appt_protect DISABLE;

DELETE FROM alerts;
DELETE FROM session_notes;
DELETE FROM payments;
DELETE FROM appointments;
DELETE FROM therapist_slots;
DELETE FROM intake_assessments;
DELETE FROM patients;
DELETE FROM therapists;
DELETE FROM clinics;
DELETE FROM app_users WHERE username <> 'admin';
COMMIT;

ALTER TRIGGER trg_appt_protect ENABLE;
SELECT COUNT(*) FROM therapists;