-- Run as MINDBRIDGE, after 11_load_and_setup.sql. Run one block at a time (select it, Ctrl+Enter)
-- during the demo, or the whole file with F5. Each block says what should happen.

SET SERVEROUTPUT ON SIZE UNLIMITED

---------------------------------------------------------------- A. Logging in, roles and inactive accounts
-- A1. Wrong password -> [ERROR] Login failed
EXEC mb_app.login('amani', 'wrong-password');

-- A2. Not logged in -> [ERROR] You are not logged in
EXEC mb_app.logout;
EXEC mb_app.my_appointments;

-- A3. A patient tries an admin action -> [ERROR] Access denied
EXEC mb_app.login('keza', 'Patient#2026');
EXEC mb_app.dashboard;

-- A4. Admin deactivates Keza; Keza can no longer do anything -> [ERROR] ... is inactive
EXEC mb_app.login('admin', 'Admin#2026');
EXEC mb_app.set_user_status('keza', 'INACTIVE');
EXEC mb_app.login('keza', 'Patient#2026');
EXEC mb_app.login('admin', 'Admin#2026');
EXEC mb_app.set_user_status('keza', 'ACTIVE');

---------------------------------------------------------------- B. Booking rules
-- B1. Amani searches for help with depression and books the first open session -> [OK] Booked!
EXEC mb_app.login('amani', 'Patient#2026');
EXEC mb_app.find_slots(p_concern => 'Depress');
DECLARE l_slot NUMBER;
BEGIN
  SELECT MIN(slot_id) INTO l_slot FROM ai_open_slots WHERE therapist_name = 'Dr. Grace Uwimana';
  mb_app.book(l_slot);
END;
/

-- B2. A second session on the same day -> [ERROR] already has a session on ...
DECLARE l_slot NUMBER;
BEGIN
  SELECT MIN(o.slot_id) INTO l_slot FROM ai_open_slots o
   WHERE TRUNC(o.session_start) = (SELECT TRUNC(MIN(a.appt_date)) FROM appointments a
                                    JOIN patients p ON p.patient_id = a.patient_id
                                    JOIN app_users u ON u.user_id = p.user_id
                                   WHERE u.username = 'amani' AND a.status = 'BOOKED' AND a.appt_date > SYSDATE);
  mb_app.book(l_slot);
END;
/

-- B3. Booking a slot someone already has -> [ERROR] Slot ... is not available
DECLARE l_slot NUMBER;
BEGIN
  SELECT MIN(slot_id) INTO l_slot FROM therapist_slots WHERE status = 'BOOKED' AND slot_start > SYSDATE;
  mb_app.book(l_slot);
END;
/

