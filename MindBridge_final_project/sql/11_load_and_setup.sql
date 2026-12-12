-- Run as MINDBRIDGE with F5 (Run Script). Turn on output: SET SERVEROUTPUT ON below does it.
-- 1) the admin loads and cleans the real data, 2) clinics and staff are created through mb_app,
-- 3) a short history from "before go-live" is added so the demo has past sessions to work with.

SET SERVEROUTPUT ON SIZE UNLIMITED

---------------------------------------------------------------- 1. load the real data
EXEC mb_app.login('admin', 'Admin#2026');
EXEC mb_app.stage_data;
EXEC mb_app.load_data;

EXEC mb_app.refresh_predictions;

---------------------------------------------------------------- 2. clinics and people
EXEC mb_app.add_clinic('MindBridge Kigali Kimihurura', 'Kigali');
EXEC mb_app.add_clinic('MindBridge Huye', 'Huye');
EXEC mb_app.add_clinic('MindBridge Musanze', 'Musanze');

EXEC mb_app.create_therapist('grace.u', 'Therapist#2026', 'Dr. Grace Uwimana', 'grace@mindbridge.rw', 'Mood and anxiety disorders', 'MindBridge Kigali Kimihurura', 'RW-PSY-0142', 6);
EXEC mb_app.create_therapist('eric.n', 'Therapist#2026', 'Dr. Eric Nkurunziza', 'eric@mindbridge.rw', 'Psychiatry (severe mental illness)', 'MindBridge Kigali Kimihurura', 'RW-PSY-0388', 5);
EXEC mb_app.create_therapist('aline.m', 'Therapist#2026', 'Aline Mukamana', 'aline@mindbridge.rw', 'Child and adolescent mental health', 'MindBridge Huye', 'RW-PSY-0517', 6);
EXEC mb_app.create_therapist('jean.h', 'Therapist#2026', 'Jean Claude Hakizimana', 'jean@mindbridge.rw', 'General counselling', 'MindBridge Musanze', 'RW-PSY-0623', 6);
EXEC mb_app.create_user('diane.r', 'Reception#2026', 'Diane Ingabire', 'diane@mindbridge.rw', 'RECEPTIONIST');
EXEC mb_app.logout;

-- Patients register themselves (no login needed).
EXEC mb_app.register('amani', 'Patient#2026', 'Amani Habimana', 'amani@example.rw', 'M', DATE '2001-03-14', 'MindBridge Kigali Kimihurura', 'Depression', '+250788000111');
EXEC mb_app.register('keza', 'Patient#2026', 'Keza Uwase', 'keza@example.rw', 'F', DATE '1998-11-02', 'MindBridge Kigali Kimihurura', 'Anxiety', '+250788000222');
EXEC mb_app.register('mutoni', 'Patient#2026', 'Mutoni Ishimwe', 'mutoni@example.rw', 'F', DATE '2004-06-20', 'MindBridge Huye', 'Bipolar');

-- Each patient fills the intake questionnaire (same questions as the survey).
-- The trigger predicts the risk; Mutoni reports suicidal thoughts, so a CRITICAL alert is raised.
EXEC mb_app.login('amani', 'Patient#2026');
EXEC mb_app.intake(4, 2, 4, '<5', 'UNHEALTHY', 10, 'N', 'Y');
EXEC mb_app.login('keza', 'Patient#2026');
EXEC mb_app.intake(2, 4, 2, '7-8', 'HEALTHY', 6, 'N', 'N');
EXEC mb_app.login('mutoni', 'Patient#2026');
EXEC mb_app.intake(5, 1, 5, '<5', 'MODERATE', 12, 'Y', 'N');
EXEC mb_app.logout;

-- Therapists open slots for the coming days (Sundays are skipped by the rule, so we pick working days).
DECLARE
  l_day DATE := TRUNC(SYSDATE) + 1;
  FUNCTION next_workday(p_day DATE) RETURN DATE IS
  BEGIN
    RETURN CASE WHEN TO_CHAR(p_day, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') = 'SUN' THEN p_day + 1 ELSE p_day END;
  END;
BEGIN
  l_day := next_workday(l_day);
  mb_app.login('grace.u', 'Therapist#2026');
  mb_app.open_slots(l_day, 9, 4);
  mb_app.open_slots(next_workday(l_day + 1), 9, 4);
  mb_app.open_slots(next_workday(next_workday(l_day + 1) + 1), 14, 3);
  mb_app.login('eric.n', 'Therapist#2026');
  mb_app.open_slots(next_workday(l_day + 1), 10, 3);
  mb_app.login('aline.m', 'Therapist#2026');
  mb_app.open_slots(l_day, 13, 3);
  mb_app.logout;
END;
/

---------------------------------------------------------------- 3. history from before go-live
-- These sessions happened in the past, so they cannot be booked through the rules any more.
-- They are inserted directly (as the system owner) so the demo can show attendance, no-shows
-- and the automatic block after 3 missed sessions.
DECLARE
  l_grace  NUMBER;
  l_amani  NUMBER;
  l_keza   NUMBER;
  l_clinic NUMBER;
  l_slot   NUMBER;

  PROCEDURE past_session(p_patient NUMBER, p_days_ago NUMBER, p_status VARCHAR2) IS
  BEGIN
    INSERT INTO therapist_slots (therapist_id, slot_start, status)
    VALUES (l_grace, TRUNC(SYSDATE) - p_days_ago + 10/24, 'BOOKED')
    RETURNING slot_id INTO l_slot;
    INSERT INTO appointments (patient_id, therapist_id, clinic_id, slot_id, booked_at, appt_date, sms_reminder, status, created_by)
    VALUES (p_patient, l_grace, l_clinic, l_slot, TRUNC(SYSDATE) - p_days_ago - 7, TRUNC(SYSDATE) - p_days_ago + 10/24,
            'Y', p_status, 'history');
  END;
BEGIN
  SELECT t.therapist_id, t.clinic_id INTO l_grace, l_clinic
    FROM therapists t JOIN app_users u ON u.user_id = t.user_id WHERE u.username = 'grace.u';
  SELECT p.patient_id INTO l_amani FROM patients p JOIN app_users u ON u.user_id = p.user_id WHERE u.username = 'amani';
  SELECT p.patient_id INTO l_keza  FROM patients p JOIN app_users u ON u.user_id = p.user_id WHERE u.username = 'keza';

  past_session(l_amani, 40, 'NO_SHOW');
  past_session(l_amani, 20, 'NO_SHOW');
  past_session(l_amani, 2,  'BOOKED');    -- Grace still has to record this one: demo step
  past_session(l_keza,  30, 'ATTENDED');
  past_session(l_keza,  1,  'BOOKED');    -- Grace still has to record this one: demo step
  COMMIT;
END;
/

EXEC mb_app.login('admin', 'Admin#2026');
EXEC mb_app.dashboard;


