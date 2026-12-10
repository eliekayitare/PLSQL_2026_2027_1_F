-- 05_pkg_land.sql | The system's actions: one procedure per user action (Option B interface)
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
-- Every procedure: 1) checks the person's role (pkg_access), 2) checks the business rules,
-- 3) does the work, 4) prints a clear message with DBMS_OUTPUT, 5) commits. On any error it rolls back.
-- Run in LAND_DB after 04_access_rules.sql.

CREATE OR REPLACE PACKAGE pkg_land AS
  -- Land Officer: new parcel for a household, with its first registration (rules 1, 2, 3)
  PROCEDURE register_parcel (p_username IN VARCHAR2, p_household_id IN NUMBER, p_parcel_no IN NUMBER,
                             p_land_use_id IN NUMBER, p_area IN NUMBER, p_unit_id IN NUMBER,
                             p_acquisition_type_id IN NUMBER DEFAULT NULL);
  -- Land Officer: register a parcel that exists but has no active registration (rule 3)
  PROCEDURE register_existing_parcel (p_username IN VARCHAR2, p_parcel_id IN NUMBER, p_household_id IN NUMBER);
  -- Land Officer: transfer a parcel to another household (rule 4)
  PROCEDURE transfer_parcel (p_username IN VARCHAR2, p_parcel_id IN NUMBER, p_to_household_id IN NUMBER);
  -- Land Officer: open and close disputes (rule 6)
  PROCEDURE open_dispute (p_username IN VARCHAR2, p_parcel_id IN NUMBER,
                          p_dispute_type_id IN NUMBER DEFAULT NULL, p_notes IN VARCHAR2 DEFAULT NULL);
  PROCEDURE close_dispute (p_username IN VARCHAR2, p_dispute_id IN NUMBER, p_resolution_date IN DATE);
  -- Landowner: ask the land officers to transfer his or her own parcel
  PROCEDURE request_transfer (p_username IN VARCHAR2, p_parcel_id IN NUMBER, p_to_household_id IN NUMBER);
  -- Administrator: users
  PROCEDURE create_user (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                         p_role_name IN VARCHAR2, p_household_id IN NUMBER DEFAULT NULL);
  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN VARCHAR2);
END pkg_land;
/

