-- Run as MINDBRIDGE.
-- mb_app: the user interface (Option B). One procedure per user action, run from SQL Developer.
-- Turn on output first: View > Dbms Output > green +, or run SET SERVEROUTPUT ON.
-- Business rules are not here: they live in mb_booking / mb_core. This package only calls them,
-- commits when they succeed, and prints a clear message when they fail.

CREATE OR REPLACE PACKAGE mb_app AS
  -- everyone
  PROCEDURE help;
  PROCEDURE login(p_username IN VARCHAR2, p_password IN VARCHAR2);
  PROCEDURE logout;
  PROCEDURE whoami;
  PROCEDURE register(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                     p_email IN VARCHAR2, p_gender IN VARCHAR2, p_date_of_birth IN DATE, p_clinic IN VARCHAR2,
                     p_main_concern IN VARCHAR2 DEFAULT NULL, p_phone IN VARCHAR2 DEFAULT NULL);

  -- patient
  PROCEDURE find_slots(p_clinic IN VARCHAR2 DEFAULT NULL, p_concern IN VARCHAR2 DEFAULT NULL,
                       p_days IN NUMBER DEFAULT 14);
  PROCEDURE book(p_slot_id IN NUMBER, p_sms_reminder IN VARCHAR2 DEFAULT 'Y', p_patient_id IN NUMBER DEFAULT NULL);
  PROCEDURE intake(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER, p_financial_stress IN NUMBER,
                   p_sleep IN VARCHAR2, p_diet IN VARCHAR2, p_study_hours IN NUMBER,
                   p_suicidal_thoughts IN VARCHAR2, p_family_history IN VARCHAR2);
  PROCEDURE my_appointments;
  PROCEDURE cancel(p_appt_id IN NUMBER, p_reason IN VARCHAR2);

  -- therapist
  PROCEDURE open_slots(p_day IN DATE, p_first_hour IN NUMBER, p_count IN NUMBER);
  PROCEDURE my_schedule(p_days IN NUMBER DEFAULT 7);
  PROCEDURE mark_attended(p_appt_id IN NUMBER);
  PROCEDURE mark_no_show(p_appt_id IN NUMBER);
  PROCEDURE add_note(p_appt_id IN NUMBER, p_mood_score IN NUMBER, p_risk_level IN VARCHAR2, p_note IN VARCHAR2);

  -- staff
  PROCEDURE alerts(p_status IN VARCHAR2 DEFAULT 'OPEN');
  PROCEDURE close_alert(p_alert_id IN NUMBER);
  PROCEDURE mark_paid(p_appt_id IN NUMBER);
  PROCEDURE risk_report(p_level IN VARCHAR2 DEFAULT NULL);

  -- admin
  PROCEDURE create_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                        p_email IN VARCHAR2, p_role IN VARCHAR2);
  PROCEDURE create_therapist(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                             p_email IN VARCHAR2, p_specialization IN VARCHAR2, p_clinic IN VARCHAR2,
                             p_license_no IN VARCHAR2, p_max_daily IN NUMBER DEFAULT 6);
  PROCEDURE add_clinic(p_clinic_name IN VARCHAR2, p_city IN VARCHAR2, p_country IN VARCHAR2 DEFAULT 'Rwanda');
  PROCEDURE set_user_status(p_username IN VARCHAR2, p_status IN VARCHAR2);
  PROCEDURE unblock_patient(p_patient_id IN NUMBER);
  PROCEDURE stage_data;
  PROCEDURE load_data;
  PROCEDURE load_report(p_batch_id IN NUMBER DEFAULT NULL);
  PROCEDURE refresh_predictions;
  PROCEDURE dashboard;
  PROCEDURE answer_questions;
  PROCEDURE history(p_rows IN NUMBER DEFAULT 20);
END mb_app;
/

