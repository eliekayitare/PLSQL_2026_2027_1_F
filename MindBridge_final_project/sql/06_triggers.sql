-- Run as MINDBRIDGE.
-- Automatic actions (1-7, 9, 10) and history (7-8, and every trigger that calls mb_core.log_audit).

-- 1. Fills calculated values when an appointment is created.
CREATE OR REPLACE TRIGGER trg_appt_before_insert
BEFORE INSERT ON appointments
FOR EACH ROW
BEGIN
  :NEW.lead_days  := TRUNC(:NEW.appt_date) - TRUNC(:NEW.booked_at);
  :NEW.created_by := NVL(:NEW.created_by, mb_core.actor);
END;
/

-- 2. After a booking: marks the slot as taken and records it in the history.
CREATE OR REPLACE TRIGGER trg_appt_after_insert
AFTER INSERT ON appointments
FOR EACH ROW
WHEN (NEW.status = 'BOOKED')
BEGIN
  UPDATE therapist_slots SET status = 'BOOKED' WHERE slot_id = :NEW.slot_id;

  mb_core.log_audit('APPOINTMENTS', :NEW.appt_id, 'BOOKED', NULL,
                    'patient=' || :NEW.patient_id || ' slot=' || :NEW.slot_id ||
                    ' date=' || TO_CHAR(:NEW.appt_date, 'YYYY-MM-DD HH24:MI'));
END;
/

-- 3. Blocks actions that would destroy history.
CREATE OR REPLACE TRIGGER trg_appt_protect
BEFORE UPDATE OR DELETE ON appointments
FOR EACH ROW
BEGIN
  IF DELETING THEN
    RAISE_APPLICATION_ERROR(-20004,
      'Appointments cannot be deleted. Cancel the appointment instead so its history is kept.');
  END IF;

  IF :OLD.status IN ('ATTENDED', 'NO_SHOW', 'CANCELLED') AND :NEW.status <> :OLD.status THEN
    RAISE_APPLICATION_ERROR(-20004,
      'Appointment ' || :OLD.appt_id || ' is already ' || :OLD.status || ' and cannot be changed to ' || :NEW.status || '.');
  END IF;
END;
/

-- 4. Reacts to a status change: frees the slot on cancel, creates the payment on attendance,
--    and blocks booking for patients who miss 3 sessions in 90 days.
--    Compound trigger: counting no-shows in APPOINTMENTS from a row trigger on APPOINTMENTS
--    would raise "table is mutating", so the counting waits until the whole statement is done.
CREATE OR REPLACE TRIGGER trg_appt_status_change
FOR UPDATE OF status ON appointments
COMPOUND TRIGGER
  c_session_fee CONSTANT NUMBER := 15000;   -- RWF

  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_noshow_patients t_ids;

  AFTER EACH ROW IS
  BEGIN
    -- RETURN is not allowed in a compound trigger, so the work sits inside this IF instead.
    IF :NEW.status <> :OLD.status THEN
      mb_core.log_audit('APPOINTMENTS', :NEW.appt_id, 'STATUS_CHANGE', :OLD.status,
                        :NEW.status || CASE WHEN :NEW.cancel_reason IS NOT NULL
                                            THEN ' (reason: ' || :NEW.cancel_reason || ')' END);

      IF :NEW.status = 'CANCELLED' AND :NEW.slot_id IS NOT NULL THEN
        UPDATE therapist_slots SET status = 'OPEN' WHERE slot_id = :NEW.slot_id AND slot_start > SYSDATE;
      ELSIF :NEW.status = 'ATTENDED' THEN
        INSERT INTO payments (appt_id, amount) VALUES (:NEW.appt_id, c_session_fee);
      ELSIF :NEW.status = 'NO_SHOW' THEN
        g_noshow_patients(g_noshow_patients.COUNT + 1) := :NEW.patient_id;
      END IF;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    l_missed NUMBER;
  BEGIN
    FOR i IN 1 .. g_noshow_patients.COUNT LOOP
      SELECT COUNT(*) INTO l_missed
        FROM appointments
       WHERE patient_id = g_noshow_patients(i)
         AND status = 'NO_SHOW'
         AND appt_date >= SYSDATE - 90;

      IF l_missed >= 3 THEN
        UPDATE patients SET booking_blocked = 'Y'
         WHERE patient_id = g_noshow_patients(i) AND booking_blocked = 'N';

        IF SQL%ROWCOUNT > 0 THEN
          INSERT INTO alerts (alert_type, severity, patient_id, message)
          VALUES ('BOOKING_BLOCKED', 'WARNING', g_noshow_patients(i),
                  'Patient missed ' || l_missed || ' sessions in the last 90 days. '
                  || 'New bookings are blocked until an admin reviews and unblocks them.');
        END IF;
      END IF;
    END LOOP;
    g_noshow_patients.DELETE;
  END AFTER STATEMENT;
