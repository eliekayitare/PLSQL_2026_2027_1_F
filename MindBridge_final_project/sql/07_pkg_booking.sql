-- Run as MINDBRIDGE.
-- mb_booking: every business rule of MindBridge. Every procedure checks the caller's role first,
-- so the rules hold whether it is called from mb_app, a website, or straight from SQL Developer.

CREATE OR REPLACE PACKAGE mb_booking AS
  -- Rule settings. Change a number here, recompile, and the rule changes everywhere.
  c_min_hours_ahead   CONSTANT NUMBER := 2;    -- BR1
  c_max_upcoming      CONSTANT NUMBER := 2;    -- BR2
  c_cancel_hours      CONSTANT NUMBER := 24;   -- BR4
  c_first_slot_hour   CONSTANT NUMBER := 8;    -- BR8
  c_last_slot_hour    CONSTANT NUMBER := 17;   -- BR8
  c_min_patient_age   CONSTANT NUMBER := 16;   -- BR9
  c_min_password_len  CONSTANT NUMBER := 8;    -- BR9
  c_intake_days       CONSTANT NUMBER := 30;   -- BR12

  -- Accounts
  FUNCTION  register_patient(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                             p_email IN VARCHAR2, p_gender IN VARCHAR2, p_date_of_birth IN DATE,
                             p_clinic_name IN VARCHAR2, p_main_concern IN VARCHAR2 DEFAULT NULL,
                             p_phone IN VARCHAR2 DEFAULT NULL) RETURN NUMBER;
  FUNCTION  add_clinic(p_clinic_name IN VARCHAR2, p_city IN VARCHAR2, p_country IN VARCHAR2 DEFAULT 'Rwanda') RETURN NUMBER;
  FUNCTION  submit_intake(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER, p_financial_stress IN NUMBER,
                          p_sleep IN VARCHAR2, p_diet IN VARCHAR2, p_study_hours IN NUMBER,
                          p_suicidal_thoughts IN VARCHAR2, p_family_history IN VARCHAR2) RETURN NUMBER;
  FUNCTION  create_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                        p_email IN VARCHAR2, p_role IN VARCHAR2) RETURN NUMBER;
  FUNCTION  create_therapist(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                             p_email IN VARCHAR2, p_specialization IN VARCHAR2, p_clinic_name IN VARCHAR2,
                             p_license_no IN VARCHAR2, p_max_daily IN NUMBER DEFAULT 6) RETURN NUMBER;
  PROCEDURE set_user_status(p_username IN VARCHAR2, p_status IN VARCHAR2);
  PROCEDURE unblock_patient(p_patient_id IN NUMBER);

  -- Slots and appointments
  FUNCTION  open_slots(p_day IN DATE, p_first_hour IN NUMBER, p_count IN NUMBER) RETURN NUMBER;
  FUNCTION  book_appointment(p_slot_id IN NUMBER, p_patient_id IN NUMBER DEFAULT NULL,
                             p_sms_reminder IN VARCHAR2 DEFAULT 'Y') RETURN NUMBER;
  PROCEDURE cancel_appointment(p_appt_id IN NUMBER, p_reason IN VARCHAR2);
  PROCEDURE record_attendance(p_appt_id IN NUMBER, p_attended IN VARCHAR2);
  FUNCTION  add_session_note(p_appt_id IN NUMBER, p_mood_score IN NUMBER, p_risk_level IN VARCHAR2,
                             p_note_text IN VARCHAR2) RETURN NUMBER;

  -- Payments and alerts
  PROCEDURE mark_payment_paid(p_appt_id IN NUMBER);
  PROCEDURE close_alert(p_alert_id IN NUMBER);

  FUNCTION  count_recent_noshows(p_patient_id IN NUMBER) RETURN NUMBER;
  FUNCTION  clinic_id_of(p_clinic_name IN VARCHAR2) RETURN NUMBER;
END mb_booking;
/