-- B4. Cancelling a session less than 24 hours away -> [ERROR] Cancellations must be made at least 24 hours before
--     (only shows the error if Amani's session is tomorrow; otherwise it is cancelled with [OK])
EXEC mb_app.my_appointments;
DECLARE l_appt NUMBER;
BEGIN
  SELECT MIN(a.appt_id) INTO l_appt FROM appointments a JOIN patients p ON p.patient_id = a.patient_id
    JOIN app_users u ON u.user_id = p.user_id WHERE u.username = 'amani' AND a.status = 'BOOKED' AND a.appt_date > SYSDATE;
  mb_app.cancel(l_appt, 'I have an exam');
END;
/

-- B5. A new patient tries to book before filling the intake -> [ERROR] Please complete the intake questionnaire first
--     Then fills it (screening result shown). A second intake -> [ERROR] You already completed an intake;
--     an answer of 9 on a 1-5 scale -> [ERROR] ... answered from 1 (low) to 5 (high)
EXEC mb_app.logout;
EXEC mb_app.register('bosco', 'Patient#2026', 'Bosco Niyonzima', 'bosco@example.rw', 'M', DATE '2000-01-09', 'MindBridge Kigali Kimihurura', 'Stress');
EXEC mb_app.login('bosco', 'Patient#2026');
DECLARE l_slot NUMBER;
BEGIN
  SELECT MAX(slot_id) INTO l_slot FROM ai_open_slots;
  mb_app.book(l_slot);
END;
/
EXEC mb_app.intake(5, 2, 5, '5-6', 'UNHEALTHY', 11, 'N', 'Y');
EXEC mb_app.intake(1, 5, 1, '7-8', 'HEALTHY', 4, 'N', 'N');
EXEC mb_app.intake(9, 2, 5, '5-6', 'UNHEALTHY', 11, 'N', 'Y');

-- B6. Someone under 16 tries to register -> [ERROR] Patients must be at least 16
EXEC mb_app.register('kid', 'Patient#2026', 'Young Person', 'kid@example.rw', 'F', ADD_MONTHS(SYSDATE, -12 * 13), 'MindBridge Huye');

-- B7. A therapist opens a slot on a Sunday -> [ERROR] Clinics are closed on Sunday
EXEC mb_app.login('grace.u', 'Therapist#2026');
EXEC mb_app.open_slots(TRUNC(SYSDATE, 'IW') + 13, 9, 2);

-- B8. A therapist records attendance for a session that has not happened yet -> [ERROR] can only be recorded after it starts
DECLARE l_appt NUMBER;
BEGIN
  SELECT MIN(appt_id) INTO l_appt FROM appointments WHERE status = 'BOOKED' AND appt_date > SYSDATE
     AND therapist_id = (SELECT t.therapist_id FROM therapists t JOIN app_users u ON u.user_id = t.user_id WHERE u.username = 'grace.u');
  mb_app.mark_attended(l_appt);
END;
/

-- B9. Eric tries to record Grace's session -> [ERROR] You can only record attendance for your own sessions
EXEC mb_app.login('eric.n', 'Therapist#2026');
DECLARE l_appt NUMBER;
BEGIN
  SELECT MIN(appt_id) INTO l_appt FROM appointments WHERE status = 'BOOKED' AND appt_date < SYSDATE;
  mb_app.mark_no_show(l_appt);
END;
/

---------------------------------------------------------------- C. Automatic actions (triggers)
-- C1. Grace marks Amani's past session as missed: it is Amani's 3rd in 90 days.
--     Trigger: Amani is blocked from booking and an alert is created.
EXEC mb_app.login('grace.u', 'Therapist#2026');
EXEC mb_app.my_schedule;
DECLARE l_appt NUMBER;
BEGIN
  SELECT a.appt_id INTO l_appt FROM appointments a JOIN patients p ON p.patient_id = a.patient_id
    JOIN app_users u ON u.user_id = p.user_id
   WHERE u.username = 'amani' AND a.status = 'BOOKED' AND a.appt_date < SYSDATE;
  mb_app.mark_no_show(l_appt);
END;
/

-- C2. Amani tries to book -> [ERROR] Booking is blocked for this patient after 3 missed sessions
EXEC mb_app.login('amani', 'Patient#2026');
DECLARE l_slot NUMBER;
BEGIN
  SELECT MAX(slot_id) INTO l_slot FROM ai_open_slots;
  mb_app.book(l_slot);
END;
/

-- C3. Keza attended: trigger creates a 15,000 RWF payment. A HIGH-risk note: trigger raises a CRITICAL alert.
EXEC mb_app.login('grace.u', 'Therapist#2026');
DECLARE l_appt NUMBER;
BEGIN
  SELECT a.appt_id INTO l_appt FROM appointments a JOIN patients p ON p.patient_id = a.patient_id
    JOIN app_users u ON u.user_id = p.user_id
   WHERE u.username = 'keza' AND a.status = 'BOOKED' AND a.appt_date < SYSDATE;
  mb_app.mark_attended(l_appt);
  mb_app.add_note(l_appt, 3, 'HIGH', 'Patient reported hopelessness and poor sleep. Safety plan agreed; follow up in 2 days.');
  mb_app.add_note(l_appt, 5, 'LOW', 'Second note for the same session should be refused.');
END;
/
EXEC mb_app.alerts;

-- C4. The receptionist records the payment; the trigger fills the paid date.
--     Then changing a paid payment directly in SQL is blocked by a trigger.
EXEC mb_app.login('diane.r', 'Reception#2026');
DECLARE l_appt NUMBER;
BEGIN
  SELECT appt_id INTO l_appt FROM payments WHERE status = 'PENDING' FETCH FIRST 1 ROW ONLY;
  mb_app.mark_paid(l_appt);
END;
/
SELECT payment_id, appt_id, amount, status, paid_at FROM payments;
UPDATE payments SET amount = 0 WHERE status = 'PAID';
ROLLBACK;

-- C5. Deleting an appointment is blocked by a trigger (cancel instead).
DELETE FROM appointments WHERE ROWNUM = 1;
ROLLBACK;

-- C6. Admin unblocks Amani; deactivating a therapist blocks their open slots and alerts staff.
EXEC mb_app.login('admin', 'Admin#2026');
DECLARE l_patient NUMBER;
BEGIN
  SELECT p.patient_id INTO l_patient FROM patients p JOIN app_users u ON u.user_id = p.user_id WHERE u.username = 'amani';
  mb_app.unblock_patient(l_patient);
END;
/
EXEC mb_app.set_user_status('eric.n', 'INACTIVE');
SELECT slot_id, slot_start, status FROM therapist_slots
 WHERE therapist_id = (SELECT t.therapist_id FROM therapists t JOIN app_users u ON u.user_id = t.user_id WHERE u.username = 'eric.n');

---------------------------------------------------------------- D. Answers, prediction, history
EXEC mb_app.answer_questions;
EXEC mb_app.risk_report;
EXEC mb_app.refresh_predictions;
EXEC mb_app.alerts;
EXEC mb_app.load_report;
EXEC mb_app.history(30);