END trg_appt_status_change;
/

-- 5. A therapist marks a patient as high risk (or very low mood): raise a critical alert at once.
CREATE OR REPLACE TRIGGER trg_note_after_insert
AFTER INSERT ON session_notes
FOR EACH ROW
DECLARE
  l_patient_id appointments.patient_id%TYPE;
BEGIN
  SELECT patient_id INTO l_patient_id FROM appointments WHERE appt_id = :NEW.appt_id;

  IF :NEW.risk_level = 'HIGH' THEN
    INSERT INTO alerts (alert_type, severity, patient_id, therapist_id, appt_id, message)
    VALUES ('HIGH_RISK_PATIENT', 'CRITICAL', l_patient_id, :NEW.therapist_id, :NEW.appt_id,
            'Therapist recorded HIGH risk. Follow up with the patient within 24 hours.');
  ELSIF :NEW.mood_score <= 3 THEN
    INSERT INTO alerts (alert_type, severity, patient_id, therapist_id, appt_id, message)
    VALUES ('LOW_MOOD', 'WARNING', l_patient_id, :NEW.therapist_id, :NEW.appt_id,
            'Mood score ' || :NEW.mood_score || '/10. Consider an earlier follow-up session.');
  END IF;

  -- The note text itself is private, so history records that a note exists, not what it says.
  mb_core.log_audit('SESSION_NOTES', :NEW.note_id, 'CREATED', NULL,
                    'appt=' || :NEW.appt_id || ' mood=' || :NEW.mood_score || ' risk=' || :NEW.risk_level);
END;
/

-- 6. Payments: fills the paid date automatically and stops anyone changing a payment already made.
CREATE OR REPLACE TRIGGER trg_payment_before_update
BEFORE UPDATE ON payments
FOR EACH ROW
BEGIN
  IF :OLD.status = 'PAID' AND (:NEW.status <> 'PAID' OR :NEW.amount <> :OLD.amount) THEN
    RAISE_APPLICATION_ERROR(-20004, 'Payment ' || :OLD.payment_id || ' is already PAID and cannot be changed.');
  END IF;

  IF :NEW.status = 'PAID' AND :OLD.status <> 'PAID' THEN
    :NEW.paid_at := SYSDATE;
  END IF;

  mb_core.log_audit('PAYMENTS', :NEW.payment_id, 'UPDATE',
                    :OLD.status || ' ' || :OLD.amount, :NEW.status || ' ' || :NEW.amount);
END;
/

-- 7. History of account changes. When a therapist is deactivated, their open future slots are
--    blocked and staff are told which booked sessions need a new therapist.
CREATE OR REPLACE TRIGGER trg_users_after_change
AFTER INSERT OR UPDATE OF status, role_code ON app_users
FOR EACH ROW
DECLARE
  l_booked NUMBER;