CREATE OR REPLACE PACKAGE BODY mb_booking AS

  PROCEDURE rule(p_message IN VARCHAR2) IS
  BEGIN
    mb_core.raise_error(mb_core.c_err_rule, p_message);
  END rule;

  PROCEDURE bad_input(p_message IN VARCHAR2) IS
  BEGIN
    mb_core.raise_error(mb_core.c_err_bad_input, p_message);
  END bad_input;

  FUNCTION clinic_id_of(p_clinic_name IN VARCHAR2) RETURN NUMBER IS
    l_id clinics.clinic_id%TYPE;
  BEGIN
    SELECT clinic_id INTO l_id FROM clinics WHERE clinic_name = UPPER(TRIM(p_clinic_name)) AND is_active = 'Y';
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      mb_core.raise_error(mb_core.c_err_not_found, 'Clinic "' || p_clinic_name || '" does not exist or is closed.');
  END clinic_id_of;

  PROCEDURE check_password(p_password IN VARCHAR2) IS
  BEGIN
    IF LENGTH(p_password) < c_min_password_len OR NOT REGEXP_LIKE(p_password, '[0-9]') THEN
      bad_input('Password must be at least ' || c_min_password_len || ' characters and contain a number.');
    END IF;
  END check_password;

  FUNCTION insert_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                       p_email IN VARCHAR2, p_role IN VARCHAR2) RETURN NUMBER IS
    l_id       app_users.user_id%TYPE;
    l_username app_users.username%TYPE := LOWER(TRIM(p_username));
  BEGIN
    IF l_username IS NULL OR NOT REGEXP_LIKE(l_username, '^[a-z][a-z0-9_.]{2,49}$') THEN
      bad_input('Username must start with a letter and use 3-50 letters, numbers, "_" or ".".');
    END IF;
    IF TRIM(p_full_name) IS NULL THEN
      bad_input('Full name is required.');
    END IF;
    check_password(p_password);

    INSERT INTO app_users (username, password_hash, full_name, email, role_code)
    VALUES (l_username, mb_core.hash_password(l_username, p_password), TRIM(p_full_name),
            LOWER(TRIM(p_email)), UPPER(p_role))
    RETURNING user_id INTO l_id;
    RETURN l_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      bad_input('Username "' || l_username || '" or that email is already taken.');
  END insert_user;

  ------------------------------------------------------------------ accounts
  -- BR9: anyone may self-register as a patient (no login), but only from age 16,
  -- with a strong enough password.
  FUNCTION register_patient(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                            p_email IN VARCHAR2, p_gender IN VARCHAR2, p_date_of_birth IN DATE,
                            p_clinic_name IN VARCHAR2, p_main_concern IN VARCHAR2 DEFAULT NULL,
                            p_phone IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
    l_user_id    NUMBER;
    l_patient_id NUMBER;
    l_concern_id NUMBER;
    l_clinic_id  NUMBER;
    l_age        NUMBER;
  BEGIN
    IF p_date_of_birth IS NULL OR p_date_of_birth > SYSDATE THEN
      bad_input('Please give a valid date of birth (not in the future).');
    END IF;
    l_age := TRUNC(MONTHS_BETWEEN(SYSDATE, p_date_of_birth) / 12);
    IF l_age < c_min_patient_age OR l_age > 110 THEN
      rule('Patients must be at least ' || c_min_patient_age ||
           ' to register themselves (age given: ' || l_age || '). Younger patients are registered by staff with a guardian.');
    END IF;
    IF UPPER(p_gender) NOT IN ('F', 'M') OR p_gender IS NULL THEN
      bad_input('Gender must be F or M.');
    END IF;

    IF p_main_concern IS NOT NULL THEN
      BEGIN
        SELECT concern_id INTO l_concern_id
          FROM concerns
         WHERE UPPER(concern_name) LIKE '%' || UPPER(TRIM(p_main_concern)) || '%'
         FETCH FIRST 1 ROW ONLY;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          bad_input('Unknown main concern "' || p_main_concern || '". Leave it empty or use e.g. Depression, Anxiety, Stress.');
      END;
    END IF;

    -- A function private to this package can't be called inside SQL, so look the clinic up first.
    l_clinic_id := clinic_id_of(p_clinic_name);
    l_user_id   := insert_user(p_username, p_password, p_full_name, p_email, 'PATIENT');

    INSERT INTO patients (user_id, gender, date_of_birth, clinic_id, main_concern_id, phone)
    VALUES (l_user_id, UPPER(p_gender), p_date_of_birth, l_clinic_id, l_concern_id, TRIM(p_phone))
    RETURNING patient_id INTO l_patient_id;

    RETURN l_patient_id;
  END register_patient;

  FUNCTION add_clinic(p_clinic_name IN VARCHAR2, p_city IN VARCHAR2, p_country IN VARCHAR2 DEFAULT 'Rwanda') RETURN NUMBER IS
    l_id NUMBER;
  BEGIN
    mb_core.require_role('ADMIN');
    IF TRIM(p_clinic_name) IS NULL OR TRIM(p_city) IS NULL THEN
      bad_input('Clinic name and city are required.');
    END IF;

    INSERT INTO clinics (clinic_name, city, country)
    VALUES (UPPER(TRIM(p_clinic_name)), INITCAP(TRIM(p_city)), INITCAP(TRIM(NVL(p_country, 'Rwanda'))))
    RETURNING clinic_id INTO l_id;
    RETURN l_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      bad_input('A clinic called "' || p_clinic_name || '" already exists.');
  END add_clinic;

  -- BR12: a patient fills the intake questionnaire (same questions as the survey) at most once
  -- every 30 days. The trigger on intake_assessments predicts the risk and raises alerts.
  FUNCTION submit_intake(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER, p_financial_stress IN NUMBER,
                         p_sleep IN VARCHAR2, p_diet IN VARCHAR2, p_study_hours IN NUMBER,
                         p_suicidal_thoughts IN VARCHAR2, p_family_history IN VARCHAR2) RETURN NUMBER IS
    l_patient NUMBER;
    l_last    DATE;
    l_id      NUMBER;
  BEGIN
    mb_core.require_role('PATIENT');
    l_patient := mb_core.current_patient_id;

    IF p_academic_pressure NOT IN (1, 2, 3, 4, 5) OR p_study_satisfaction NOT IN (1, 2, 3, 4, 5)
       OR p_financial_stress NOT IN (1, 2, 3, 4, 5)
       OR p_academic_pressure IS NULL OR p_study_satisfaction IS NULL OR p_financial_stress IS NULL THEN
      bad_input('Pressure, satisfaction and financial stress are answered from 1 (low) to 5 (high).');
    END IF;
    IF p_sleep NOT IN ('<5', '5-6', '7-8', '>8') OR p_sleep IS NULL THEN
      bad_input('Sleep must be one of: <5, 5-6, 7-8, >8 (hours a night).');
    END IF;
    IF UPPER(p_diet) NOT IN ('HEALTHY', 'MODERATE', 'UNHEALTHY') OR p_diet IS NULL THEN
      bad_input('Diet must be HEALTHY, MODERATE or UNHEALTHY.');
    END IF;
    IF p_study_hours NOT BETWEEN 0 AND 16 OR p_study_hours IS NULL THEN
      bad_input('Study or work hours must be between 0 and 16 a day.');
    END IF;
    IF UPPER(p_suicidal_thoughts) NOT IN ('Y', 'N') OR UPPER(p_family_history) NOT IN ('Y', 'N')
       OR p_suicidal_thoughts IS NULL OR p_family_history IS NULL THEN
      bad_input('Answer Y or N for suicidal thoughts and family history.');
    END IF;

    SELECT MAX(assessed_at) INTO l_last FROM intake_assessments WHERE patient_id = l_patient;
    IF l_last > SYSDATE - c_intake_days THEN
      rule('You already completed an intake on ' || TO_CHAR(l_last, 'DD-Mon-YYYY') ||
           '. You can complete a new one from ' || TO_CHAR(l_last + c_intake_days, 'DD-Mon-YYYY') || '.');
    END IF;

    INSERT INTO intake_assessments (patient_id, academic_pressure, study_satisfaction, financial_stress,
                                    sleep_band, diet, study_hours, suicidal_thoughts, family_history)
    VALUES (l_patient, p_academic_pressure, p_study_satisfaction, p_financial_stress, p_sleep,
            UPPER(p_diet), p_study_hours, UPPER(p_suicidal_thoughts), UPPER(p_family_history))
    RETURNING assessment_id INTO l_id;
    RETURN l_id;
  END submit_intake;

  FUNCTION create_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                       p_email IN VARCHAR2, p_role IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    mb_core.require_role('ADMIN');
    IF UPPER(p_role) NOT IN ('ADMIN', 'RECEPTIONIST') THEN
      bad_input('Use create_therapist for therapists and register_patient for patients. Allowed here: ADMIN, RECEPTIONIST.');
    END IF;
    RETURN insert_user(p_username, p_password, p_full_name, p_email, p_role);
  END create_user;

  FUNCTION create_therapist(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                            p_email IN VARCHAR2, p_specialization IN VARCHAR2, p_clinic_name IN VARCHAR2,
                            p_license_no IN VARCHAR2, p_max_daily IN NUMBER DEFAULT 6) RETURN NUMBER IS
    l_user_id NUMBER;
    l_spec_id   NUMBER;
    l_clinic_id NUMBER;
    l_id        NUMBER;
  BEGIN
    mb_core.require_role('ADMIN');

    BEGIN
      SELECT spec_id INTO l_spec_id FROM specializations WHERE UPPER(spec_name) = UPPER(TRIM(p_specialization));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        mb_core.raise_error(mb_core.c_err_not_found, 'Specialization "' || p_specialization || '" does not exist.');
    END;

    l_clinic_id := clinic_id_of(p_clinic_name);
    l_user_id   := insert_user(p_username, p_password, p_full_name, p_email, 'THERAPIST');

    INSERT INTO therapists (user_id, spec_id, clinic_id, license_no, max_daily_sessions)
    VALUES (l_user_id, l_spec_id, l_clinic_id, UPPER(TRIM(p_license_no)), p_max_daily)
    RETURNING therapist_id INTO l_id;
    RETURN l_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      bad_input('License number ' || p_license_no || ' is already registered.');
  END create_therapist;

  PROCEDURE set_user_status(p_username IN VARCHAR2, p_status IN VARCHAR2) IS
  BEGIN
    mb_core.require_role('ADMIN');

    IF UPPER(p_status) NOT IN ('ACTIVE', 'INACTIVE') THEN
      bad_input('Status must be ACTIVE or INACTIVE.');
    END IF;
    IF LOWER(TRIM(p_username)) = mb_core.current_username THEN
      rule('You cannot change the status of your own account.');
    END IF;

    UPDATE app_users SET status = UPPER(p_status) WHERE username = LOWER(TRIM(p_username));
    IF SQL%ROWCOUNT = 0 THEN
      mb_core.raise_error(mb_core.c_err_not_found, 'User "' || p_username || '" does not exist.');
    END IF;
  END set_user_status;

  PROCEDURE unblock_patient(p_patient_id IN NUMBER) IS
  BEGIN
    mb_core.require_role('ADMIN');
    UPDATE patients SET booking_blocked = 'N' WHERE patient_id = p_patient_id AND booking_blocked = 'Y';
    IF SQL%ROWCOUNT = 0 THEN
      rule('Patient ' || p_patient_id || ' does not exist or is not blocked.');
    END IF;
  END unblock_patient;

  ------------------------------------------------------------------ slots
  -- BR8: therapists open slots only in the future, Monday to Saturday, starting 08:00-17:00.
  FUNCTION open_slots(p_day IN DATE, p_first_hour IN NUMBER, p_count IN NUMBER) RETURN NUMBER IS
    l_therapist NUMBER;
    l_start     DATE;
    l_created   NUMBER := 0;
  BEGIN
    mb_core.require_role('THERAPIST');
    l_therapist := mb_core.current_therapist_id;

    IF p_count NOT BETWEEN 1 AND 10 THEN
      bad_input('You can open between 1 and 10 slots at a time.');
    END IF;
    IF TO_CHAR(p_day, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH') = 'SUN' THEN
      rule('Clinics are closed on Sunday. Choose another day.');
    END IF;
    IF p_first_hour < c_first_slot_hour OR p_first_hour + p_count - 1 > c_last_slot_hour THEN
      rule('Sessions must start between ' || c_first_slot_hour || ':00 and ' || c_last_slot_hour || ':00.');
    END IF;

    FOR i IN 0 .. p_count - 1 LOOP
      l_start := TRUNC(p_day) + (p_first_hour + i) / 24;
      IF l_start <= SYSDATE THEN
        rule('Slot ' || TO_CHAR(l_start, 'DD-Mon HH24:MI') || ' is in the past. Slots must be in the future.');
      END IF;
      BEGIN
        INSERT INTO therapist_slots (therapist_id, slot_start) VALUES (l_therapist, l_start);
        l_created := l_created + 1;
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN NULL;   -- slot already exists: skip it, keep the others
      END;
    END LOOP;

    RETURN l_created;
  END open_slots;

  FUNCTION count_recent_noshows(p_patient_id IN NUMBER) RETURN NUMBER IS
    l_n NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_n FROM appointments
     WHERE patient_id = p_patient_id AND status = 'NO_SHOW' AND appt_date >= SYSDATE - 90;
    RETURN l_n;
  END count_recent_noshows;

  ------------------------------------------------------------------ booking
  FUNCTION book_appointment(p_slot_id IN NUMBER, p_patient_id IN NUMBER DEFAULT NULL,
                            p_sms_reminder IN VARCHAR2 DEFAULT 'Y') RETURN NUMBER IS
    l_patient    patients%ROWTYPE;
    l_slot       therapist_slots%ROWTYPE;
    l_therapist  therapists%ROWTYPE;
    l_ther_state app_users.status%TYPE;
    l_upcoming   NUMBER;
    l_same_day   NUMBER;
    l_day_load   NUMBER;
    l_appt_id    NUMBER;
  BEGIN
    mb_core.require_role('PATIENT,RECEPTIONIST,ADMIN');

    -- A patient can only book for themselves. Staff must say which patient.
    IF mb_core.current_role = 'PATIENT' THEN
      IF p_patient_id IS NOT NULL AND p_patient_id <> mb_core.current_patient_id THEN
        mb_core.raise_error(mb_core.c_err_access_denied, 'Patients can only book appointments for themselves.');
      END IF;
      SELECT * INTO l_patient FROM patients WHERE patient_id = mb_core.current_patient_id;
    ELSE
      IF p_patient_id IS NULL THEN
        bad_input('Staff must give the patient ID to book for.');
      END IF;
      BEGIN
        SELECT * INTO l_patient FROM patients WHERE patient_id = p_patient_id;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          mb_core.raise_error(mb_core.c_err_not_found, 'Patient ' || p_patient_id || ' does not exist.');
      END;
    END IF;

    -- FOR UPDATE locks the slot so two people cannot book it at the same moment.
    BEGIN
      SELECT * INTO l_slot FROM therapist_slots WHERE slot_id = p_slot_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        mb_core.raise_error(mb_core.c_err_not_found, 'Slot ' || p_slot_id || ' does not exist.');
    END;

    -- BR1
    IF l_slot.status <> 'OPEN' THEN
      rule('Slot ' || p_slot_id || ' is not available (it is ' || l_slot.status || ').');
    END IF;
    IF l_slot.slot_start < SYSDATE + c_min_hours_ahead / 24 THEN
      rule('Sessions must be booked at least ' || c_min_hours_ahead || ' hours ahead.');
    END IF;

    SELECT * INTO l_therapist FROM therapists WHERE therapist_id = l_slot.therapist_id;
    SELECT status INTO l_ther_state FROM app_users WHERE user_id = l_therapist.user_id;
    IF l_ther_state <> 'ACTIVE' THEN
      rule('This therapist is not taking bookings at the moment.');
    END IF;

    SELECT COUNT(*) INTO l_day_load FROM clinics WHERE clinic_id = l_therapist.clinic_id AND is_active = 'Y';
    IF l_day_load = 0 THEN
      rule('This clinic is closed for bookings.');
    END IF;

    -- BR5
    IF l_patient.booking_blocked = 'Y' THEN
      rule('Booking is blocked for this patient after ' || count_recent_noshows(l_patient.patient_id) ||
           ' missed sessions in 90 days. An admin must review and unblock the account.');
    END IF;

    -- BR13: the therapist needs the intake answers before the first session.
    SELECT COUNT(*) INTO l_day_load FROM intake_assessments WHERE patient_id = l_patient.patient_id;
    IF l_day_load = 0 THEN
      rule('Please complete the intake questionnaire first (mb_app.intake). It helps your therapist prepare.');
    END IF;

    -- BR2
    SELECT COUNT(*),
           SUM(CASE WHEN TRUNC(appt_date) = TRUNC(l_slot.slot_start) THEN 1 ELSE 0 END)
      INTO l_upcoming, l_same_day
      FROM appointments
     WHERE patient_id = l_patient.patient_id AND status = 'BOOKED' AND appt_date >= SYSDATE;

    IF l_upcoming >= c_max_upcoming THEN
      rule('A patient can hold at most ' || c_max_upcoming || ' upcoming sessions. Attend or cancel one first.');
    END IF;
    IF l_same_day > 0 THEN
      rule('This patient already has a session on ' || TO_CHAR(l_slot.slot_start, 'DD-Mon-YYYY') || '.');
    END IF;

    -- BR3
    SELECT COUNT(*) INTO l_day_load
      FROM appointments
     WHERE therapist_id = l_therapist.therapist_id
       AND status IN ('BOOKED', 'ATTENDED')
       AND TRUNC(appt_date) = TRUNC(l_slot.slot_start);

    IF l_day_load >= l_therapist.max_daily_sessions THEN
      rule('This therapist is fully booked on ' || TO_CHAR(l_slot.slot_start, 'DD-Mon-YYYY') ||
           ' (' || l_therapist.max_daily_sessions || ' sessions a day).');
    END IF;

    INSERT INTO appointments (patient_id, therapist_id, clinic_id, slot_id, booked_at, appt_date,
                              sms_reminder, status)
    VALUES (l_patient.patient_id, l_therapist.therapist_id, l_therapist.clinic_id, l_slot.slot_id,
            SYSDATE, l_slot.slot_start, CASE WHEN UPPER(p_sms_reminder) = 'Y' THEN 'Y' ELSE 'N' END, 'BOOKED')
    RETURNING appt_id INTO l_appt_id;

    RETURN l_appt_id;
  END book_appointment;

  -- BR4: patients cancel at least 24 hours before, with a reason. Staff may cancel any time.
  PROCEDURE cancel_appointment(p_appt_id IN NUMBER, p_reason IN VARCHAR2) IS
    l_appt appointments%ROWTYPE;
  BEGIN
    mb_core.require_role('PATIENT,RECEPTIONIST,ADMIN');

    BEGIN
      SELECT * INTO l_appt FROM appointments WHERE appt_id = p_appt_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        mb_core.raise_error(mb_core.c_err_not_found, 'Appointment ' || p_appt_id || ' does not exist.');
    END;

    IF mb_core.current_role = 'PATIENT' THEN
      IF l_appt.patient_id <> mb_core.current_patient_id THEN
        mb_core.raise_error(mb_core.c_err_access_denied, 'You can only cancel your own appointments.');
      END IF;
      IF l_appt.appt_date < SYSDATE + c_cancel_hours / 24 THEN
        rule('Cancellations must be made at least ' || c_cancel_hours ||
             ' hours before the session. Please contact the clinic.');
      END IF;
    END IF;

    IF l_appt.status <> 'BOOKED' THEN
      rule('Only BOOKED appointments can be cancelled. This one is ' || l_appt.status || '.');
    END IF;
    IF TRIM(p_reason) IS NULL OR LENGTH(TRIM(p_reason)) < 3 THEN
      bad_input('Please give a reason for cancelling.');
    END IF;

    UPDATE appointments SET status = 'CANCELLED', cancel_reason = TRIM(p_reason) WHERE appt_id = p_appt_id;
  END cancel_appointment;

  -- BR6: only the assigned therapist records attendance, and only once the session has started.
  PROCEDURE record_attendance(p_appt_id IN NUMBER, p_attended IN VARCHAR2) IS
    l_appt appointments%ROWTYPE;
  BEGIN
    mb_core.require_role('THERAPIST');

    BEGIN
      SELECT * INTO l_appt FROM appointments WHERE appt_id = p_appt_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        mb_core.raise_error(mb_core.c_err_not_found, 'Appointment ' || p_appt_id || ' does not exist.');
    END;

    IF NVL(l_appt.therapist_id, -1) <> mb_core.current_therapist_id THEN
      mb_core.raise_error(mb_core.c_err_access_denied, 'You can only record attendance for your own sessions.');
    END IF;
    IF l_appt.status <> 'BOOKED' THEN
      rule('Attendance was already recorded for this session (' || l_appt.status || ').');
    END IF;
    IF l_appt.appt_date > SYSDATE THEN
      rule('This session starts on ' || TO_CHAR(l_appt.appt_date, 'DD-Mon-YYYY HH24:MI') ||
           '. Attendance can only be recorded after it starts.');
    END IF;
    IF UPPER(p_attended) NOT IN ('Y', 'N') OR p_attended IS NULL THEN
      bad_input('Attended must be Y or N.');
    END IF;

    UPDATE appointments
       SET status = CASE UPPER(p_attended) WHEN 'Y' THEN 'ATTENDED' ELSE 'NO_SHOW' END
     WHERE appt_id = p_appt_id;
  END record_attendance;

  -- BR7: one note per session, only by its therapist, only after the patient attended.
  FUNCTION add_session_note(p_appt_id IN NUMBER, p_mood_score IN NUMBER, p_risk_level IN VARCHAR2,
                            p_note_text IN VARCHAR2) RETURN NUMBER IS
    l_appt appointments%ROWTYPE;
    l_id   NUMBER;
  BEGIN
    mb_core.require_role('THERAPIST');

    BEGIN
      SELECT * INTO l_appt FROM appointments WHERE appt_id = p_appt_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        mb_core.raise_error(mb_core.c_err_not_found, 'Appointment ' || p_appt_id || ' does not exist.');
    END;

    IF NVL(l_appt.therapist_id, -1) <> mb_core.current_therapist_id THEN
      mb_core.raise_error(mb_core.c_err_access_denied, 'You can only write notes for your own sessions.');
    END IF;
    IF l_appt.status <> 'ATTENDED' THEN
      rule('Notes can only be written for sessions the patient attended (this one is ' || l_appt.status || ').');
    END IF;
    IF p_mood_score NOT BETWEEN 1 AND 10 OR p_mood_score IS NULL THEN
      bad_input('Mood score must be between 1 and 10.');
    END IF;
    IF UPPER(p_risk_level) NOT IN ('LOW', 'MEDIUM', 'HIGH') OR p_risk_level IS NULL THEN
      bad_input('Risk level must be LOW, MEDIUM or HIGH.');
    END IF;
    IF LENGTH(TRIM(p_note_text)) < 10 OR p_note_text IS NULL THEN
      bad_input('The note must be at least 10 characters.');
    END IF;

    INSERT INTO session_notes (appt_id, therapist_id, mood_score, risk_level, note_text)
    VALUES (p_appt_id, l_appt.therapist_id, p_mood_score, UPPER(p_risk_level), TRIM(p_note_text))
    RETURNING note_id INTO l_id;
    RETURN l_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      rule('A note already exists for appointment ' || p_appt_id || '. Each session has one note.');
  END add_session_note;

  ------------------------------------------------------------------ payments, alerts
  PROCEDURE mark_payment_paid(p_appt_id IN NUMBER) IS
  BEGIN
    mb_core.require_role('RECEPTIONIST,ADMIN');
    UPDATE payments SET status = 'PAID' WHERE appt_id = p_appt_id AND status = 'PENDING';
    IF SQL%ROWCOUNT = 0 THEN
      rule('No pending payment for appointment ' || p_appt_id || '.');
    END IF;
  END mark_payment_paid;

  PROCEDURE close_alert(p_alert_id IN NUMBER) IS
    l_alert   alerts%ROWTYPE;
    l_allowed NUMBER;
  BEGIN
    mb_core.require_role('THERAPIST,RECEPTIONIST,ADMIN');

    BEGIN
      SELECT * INTO l_alert FROM alerts WHERE alert_id = p_alert_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        mb_core.raise_error(mb_core.c_err_not_found, 'Alert ' || p_alert_id || ' does not exist.');
    END;

    IF mb_core.current_role = 'THERAPIST' THEN
      SELECT COUNT(*) INTO l_allowed
        FROM therapists t
       WHERE t.therapist_id = mb_core.current_therapist_id
         AND (t.therapist_id = l_alert.therapist_id
              OR (l_alert.therapist_id IS NULL AND t.clinic_id =
                    (SELECT p.clinic_id FROM patients p WHERE p.patient_id = l_alert.patient_id)));
      IF l_allowed = 0 THEN
        mb_core.raise_error(mb_core.c_err_access_denied, 'Therapists can only close alerts about their own patients.');
      END IF;
    END IF;
    IF l_alert.status = 'CLOSED' THEN
      rule('Alert ' || p_alert_id || ' is already closed.');
    END IF;

    UPDATE alerts SET status = 'CLOSED' WHERE alert_id = p_alert_id;
    mb_core.log_audit('ALERTS', p_alert_id, 'CLOSED', 'OPEN', 'CLOSED');
  END close_alert;
END mb_booking;
/