CREATE OR REPLACE PACKAGE BODY pkg_land AS

  ---------------------------------------------------------------
  PROCEDURE register_parcel (p_username IN VARCHAR2, p_household_id IN NUMBER, p_parcel_no IN NUMBER,
                             p_land_use_id IN NUMBER, p_area IN NUMBER, p_unit_id IN NUMBER,
                             p_acquisition_type_id IN NUMBER DEFAULT NULL) IS
    v_factor NUMBER;
    v_n      NUMBER;
    v_pid    NUMBER;
  BEGIN
    pkg_access.check_access (p_username, 'REGISTER_PARCEL');

    -- rule 1: area greater than 0 and a valid unit
    IF p_area IS NULL OR p_area <= 0 THEN
      RAISE_APPLICATION_ERROR (-20004, 'Invalid area: the area must be greater than 0.');
    END IF;
    BEGIN
      SELECT to_sqm INTO v_factor FROM unit WHERE unit_id = p_unit_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR (-20004, 'Invalid unit: unit ' || p_unit_id || ' does not exist.');
    END;

    -- rule 2: a location (through the household) and a current land use
    SELECT COUNT (*) INTO v_n FROM household WHERE household_id = p_household_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20005, 'Missing data: household ' || p_household_id
                                       || ' does not exist. A parcel needs an owner with a location.');
    END IF;
    SELECT COUNT (*) INTO v_n FROM land_use WHERE land_use_id = p_land_use_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20005, 'Missing data: land use ' || p_land_use_id
                                       || ' does not exist. A parcel needs a current land use.');
    END IF;

    IF p_acquisition_type_id IS NOT NULL THEN
      SELECT COUNT (*) INTO v_n FROM acquisition_type WHERE acquisition_type_id = p_acquisition_type_id;
      IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR (-20014, 'Invalid value: acquisition type ' || p_acquisition_type_id || ' does not exist.');
      END IF;
    END IF;

    SELECT COUNT (*) INTO v_n FROM parcel WHERE household_id = p_household_id AND parcel_no = p_parcel_no;
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR (-20013, 'Duplicate: household ' || p_household_id
                                       || ' already has a parcel number ' || p_parcel_no || '.');
    END IF;

    INSERT INTO parcel (household_id, parcel_no, land_use_id, acquisition_type_id, unit_id,
                        area_value, area_sqm, is_registered)
    VALUES (p_household_id, p_parcel_no, p_land_use_id, p_acquisition_type_id, p_unit_id,
            p_area, ROUND (p_area * v_factor, 2), 'N')
    RETURNING parcel_id INTO v_pid;

    INSERT INTO registration (parcel_id, household_id, registered_by)
    VALUES (v_pid, p_household_id, pkg_access.user_id_of (p_username));

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: parcel ' || v_pid || ' created and registered for household ' || p_household_id
                          || ' (' || ROUND (p_area * v_factor, 2) || ' square meters).');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END register_parcel;

  ---------------------------------------------------------------
  PROCEDURE register_existing_parcel (p_username IN VARCHAR2, p_parcel_id IN NUMBER, p_household_id IN NUMBER) IS
    v_n NUMBER;
  BEGIN
    pkg_access.check_access (p_username, 'REGISTER_PARCEL');

    SELECT COUNT (*) INTO v_n FROM parcel WHERE parcel_id = p_parcel_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20008, 'Parcel ' || p_parcel_id || ' does not exist.');
    END IF;

    SELECT COUNT (*) INTO v_n FROM household WHERE household_id = p_household_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20005, 'Missing data: household ' || p_household_id || ' does not exist.');
    END IF;

    -- rule 3: only one active registration per parcel
    SELECT COUNT (*) INTO v_n FROM registration WHERE parcel_id = p_parcel_id AND status = 'ACTIVE';
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR (-20006, 'Parcel ' || p_parcel_id || ' already has an active registration.');
    END IF;

    INSERT INTO registration (parcel_id, household_id, registered_by)
    VALUES (p_parcel_id, p_household_id, pkg_access.user_id_of (p_username));

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: parcel ' || p_parcel_id || ' is now registered for household ' || p_household_id || '.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END register_existing_parcel;

  ---------------------------------------------------------------
  PROCEDURE transfer_parcel (p_username IN VARCHAR2, p_parcel_id IN NUMBER, p_to_household_id IN NUMBER) IS
    v_from   NUMBER;
    v_n      NUMBER;
    v_new_no NUMBER;
  BEGIN
    pkg_access.check_access (p_username, 'TRANSFER_PARCEL');

    BEGIN
      SELECT household_id INTO v_from FROM parcel WHERE parcel_id = p_parcel_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR (-20008, 'Parcel ' || p_parcel_id || ' does not exist.');
    END;

    SELECT COUNT (*) INTO v_n FROM household WHERE household_id = p_to_household_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20005, 'Missing data: household ' || p_to_household_id || ' does not exist.');
    END IF;
    IF v_from = p_to_household_id THEN
      RAISE_APPLICATION_ERROR (-20014, 'Invalid value: parcel ' || p_parcel_id
                                       || ' already belongs to household ' || p_to_household_id || '.');
    END IF;

    -- rule 4: a parcel with an open dispute cannot be transferred
    SELECT COUNT (*) INTO v_n FROM dispute WHERE parcel_id = p_parcel_id AND status = 'OPEN';
    IF v_n > 0 THEN
      RAISE_APPLICATION_ERROR (-20007, 'Parcel ' || p_parcel_id || ' cannot be transferred: it has '
                                       || v_n || ' open dispute(s).');
    END IF;

    INSERT INTO transfer (parcel_id, from_household, to_household, transferred_by)
    VALUES (p_parcel_id, v_from, p_to_household_id, pkg_access.user_id_of (p_username));

    -- the trigger trg_transfer_owner has changed the owner and the parcel number
    SELECT parcel_no INTO v_new_no FROM parcel WHERE parcel_id = p_parcel_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: parcel ' || p_parcel_id || ' transferred from household ' || v_from
                          || ' to household ' || p_to_household_id || ' (new parcel number ' || v_new_no || ').');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END transfer_parcel;

  ---------------------------------------------------------------
  PROCEDURE open_dispute (p_username IN VARCHAR2, p_parcel_id IN NUMBER,
                          p_dispute_type_id IN NUMBER DEFAULT NULL, p_notes IN VARCHAR2 DEFAULT NULL) IS
    v_n      NUMBER;
    v_id     NUMBER;
    v_status parcel.status%TYPE;
  BEGIN
    pkg_access.check_access (p_username, 'OPEN_DISPUTE');

    -- rule 6: a dispute must be linked to an existing parcel
    SELECT COUNT (*) INTO v_n FROM parcel WHERE parcel_id = p_parcel_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20008, 'Parcel ' || p_parcel_id
                                       || ' does not exist. A dispute must be linked to an existing parcel.');
    END IF;

    IF p_dispute_type_id IS NOT NULL THEN
      SELECT COUNT (*) INTO v_n FROM dispute_type WHERE dispute_type_id = p_dispute_type_id;
      IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR (-20014, 'Invalid value: dispute type ' || p_dispute_type_id || ' does not exist.');
      END IF;
    END IF;

    INSERT INTO dispute (parcel_id, dispute_type_id, opened_by, source, status, opened_date, notes)
    VALUES (p_parcel_id, p_dispute_type_id, pkg_access.user_id_of (p_username), 'SYSTEM', 'OPEN', SYSDATE, p_notes)
    RETURNING dispute_id INTO v_id;

    -- the trigger trg_dispute_parcel_status has locked the parcel
    SELECT status INTO v_status FROM parcel WHERE parcel_id = p_parcel_id;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: dispute ' || v_id || ' opened on parcel ' || p_parcel_id
                          || '. Parcel status is now ' || v_status || '.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END open_dispute;

  ---------------------------------------------------------------
  PROCEDURE close_dispute (p_username IN VARCHAR2, p_dispute_id IN NUMBER, p_resolution_date IN DATE) IS
    v_status  dispute.status%TYPE;
    v_opened  DATE;
    v_parcel  NUMBER;
    v_pstatus parcel.status%TYPE;
  BEGIN
    pkg_access.check_access (p_username, 'CLOSE_DISPUTE');

    BEGIN
      SELECT status, opened_date, parcel_id INTO v_status, v_opened, v_parcel
        FROM dispute WHERE dispute_id = p_dispute_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR (-20009, 'Dispute ' || p_dispute_id || ' does not exist.');
    END;

    IF v_status = 'CLOSED' THEN
      RAISE_APPLICATION_ERROR (-20011, 'Dispute ' || p_dispute_id || ' is already closed.');
    END IF;

    -- rule 6: a closed dispute must have a resolution date
    IF p_resolution_date IS NULL THEN
      RAISE_APPLICATION_ERROR (-20010, 'A closed dispute must have a resolution date.');
    END IF;
    IF p_resolution_date > SYSDATE THEN
      RAISE_APPLICATION_ERROR (-20010, 'The resolution date cannot be in the future.');
    END IF;
    IF v_opened IS NOT NULL AND p_resolution_date < TRUNC (v_opened) THEN
      RAISE_APPLICATION_ERROR (-20010, 'The resolution date cannot be before the date the dispute was opened.');
    END IF;

    UPDATE dispute
       SET status = 'CLOSED', resolution_date = p_resolution_date
     WHERE dispute_id = p_dispute_id;

    -- the trigger trg_dispute_parcel_status has unlocked the parcel if no other dispute is open
    SELECT status INTO v_pstatus FROM parcel WHERE parcel_id = v_parcel;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: dispute ' || p_dispute_id || ' closed on ' || TO_CHAR (p_resolution_date, 'YYYY-MM-DD')
                          || '. Parcel ' || v_parcel || ' status is now ' || v_pstatus || '.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END close_dispute;

  ---------------------------------------------------------------
  PROCEDURE request_transfer (p_username IN VARCHAR2, p_parcel_id IN NUMBER, p_to_household_id IN NUMBER) IS
    v_my_household NUMBER;
    v_owner        NUMBER;
    v_n            NUMBER;
    v_location     NUMBER;
  BEGIN
    pkg_access.check_access (p_username, 'REQUEST_TRANSFER');

    SELECT household_id INTO v_my_household FROM app_user WHERE LOWER (username) = LOWER (TRIM (p_username));

    BEGIN
      SELECT p.household_id, h.location_id INTO v_owner, v_location
        FROM parcel p JOIN household h ON h.household_id = p.household_id
       WHERE p.parcel_id = p_parcel_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR (-20008, 'Parcel ' || p_parcel_id || ' does not exist.');
    END;

    IF v_my_household IS NULL OR v_my_household <> v_owner THEN
      RAISE_APPLICATION_ERROR (-20012, 'You can only request the transfer of your own parcels.');
    END IF;

    SELECT COUNT (*) INTO v_n FROM household WHERE household_id = p_to_household_id;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20005, 'Missing data: household ' || p_to_household_id || ' does not exist.');
    END IF;

    INSERT INTO alert (parcel_id, location_id, alert_type, message)
    VALUES (p_parcel_id, v_location, 'TRANSFER_REQUEST',
            'Owner ' || LOWER (TRIM (p_username)) || ' asks to transfer parcel ' || p_parcel_id
            || ' to household ' || p_to_household_id || '.');

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: your transfer request for parcel ' || p_parcel_id || ' was sent to the land officers.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END request_transfer;

  ---------------------------------------------------------------
  PROCEDURE create_user (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_full_name IN VARCHAR2,
                         p_role_name IN VARCHAR2, p_household_id IN NUMBER DEFAULT NULL) IS
    v_role NUMBER;
    v_n    NUMBER;
  BEGIN
    pkg_access.check_access (p_admin, 'MANAGE_USERS');

    BEGIN
      SELECT role_id INTO v_role FROM role WHERE LOWER (role_name) = LOWER (TRIM (p_role_name));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR (-20014, 'Invalid value: role "' || p_role_name || '" does not exist.');
    END;

    IF p_household_id IS NOT NULL THEN
      SELECT COUNT (*) INTO v_n FROM household WHERE household_id = p_household_id;
      IF v_n = 0 THEN
        RAISE_APPLICATION_ERROR (-20005, 'Missing data: household ' || p_household_id || ' does not exist.');
      END IF;
    END IF;

    BEGIN
      INSERT INTO app_user (username, full_name, role_id, is_active, household_id)
      VALUES (LOWER (TRIM (p_username)), p_full_name, v_role, 'Y', p_household_id);
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR (-20013, 'Duplicate: the username "' || p_username || '" already exists.');
    END;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: user ' || LOWER (TRIM (p_username)) || ' created with role ' || p_role_name || '.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END create_user;

  ---------------------------------------------------------------
  PROCEDURE set_user_active (p_admin IN VARCHAR2, p_username IN VARCHAR2, p_active IN VARCHAR2) IS
    v_flag VARCHAR2 (10) := UPPER (TRIM (p_active));
    v_n    NUMBER;
  BEGIN
    pkg_access.check_access (p_admin, 'MANAGE_USERS');

    IF v_flag IS NULL OR v_flag NOT IN ('Y', 'N') THEN
      RAISE_APPLICATION_ERROR (-20014, 'Invalid value: the active flag must be Y or N.');
    END IF;

    UPDATE app_user SET is_active = v_flag WHERE LOWER (username) = LOWER (TRIM (p_username));
    v_n := SQL%ROWCOUNT;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR (-20001, 'User "' || p_username || '" does not exist.');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE ('OK: user ' || LOWER (TRIM (p_username)) || ' is now '
                          || CASE v_flag WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END || '.');
    pkg_access.clear_actor;
  EXCEPTION
    WHEN OTHERS THEN
      ROLLBACK;
      pkg_access.clear_actor;
      RAISE;
  END set_user_active;

END pkg_land;
/

SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- expected: no rows selected