CREATE OR REPLACE PACKAGE BODY mb_app AS

  c_line CONSTANT VARCHAR2(80) := RPAD('-', 78, '-');

  PROCEDURE say(p_text IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_text);
  END say;

  PROCEDURE title(p_text IN VARCHAR2) IS
  BEGIN
    say(RPAD('=', 78, '='));
    say(' ' || UPPER(p_text));
    say(RPAD('=', 78, '='));
  END title;

  PROCEDURE ok(p_text IN VARCHAR2) IS
  BEGIN
    say('[OK] ' || p_text);
  END ok;

  -- Turns "ORA-20004: message ... ORA-06512: at ..." into just "message".
  PROCEDURE fail(p_action IN VARCHAR2) IS
    l_code PLS_INTEGER := SQLCODE;
    l_msg  VARCHAR2(4000) := REGEXP_SUBSTR(SQLERRM, '^[^' || CHR(10) || ']+');
  BEGIN
    ROLLBACK;
    l_msg := REGEXP_REPLACE(l_msg, '^ORA-[0-9]+: ');
    IF l_code BETWEEN -20099 AND -20001 THEN
      say('[ERROR] ' || l_msg);
    ELSE
      say('[SYSTEM ERROR] ' || l_msg || ' (code ' || l_code || ')');
    END IF;
    say('        Nothing was saved.');
    mb_core.log_failure(p_action, l_msg);
  END fail;

  FUNCTION fmt_date(p_date IN DATE) RETURN VARCHAR2 IS
  BEGIN
    RETURN TO_CHAR(p_date, 'Dy DD-Mon-YYYY HH24:MI', 'NLS_DATE_LANGUAGE=ENGLISH');
  END fmt_date;

  ---------------------------------------------------------------- everyone
  PROCEDURE help IS
  BEGIN
    title('MindBridge - what you can do');
    say('Everyone : mb_app.login(''user'',''pass'')  mb_app.logout  mb_app.whoami');
    say('           mb_app.register(username, password, full_name, email, F/M, date_of_birth, clinic, concern)');
    say('Patient  : intake(pressure 1-5, satisfaction 1-5, money stress 1-5, sleep <5/5-6/7-8/>8,');
    say('                  diet, study hours, suicidal thoughts Y/N, family history Y/N)');
    say('           find_slots(clinic or city, concern e.g. ''Depress'', days)  book(slot_id, sms Y/N)');
    say('           my_appointments  cancel(appt_id, reason)');
    say('Therapist: open_slots(day, first_hour, count)  my_schedule(days)  mark_attended(appt_id)');
    say('           mark_no_show(appt_id)  add_note(appt_id, mood 1-10, LOW/MEDIUM/HIGH, text)');
    say('Staff    : alerts(status)  close_alert(id)  mark_paid(appt_id)  risk_report(level)');
    say('           book(slot_id, sms, patient_id)  cancel(appt_id, reason)');
    say('Admin    : create_user  create_therapist  add_clinic  set_user_status(username, ACTIVE/INACTIVE)');
    say('           unblock_patient(id)  stage_data  load_data  load_report  refresh_predictions');
    say('           dashboard  answer_questions  history(rows)');
  END help;

  PROCEDURE login(p_username IN VARCHAR2, p_password IN VARCHAR2) IS
  BEGIN
    mb_core.login(p_username, p_password);
    COMMIT;
    ok('Welcome, ' || mb_core.current_username || '. You are logged in as ' || mb_core.current_role || '.');
  EXCEPTION
    WHEN OTHERS THEN fail('login ' || p_username);
  END login;

  PROCEDURE logout IS
  BEGIN
    mb_core.logout;
    COMMIT;
    ok('Logged out.');
  END logout;

  PROCEDURE whoami IS
    l_name app_users.full_name%TYPE;
  BEGIN
    mb_core.require_role('PATIENT,THERAPIST,RECEPTIONIST,ADMIN');
    SELECT full_name INTO l_name FROM app_users WHERE user_id = mb_core.current_user_id;
    ok(l_name || ' (' || mb_core.current_username || '), role ' || mb_core.current_role || '.');
  EXCEPTION
    WHEN OTHERS THEN fail('whoami');
  END whoami;

  PROCEDURE register(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                     p_email IN VARCHAR2, p_gender IN VARCHAR2, p_date_of_birth IN DATE, p_clinic IN VARCHAR2,
                     p_main_concern IN VARCHAR2 DEFAULT NULL, p_phone IN VARCHAR2 DEFAULT NULL) IS
    l_id NUMBER;
  BEGIN
    l_id := mb_booking.register_patient(p_username, p_password, p_full_name, p_email, p_gender,
                                        p_date_of_birth, p_clinic, p_main_concern, p_phone);
    COMMIT;
    ok('Account created. Your patient number is ' || l_id || '. You can now log in.');
  EXCEPTION
    WHEN OTHERS THEN fail('register ' || p_username);
  END register;

  ---------------------------------------------------------------- patient
  PROCEDURE find_slots(p_clinic IN VARCHAR2 DEFAULT NULL, p_concern IN VARCHAR2 DEFAULT NULL,
                       p_days IN NUMBER DEFAULT 14) IS
    -- Explicit cursor with parameters: the same query serves every search.
    -- A concern ("Depress") is matched to the specialization that treats it; a specialization
    -- name ("Child") also works.
    CURSOR c_slots(cp_clinic VARCHAR2, cp_concern VARCHAR2, cp_days NUMBER) IS
      SELECT o.slot_id, o.session_start, o.therapist_name, o.specialization, o.clinic_name
        FROM ai_open_slots o
       WHERE (cp_clinic IS NULL OR o.clinic_name LIKE '%' || UPPER(cp_clinic) || '%'
                                OR UPPER(o.city) LIKE '%' || UPPER(cp_clinic) || '%')
         AND (cp_concern IS NULL
              OR UPPER(o.specialization) LIKE '%' || UPPER(cp_concern) || '%'
              OR o.specialization IN (SELECT cs.specialization_that_treats_it FROM ai_concern_specialists cs
                                       WHERE UPPER(cs.concern) LIKE '%' || UPPER(cp_concern) || '%'))
         AND o.session_start <= SYSDATE + cp_days
       ORDER BY o.session_start;
    l_slot  c_slots%ROWTYPE;
    l_count PLS_INTEGER := 0;
  BEGIN
    mb_core.require_role('PATIENT,RECEPTIONIST,ADMIN');
    title('Open sessions in the next ' || p_days || ' days');
    say(RPAD('Slot', 7) || RPAD('When', 24) || RPAD('Therapist', 22) || RPAD('Specialization', 22) || 'Clinic');
    say(c_line);

    OPEN c_slots(p_clinic, p_concern, p_days);
    LOOP
      FETCH c_slots INTO l_slot;
      EXIT WHEN c_slots%NOTFOUND;
      l_count := l_count + 1;
      say(RPAD(l_slot.slot_id, 7) || RPAD(fmt_date(l_slot.session_start), 24) ||
          RPAD(SUBSTR(l_slot.therapist_name, 1, 21), 22) ||
          RPAD(SUBSTR(l_slot.specialization, 1, 21), 22) || l_slot.clinic_name);
    END LOOP;
    CLOSE c_slots;

    say(c_line);
    say(CASE WHEN l_count = 0 THEN 'No open sessions match your search.'
             ELSE l_count || ' session(s). Book one with mb_app.book(slot_id);' END);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_slots%ISOPEN THEN CLOSE c_slots; END IF;
      fail('find_slots');
  END find_slots;

  PROCEDURE book(p_slot_id IN NUMBER, p_sms_reminder IN VARCHAR2 DEFAULT 'Y', p_patient_id IN NUMBER DEFAULT NULL) IS
    l_appt_id NUMBER;
    l_appt    appointments%ROWTYPE;
  BEGIN
    l_appt_id := mb_booking.book_appointment(p_slot_id, p_patient_id, p_sms_reminder);
    SELECT * INTO l_appt FROM appointments WHERE appt_id = l_appt_id;
    COMMIT;
    ok('Booked! Appointment ' || l_appt_id || ' on ' || fmt_date(l_appt.appt_date) ||
       CASE l_appt.sms_reminder WHEN 'Y' THEN '. You will get an SMS reminder.' ELSE '.' END);
  EXCEPTION
    WHEN OTHERS THEN fail('book slot ' || p_slot_id);
  END book;

  PROCEDURE intake(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER, p_financial_stress IN NUMBER,
                   p_sleep IN VARCHAR2, p_diet IN VARCHAR2, p_study_hours IN NUMBER,
                   p_suicidal_thoughts IN VARCHAR2, p_family_history IN VARCHAR2) IS
    l_id NUMBER;
    l_a  intake_assessments%ROWTYPE;
  BEGIN
    l_id := mb_booking.submit_intake(p_academic_pressure, p_study_satisfaction, p_financial_stress, p_sleep,
                                     p_diet, p_study_hours, p_suicidal_thoughts, p_family_history);
    SELECT * INTO l_a FROM intake_assessments WHERE assessment_id = l_id;
    COMMIT;
    ok('Thank you. Your intake has been saved and your therapist will read it before your session.');
    say('     Screening result: ' || l_a.risk_level || ' (' || TO_CHAR(l_a.predicted_risk * 100, 'FM990') ||
        '% predicted risk of depression). This is not a diagnosis.');
    IF l_a.suicidal_thoughts = 'Y' THEN
      say('     You told us you have had thoughts of suicide. A member of our team will contact you today.');
      say('     If you are in danger right now, please call 912 (ambulance) or 112 (police),');
      say('     or the Rwanda Biomedical Centre health line on 114 (toll free). You are not alone.');
    ELSIF l_a.risk_level = 'HIGH' THEN
      say('     We recommend booking a session soon: mb_app.find_slots(p_concern => ''Depress'');');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail('intake');
  END intake;

  PROCEDURE my_appointments IS
    l_patient_id NUMBER;
  BEGIN
    mb_core.require_role('PATIENT');
    l_patient_id := mb_core.current_patient_id;
    title('My appointments');
    say(RPAD('Appt', 7) || RPAD('When', 24) || RPAD('Therapist', 22) || RPAD('Status', 11) || 'Clinic');
    say(c_line);
    FOR r IN (SELECT a.appt_id, a.appt_date, a.status, c.clinic_name, u.full_name AS therapist
                FROM appointments a
                JOIN clinics c ON c.clinic_id = a.clinic_id
                LEFT JOIN therapists t ON t.therapist_id = a.therapist_id
                LEFT JOIN app_users u  ON u.user_id = t.user_id
               WHERE a.patient_id = l_patient_id
               ORDER BY a.appt_date DESC) LOOP
      say(RPAD(r.appt_id, 7) || RPAD(fmt_date(r.appt_date), 24) || RPAD(NVL(SUBSTR(r.therapist, 1, 21), '-'), 22) ||
          RPAD(r.status, 11) || r.clinic_name);
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail('my_appointments');
  END my_appointments;

  PROCEDURE cancel(p_appt_id IN NUMBER, p_reason IN VARCHAR2) IS
  BEGIN
    mb_booking.cancel_appointment(p_appt_id, p_reason);
    COMMIT;
    ok('Appointment ' || p_appt_id || ' cancelled. The slot is open for someone else.');
  EXCEPTION
    WHEN OTHERS THEN fail('cancel ' || p_appt_id);
  END cancel;

  ---------------------------------------------------------------- therapist
  PROCEDURE open_slots(p_day IN DATE, p_first_hour IN NUMBER, p_count IN NUMBER) IS
    l_n NUMBER;
  BEGIN
    l_n := mb_booking.open_slots(p_day, p_first_hour, p_count);
    COMMIT;
    ok(l_n || ' new slot(s) opened on ' || TO_CHAR(p_day, 'Dy DD-Mon-YYYY', 'NLS_DATE_LANGUAGE=ENGLISH') ||
       CASE WHEN l_n < p_count THEN ' (' || (p_count - l_n) || ' already existed)' END || '.');
  EXCEPTION
    WHEN OTHERS THEN fail('open_slots');
  END open_slots;

  PROCEDURE my_schedule(p_days IN NUMBER DEFAULT 7) IS
    l_therapist NUMBER;
  BEGIN
    mb_core.require_role('THERAPIST');
    l_therapist := mb_core.current_therapist_id;
    title('My schedule: last 7 days and next ' || p_days || ' days');
    say(RPAD('Slot', 7) || RPAD('When', 24) || RPAD('Appt', 7) || RPAD('Patient', 24) || 'Status');
    say(c_line);
    FOR r IN (SELECT s.slot_id, s.slot_start, a.appt_id, a.status,
                     NVL(u.full_name, 'Patient #' || a.patient_id) AS patient_name, s.status AS slot_status
                FROM therapist_slots s
                LEFT JOIN appointments a ON a.slot_id = s.slot_id AND a.status <> 'CANCELLED'
                LEFT JOIN patients p     ON p.patient_id = a.patient_id
                LEFT JOIN app_users u    ON u.user_id = p.user_id
               WHERE s.therapist_id = l_therapist
                 AND s.slot_start BETWEEN TRUNC(SYSDATE) - 7 AND TRUNC(SYSDATE) + p_days + 1
               ORDER BY s.slot_start) LOOP
      say(RPAD(r.slot_id, 7) || RPAD(fmt_date(r.slot_start), 24) || RPAD(NVL(TO_CHAR(r.appt_id), '-'), 7) ||
          RPAD(CASE WHEN r.appt_id IS NULL THEN '(free)' ELSE SUBSTR(r.patient_name, 1, 23) END, 24) ||
          NVL(r.status, r.slot_status));
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail('my_schedule');
  END my_schedule;

  PROCEDURE mark_attended(p_appt_id IN NUMBER) IS
  BEGIN
    mb_booking.record_attendance(p_appt_id, 'Y');
    COMMIT;
    ok('Appointment ' || p_appt_id || ' marked ATTENDED. A payment was created automatically.');
  EXCEPTION
    WHEN OTHERS THEN fail('mark_attended ' || p_appt_id);
  END mark_attended;

  PROCEDURE mark_no_show(p_appt_id IN NUMBER) IS
    l_patient NUMBER;
    l_blocked patients.booking_blocked%TYPE;
  BEGIN
    mb_booking.record_attendance(p_appt_id, 'N');
    SELECT a.patient_id, p.booking_blocked INTO l_patient, l_blocked
      FROM appointments a JOIN patients p ON p.patient_id = a.patient_id
     WHERE a.appt_id = p_appt_id;
    COMMIT;
    ok('Appointment ' || p_appt_id || ' marked NO_SHOW. Patient has missed ' ||
       mb_booking.count_recent_noshows(l_patient) || ' session(s) in 90 days.');
    IF l_blocked = 'Y' THEN
      say('     Patient ' || l_patient || ' is now BLOCKED from booking (alert sent to admin).');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail('mark_no_show ' || p_appt_id);
  END mark_no_show;

  PROCEDURE add_note(p_appt_id IN NUMBER, p_mood_score IN NUMBER, p_risk_level IN VARCHAR2, p_note IN VARCHAR2) IS
    l_id NUMBER;
  BEGIN
    l_id := mb_booking.add_session_note(p_appt_id, p_mood_score, p_risk_level, p_note);
    COMMIT;
    ok('Note ' || l_id || ' saved for appointment ' || p_appt_id || '.' ||
       CASE WHEN UPPER(p_risk_level) = 'HIGH' THEN ' A CRITICAL alert was raised for follow-up.' END);
  EXCEPTION
    WHEN OTHERS THEN fail('add_note ' || p_appt_id);
  END add_note;

  ---------------------------------------------------------------- staff
  PROCEDURE alerts(p_status IN VARCHAR2 DEFAULT 'OPEN') IS
    l_therapist NUMBER;
    l_count     PLS_INTEGER := 0;
  BEGIN
    mb_core.require_role('THERAPIST,RECEPTIONIST,ADMIN');
    IF mb_core.current_role = 'THERAPIST' THEN
      l_therapist := mb_core.current_therapist_id;
    END IF;

    title(UPPER(p_status) || ' alerts');
    FOR r IN (SELECT alert_id, alert_type, severity, patient_id, message, created_at
                FROM alerts
               WHERE status = UPPER(p_status)
                 AND (l_therapist IS NULL OR therapist_id = l_therapist
                      -- intake alerts have no therapist yet: show them to therapists of the patient's clinic
                      OR (therapist_id IS NULL AND patient_id IN
                            (SELECT p.patient_id FROM patients p JOIN therapists t ON t.clinic_id = p.clinic_id
                              WHERE t.therapist_id = l_therapist)))
               ORDER BY DECODE(severity, 'CRITICAL', 1, 'WARNING', 2, 3), created_at DESC) LOOP
      l_count := l_count + 1;
      say('#' || r.alert_id || '  [' || r.severity || '] ' || r.alert_type ||
          '  patient ' || NVL(TO_CHAR(r.patient_id), '-') || '  ' || fmt_date(r.created_at));
      say('     ' || r.message);
    END LOOP;
    IF l_count = 0 THEN say('No alerts.'); END IF;
  EXCEPTION
    WHEN OTHERS THEN fail('alerts');
  END alerts;

  PROCEDURE close_alert(p_alert_id IN NUMBER) IS
  BEGIN
    mb_booking.close_alert(p_alert_id);
    COMMIT;
    ok('Alert ' || p_alert_id || ' closed.');
  EXCEPTION
    WHEN OTHERS THEN fail('close_alert ' || p_alert_id);
  END close_alert;

  PROCEDURE mark_paid(p_appt_id IN NUMBER) IS
  BEGIN
    mb_booking.mark_payment_paid(p_appt_id);
    COMMIT;
    ok('Payment for appointment ' || p_appt_id || ' recorded as PAID.');
  EXCEPTION
    WHEN OTHERS THEN fail('mark_paid ' || p_appt_id);
  END mark_paid;

  PROCEDURE risk_report(p_level IN VARCHAR2 DEFAULT NULL) IS
    l_any BOOLEAN := FALSE;
  BEGIN
    mb_core.require_role('THERAPIST,RECEPTIONIST,ADMIN');
    title('Intake screening results (prediction in use)');
    say(RPAD('Assessed', 13) || RPAD('Patient', 24) || RPAD('Clinic', 30) || RPAD('Risk', 7) || RPAD('Level', 8) || 'Suicidal');
    say(c_line);
    FOR r IN (SELECT a.assessed_at, u.full_name, cl.clinic_name, a.predicted_risk, a.risk_level, a.suicidal_thoughts
                FROM intake_assessments a
                JOIN patients p  ON p.patient_id = a.patient_id
                JOIN app_users u ON u.user_id = p.user_id
                JOIN clinics cl  ON cl.clinic_id = p.clinic_id
               WHERE p_level IS NULL OR a.risk_level = UPPER(p_level)
               ORDER BY a.suicidal_thoughts DESC, a.predicted_risk DESC) LOOP
      l_any := TRUE;
      say(RPAD(TO_CHAR(r.assessed_at, 'DD-Mon-YYYY'), 13) || RPAD(SUBSTR(r.full_name, 1, 23), 24) ||
          RPAD(SUBSTR(r.clinic_name, 1, 29), 30) || RPAD(TO_CHAR(r.predicted_risk * 100, 'FM990') || '%', 7) ||
          RPAD(r.risk_level, 8) || CASE r.suicidal_thoughts WHEN 'Y' THEN 'YES' ELSE '-' END);
    END LOOP;
    IF NOT l_any THEN
      say('No intakes yet.');
    ELSE
      say(c_line);
      say('Method in use: ' || mb_predict.best_method || ' (the more accurate one on held-out students).');
    END IF;
  EXCEPTION
    WHEN OTHERS THEN fail('risk_report');
  END risk_report;

  ---------------------------------------------------------------- admin
  PROCEDURE create_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                        p_email IN VARCHAR2, p_role IN VARCHAR2) IS
    l_id NUMBER;
  BEGIN
    l_id := mb_booking.create_user(p_username, p_password, p_full_name, p_email, p_role);
    COMMIT;
    ok('User ' || LOWER(p_username) || ' created with role ' || UPPER(p_role) || ' (id ' || l_id || ').');
  EXCEPTION
    WHEN OTHERS THEN fail('create_user ' || p_username);
  END create_user;

  PROCEDURE create_therapist(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                             p_email IN VARCHAR2, p_specialization IN VARCHAR2, p_clinic IN VARCHAR2,
                             p_license_no IN VARCHAR2, p_max_daily IN NUMBER DEFAULT 6) IS
    l_id NUMBER;
  BEGIN
    l_id := mb_booking.create_therapist(p_username, p_password, p_full_name, p_email,
                                        p_specialization, p_clinic, p_license_no, p_max_daily);
    COMMIT;
    ok('Therapist ' || p_full_name || ' created (therapist id ' || l_id || ').');
  EXCEPTION
    WHEN OTHERS THEN fail('create_therapist ' || p_username);
  END create_therapist;

  PROCEDURE add_clinic(p_clinic_name IN VARCHAR2, p_city IN VARCHAR2, p_country IN VARCHAR2 DEFAULT 'Rwanda') IS
    l_id NUMBER;
  BEGIN
    l_id := mb_booking.add_clinic(p_clinic_name, p_city, p_country);
    COMMIT;
    ok('Clinic ' || UPPER(p_clinic_name) || ' opened in ' || p_city || ', ' || p_country || ' (id ' || l_id || ').');
  EXCEPTION
    WHEN OTHERS THEN fail('add_clinic ' || p_clinic_name);
  END add_clinic;

  PROCEDURE set_user_status(p_username IN VARCHAR2, p_status IN VARCHAR2) IS
  BEGIN
    mb_booking.set_user_status(p_username, p_status);
    COMMIT;
    ok('User ' || LOWER(p_username) || ' is now ' || UPPER(p_status) || '.');
  EXCEPTION
    WHEN OTHERS THEN fail('set_user_status ' || p_username);
  END set_user_status;

  PROCEDURE unblock_patient(p_patient_id IN NUMBER) IS
  BEGIN
    mb_booking.unblock_patient(p_patient_id);
    COMMIT;
    ok('Patient ' || p_patient_id || ' can book again.');
  EXCEPTION
    WHEN OTHERS THEN fail('unblock_patient ' || p_patient_id);
  END unblock_patient;

  PROCEDURE stage_data IS
  BEGIN
    mb_loader.stage_from_file;
    COMMIT;
    ok('Raw file copied into STG_SURVEY_LINES. Next: mb_app.load_data;');
  EXCEPTION
    WHEN OTHERS THEN fail('stage_data');
  END stage_data;

  PROCEDURE load_data IS
    l_batch NUMBER;
  BEGIN
    mb_loader.run_load(l_batch);
    ok('Load finished (batch ' || l_batch || ').');
    mb_loader.print_report(l_batch);
  EXCEPTION
    WHEN OTHERS THEN fail('load_data');
  END load_data;

  PROCEDURE load_report(p_batch_id IN NUMBER DEFAULT NULL) IS
  BEGIN
    mb_loader.print_report(p_batch_id);
  EXCEPTION
    WHEN OTHERS THEN fail('load_report');
  END load_report;

  PROCEDURE refresh_predictions IS
  BEGIN
    mb_core.require_role('ADMIN');
    mb_predict.refresh_model;
    COMMIT;
    title('Prediction methods tested on held-out students (every 5th student)');
    FOR r IN (SELECT * FROM model_evaluation ORDER BY accuracy_pct DESC) LOOP
      say(RPAD(r.method, 12) || 'accuracy ' || TO_CHAR(r.accuracy_pct, 'FM990.00') || '%   recall ' ||
          TO_CHAR(r.recall_pct, 'FM990.00') || '%   (' || r.test_rows || ' students)');
    END LOOP;
    ok('Method in use: ' || mb_predict.best_method || '.' ||
       CASE WHEN mb_predict.best_method = 'RATE_TABLE'
            THEN ' Run notebook/analysis.ipynb to train the LOGISTIC method, then run this again.' END);
  EXCEPTION
    WHEN OTHERS THEN fail('refresh_predictions');
  END refresh_predictions;

  PROCEDURE dashboard IS
    l_students    NUMBER;
    l_dep_pct     NUMBER;
    l_clinics     NUMBER;
    l_therapists  NUMBER;
    l_patients    NUMBER;
    l_intakes     NUMBER;
    l_high        NUMBER;
    l_upcoming    NUMBER;
    l_open_alerts NUMBER;
    l_blocked     NUMBER;
    l_pending     NUMBER;
  BEGIN
    mb_core.require_role('ADMIN');
    SELECT COUNT(*), ROUND(100 * AVG(depression), 1) INTO l_students, l_dep_pct FROM survey_respondents;
    SELECT COUNT(*) INTO l_clinics FROM clinics WHERE is_active = 'Y';
    SELECT COUNT(*) INTO l_therapists FROM therapists t JOIN app_users u ON u.user_id = t.user_id WHERE u.status = 'ACTIVE';
    SELECT COUNT(*) INTO l_patients FROM patients;
    SELECT COUNT(*), SUM(CASE WHEN risk_level = 'HIGH' OR suicidal_thoughts = 'Y' THEN 1 ELSE 0 END)
      INTO l_intakes, l_high FROM intake_assessments;
    SELECT COUNT(*) INTO l_upcoming FROM appointments WHERE status = 'BOOKED' AND appt_date >= SYSDATE;
    SELECT COUNT(*) INTO l_open_alerts FROM alerts WHERE status = 'OPEN';
    SELECT COUNT(*) INTO l_blocked FROM patients WHERE booking_blocked = 'Y';
    SELECT NVL(SUM(amount), 0) INTO l_pending FROM payments WHERE status = 'PENDING';

    title('MindBridge dashboard');
    say('Survey data     : ' || TO_CHAR(l_students, 'FM99,999') || ' students, ' || l_dep_pct || '% with depression');
    say('Clinics         : ' || l_clinics || '   Active therapists: ' || l_therapists || '   Patients: ' || l_patients);
    say('Intakes         : ' || l_intakes || '   High risk or suicidal thoughts: ' || NVL(l_high, 0));
    say('Upcoming booked : ' || l_upcoming);
    say('Open alerts     : ' || l_open_alerts || '   Patients blocked: ' || l_blocked);
    say('Unpaid fees     : ' || TO_CHAR(l_pending, 'FM999,999,990') || ' RWF');
    say('Prediction      : ' || mb_predict.best_method);
  EXCEPTION
    WHEN OTHERS THEN fail('dashboard');
  END dashboard;

  PROCEDURE answer_questions IS
    PROCEDURE bar(p_label IN VARCHAR2, p_students IN NUMBER, p_pct IN NUMBER) IS
    BEGIN
      say(RPAD(p_label, 26) || LPAD(TO_CHAR(p_students, 'FM99,999'), 8) || ' students  ' ||
          LPAD(TO_CHAR(p_pct, 'FM990.0'), 5) || '%  ' || RPAD('#', ROUND(p_pct / 2.5), '#'));
    END bar;
  BEGIN
    mb_core.require_role('ADMIN,RECEPTIONIST,THERAPIST');

    title('Q1. How common is depression among students, by gender and age?');
    FOR r IN (SELECT * FROM v_q1_overview ORDER BY factor DESC, factor_value) LOOP
      bar(r.factor || ': ' || r.factor_value, r.students, r.depression_pct);
    END LOOP;

    title('Q2. How does academic pressure relate to depression? (1 = low, 5 = high)');
    FOR r IN (SELECT * FROM v_q2_academic_pressure ORDER BY sort_order) LOOP
      bar('Academic pressure ' || r.pressure_level, r.students, r.depression_pct);
    END LOOP;

    title('Q3. Does financial stress raise the depression rate? (1 = low, 5 = high)');
    FOR r IN (SELECT * FROM v_q3_financial_stress ORDER BY sort_order) LOOP
      bar('Financial stress ' || r.stress_level, r.students, r.depression_pct);
    END LOOP;

    title('Q4. Do sleep and diet make a difference?');
    FOR r IN (SELECT * FROM v_q4_sleep_diet ORDER BY factor DESC, sort_order) LOOP
      bar(r.factor || ': ' || r.factor_value, r.students, r.depression_pct);
    END LOOP;

    title('Q5. Cities with the highest depression rate (300+ students)');
    FOR r IN (SELECT * FROM v_q5_cities WHERE depression_rank <= 10 ORDER BY depression_rank) LOOP
      bar(r.depression_rank || '. ' || r.city_name, r.students, r.depression_pct);
    END LOOP;

    title('Q6. Warning signs: suicidal thoughts and family history');
    FOR r IN (SELECT * FROM v_q6_warning_signs ORDER BY depression_pct DESC) LOOP
      bar('Suicidal ' || r.suicidal_thoughts || ', family ' || r.family_history, r.students, r.depression_pct);
    END LOOP;
    say('MindBridge intakes flagged so far:');
    FOR r IN (SELECT * FROM v_intake_summary ORDER BY DECODE(risk_level, 'HIGH', 1, 'MEDIUM', 2, 3)) LOOP
      say('  ' || RPAD(r.risk_level, 8) || r.intakes || ' intake(s), ' || r.reported_suicidal_thoughts ||
          ' reported suicidal thoughts, average risk ' || r.avg_risk_pct || '%');
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail('answer_questions');
  END answer_questions;

  PROCEDURE history(p_rows IN NUMBER DEFAULT 20) IS
  BEGIN
    mb_core.require_role('ADMIN');
    title('Last ' || p_rows || ' recorded changes and decisions');
    say(RPAD('When', 20) || RPAD('Who', 16) || RPAD('Table', 18) || RPAD('Record', 8) || RPAD('Action', 18) || 'Change');
    say(c_line);
    FOR r IN (SELECT * FROM audit_log ORDER BY audit_id DESC FETCH FIRST p_rows ROWS ONLY) LOOP
      say(RPAD(TO_CHAR(r.done_at, 'DD-Mon HH24:MI:SS'), 20) || RPAD(SUBSTR(r.done_by, 1, 15), 16) ||
          RPAD(r.table_name, 18) || RPAD(SUBSTR(r.record_id, 1, 7), 8) || RPAD(r.action, 18) ||
          CASE WHEN r.old_value IS NOT NULL THEN r.old_value || ' -> ' END || r.new_value);
    END LOOP;
  EXCEPTION
    WHEN OTHERS THEN fail('history');
  END history;
END mb_app;
/