BEGIN
  IF INSERTING THEN
    mb_core.log_audit('APP_USERS', :NEW.user_id, 'CREATED', NULL,
                      'username=' || :NEW.username || ' role=' || :NEW.role_code);
    RETURN;
  END IF;

  mb_core.log_audit('APP_USERS', :NEW.user_id, 'CHANGED',
                    'status=' || :OLD.status || ' role=' || :OLD.role_code,
                    'status=' || :NEW.status || ' role=' || :NEW.role_code);

  IF :NEW.status = 'INACTIVE' AND :OLD.status = 'ACTIVE' AND :NEW.role_code = 'THERAPIST' THEN
    UPDATE therapist_slots s SET s.status = 'BLOCKED'
     WHERE s.status = 'OPEN' AND s.slot_start > SYSDATE
       AND s.therapist_id = (SELECT t.therapist_id FROM therapists t WHERE t.user_id = :NEW.user_id);

    SELECT COUNT(*) INTO l_booked
      FROM appointments a JOIN therapists t ON t.therapist_id = a.therapist_id
     WHERE t.user_id = :NEW.user_id AND a.status = 'BOOKED' AND a.appt_date > SYSDATE;

    IF l_booked > 0 THEN
      INSERT INTO alerts (alert_type, severity, message)
      VALUES ('THERAPIST_DEACTIVATED', 'WARNING',
              'Therapist ' || :NEW.username || ' was deactivated with ' || l_booked ||
              ' upcoming booked session(s). Reassign or contact those patients.');
    END IF;
  END IF;
END;
/

-- 8. History of booking blocks and unblocks.
CREATE OR REPLACE TRIGGER trg_patients_after_update
AFTER UPDATE OF booking_blocked ON patients
FOR EACH ROW
WHEN (NEW.booking_blocked <> OLD.booking_blocked)
BEGIN
  mb_core.log_audit('PATIENTS', :NEW.patient_id,
                    CASE :NEW.booking_blocked WHEN 'Y' THEN 'BOOKING_BLOCKED' ELSE 'BOOKING_UNBLOCKED' END,
                    'blocked=' || :OLD.booking_blocked, 'blocked=' || :NEW.booking_blocked);
END;
/

-- 9. A patient submits an intake questionnaire: the system predicts their depression risk
--    and fills in the risk, its level and the method used (calculated values).
CREATE OR REPLACE TRIGGER trg_intake_before_insert
BEFORE INSERT ON intake_assessments
FOR EACH ROW
DECLARE
  l_method VARCHAR2(20);
BEGIN
  :NEW.predicted_risk := mb_predict.predict_risk(:NEW.academic_pressure, :NEW.study_satisfaction,
                                                 :NEW.financial_stress, :NEW.sleep_band, :NEW.diet,
                                                 :NEW.study_hours, :NEW.suicidal_thoughts,
                                                 :NEW.family_history, l_method);
  :NEW.method_used := l_method;
  :NEW.risk_level  := mb_predict.risk_level(:NEW.predicted_risk);
END;
/

-- 10. After an intake: anyone who reports suicidal thoughts gets a CRITICAL alert at once, and a
--     HIGH predicted risk gets a WARNING so staff offer an early session.
CREATE OR REPLACE TRIGGER trg_intake_after_insert
AFTER INSERT ON intake_assessments
FOR EACH ROW
BEGIN
  IF :NEW.suicidal_thoughts = 'Y' THEN
    INSERT INTO alerts (alert_type, severity, patient_id, assessment_id, message)
    VALUES ('SUICIDAL_THOUGHTS', 'CRITICAL', :NEW.patient_id, :NEW.assessment_id,
            'Patient reported suicidal thoughts in their intake. Contact them today and offer the earliest session.');
  ELSIF :NEW.risk_level = 'HIGH' THEN
    INSERT INTO alerts (alert_type, severity, patient_id, assessment_id, message)
    VALUES ('HIGH_DEPRESSION_RISK', 'WARNING', :NEW.patient_id, :NEW.assessment_id,
            'Predicted depression risk ' || TO_CHAR(:NEW.predicted_risk * 100, 'FM990') ||
            '% (' || :NEW.method_used || '). Offer an early session.');
  END IF;

  mb_core.log_audit('INTAKE_ASSESSMENTS', :NEW.assessment_id, 'SUBMITTED', NULL,
                    'patient=' || :NEW.patient_id || ' risk=' || :NEW.predicted_risk || ' level=' || :NEW.risk_level);
END;
/
