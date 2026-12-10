-- 07_test_rules.sql | Try every rule and every role (your practice run and the base of your video steps 6, 7, 8, 9)
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
-- Run in LAND_DB after 06_triggers.sql. Select everything and press F5 (Run Script).
-- Run it ONCE: part B changes data (it creates a parcel, disputes, a user...).
-- The numbers of parcels and households differ from run to run; the messages are what counts.

SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_open_dispute NUMBER;  v_open_parcel NUMBER;   -- a parcel with an open dispute
  v_reg_parcel   NUMBER;                          -- a parcel that is registered
  v_free_parcel  NUMBER;  v_free_hh NUMBER;       -- a parcel with no registration, and its owner
  v_other_hh     NUMBER;  v_open_hh NUMBER;       -- another household (not the other two)
  v_alert_parcel NUMBER;                          -- a parcel in the sector with the most open disputes
  v_owner_parcel NUMBER;  v_new_no NUMBER;  v_d NUMBER;

  PROCEDURE show (p_label IN VARCHAR2, p_msg IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE (RPAD (p_label, 30) || ' -> ' || p_msg);
  END show;
BEGIN
  SELECT dispute_id, parcel_id INTO v_open_dispute, v_open_parcel
    FROM dispute
   WHERE status = 'OPEN' AND dispute_id = (SELECT MIN (dispute_id) FROM dispute WHERE status = 'OPEN');
  SELECT MIN (parcel_id) INTO v_reg_parcel FROM registration WHERE status = 'ACTIVE';
  SELECT MIN (parcel_id) INTO v_free_parcel FROM parcel WHERE is_registered = 'N' AND status = 'ACTIVE';
  SELECT household_id INTO v_free_hh FROM parcel WHERE parcel_id = v_free_parcel;
  SELECT household_id INTO v_open_hh FROM parcel WHERE parcel_id = v_open_parcel;
  SELECT MIN (household_id) INTO v_other_hh FROM household WHERE household_id NOT IN (v_free_hh, v_open_hh);
  SELECT NVL (MAX (parcel_no), 0) + 1 INTO v_new_no FROM parcel WHERE household_id = v_free_hh;
  SELECT MIN (p.parcel_id) INTO v_alert_parcel
    FROM parcel p
         JOIN household h ON h.household_id = p.household_id
         JOIN location l ON l.location_id = h.location_id
   WHERE (l.province_code, l.district_code, l.sector_code) =
         (SELECT province_code, district_code, sector_code
            FROM (SELECT l2.province_code, l2.district_code, l2.sector_code, COUNT (*) n
                    FROM dispute d
                         JOIN parcel p2 ON p2.parcel_id = d.parcel_id
                         JOIN household h2 ON h2.household_id = p2.household_id
                         JOIN location l2 ON l2.location_id = h2.location_id
                   WHERE d.status = 'OPEN'
                   GROUP BY l2.province_code, l2.district_code, l2.sector_code
                   ORDER BY n DESC)
           WHERE ROWNUM = 1);
  SELECT MIN (parcel_id) INTO v_owner_parcel
    FROM parcel WHERE household_id = (SELECT household_id FROM app_user WHERE username = 'owner1');

  DBMS_OUTPUT.PUT_LINE ('=== PART A: the rules and the roles must STOP these actions ===');

  BEGIN pkg_land.register_existing_parcel ('officer_off', v_free_parcel, v_free_hh); show ('A1 inactive officer', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A1 inactive officer', SQLERRM); END;

  BEGIN pkg_land.transfer_parcel ('owner1', v_free_parcel, v_other_hh); show ('A2 landowner transfers', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A2 landowner transfers', SQLERRM); END;

  BEGIN pkg_land.register_existing_parcel ('ghost', v_free_parcel, v_free_hh); show ('A3 unknown user', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A3 unknown user', SQLERRM); END;

  BEGIN pkg_land.register_existing_parcel ('officer1', v_reg_parcel, v_free_hh); show ('A4 rule 3 second registration', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A4 rule 3 second registration', SQLERRM); END;

  BEGIN pkg_land.register_parcel ('officer1', v_free_hh, v_new_no, 1, -5, 1); show ('A5 rule 1 area', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A5 rule 1 area', SQLERRM); END;

  BEGIN pkg_land.register_parcel ('officer1', v_free_hh, v_new_no, 1, 10, 99); show ('A6 rule 1 unit', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A6 rule 1 unit', SQLERRM); END;

  BEGIN pkg_land.register_parcel ('officer1', v_free_hh, v_new_no, 99, 10, 1); show ('A7 rule 2 land use', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A7 rule 2 land use', SQLERRM); END;

  BEGIN pkg_land.transfer_parcel ('officer1', v_open_parcel, v_other_hh); show ('A8 rule 4 open dispute', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A8 rule 4 open dispute', SQLERRM); END;

  BEGIN pkg_land.open_dispute ('officer1', 99999999, 1); show ('A9 rule 6 no such parcel', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A9 rule 6 no such parcel', SQLERRM); END;

  BEGIN pkg_land.close_dispute ('officer1', v_open_dispute, NULL); show ('A10 rule 6 no resolution date', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('A10 rule 6 no resolution date', SQLERRM); END;

  DBMS_OUTPUT.PUT_LINE ('');
  DBMS_OUTPUT.PUT_LINE ('=== PART B: allowed actions, and the triggers that react ===');

  pkg_land.register_parcel ('officer1', v_free_hh, v_new_no, 1, 2.5, 1);          -- 2.5 hectares = 25000 square meters
  pkg_land.register_existing_parcel ('officer1', v_free_parcel, v_free_hh);       -- trigger: registered flag
  pkg_land.open_dispute ('officer1', v_free_parcel, 1, 'Boundary test');          -- trigger: parcel becomes DISPUTED

  BEGIN pkg_land.transfer_parcel ('officer1', v_free_parcel, v_other_hh); show ('B4 transfer while disputed', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('B4 transfer while disputed', SQLERRM); END;

  SELECT MAX (dispute_id) INTO v_d FROM dispute WHERE parcel_id = v_free_parcel AND status = 'OPEN';
  pkg_land.close_dispute ('officer1', v_d, TRUNC (SYSDATE));                      -- trigger: parcel ACTIVE again
  pkg_land.transfer_parcel ('officer1', v_free_parcel, v_other_hh);               -- trigger: new owner

  pkg_land.open_dispute ('officer1', v_alert_parcel, 2, 'Alert test');            -- trigger: alert for the sector

  pkg_land.request_transfer ('owner1', v_owner_parcel, v_other_hh);               -- landowner asks for a transfer

  pkg_land.create_user ('admin1', 'officer2', 'Officer Two', 'Land Officer');
  pkg_land.set_user_active ('admin1', 'officer2', 'N');
  BEGIN pkg_land.open_dispute ('officer2', v_free_parcel, 1); show ('B11 officer2 is now inactive', 'NOT STOPPED (wrong)');
  EXCEPTION WHEN OTHERS THEN show ('B11 officer2 is now inactive', SQLERRM); END;
END;
/

PROMPT === The alerts created by the triggers (newest 3) ===
SELECT alert_type, message FROM alert ORDER BY alert_id DESC FETCH FIRST 3 ROWS ONLY;

PROMPT === The history (newest 12 changes: who, what, when) ===
SELECT audit_id, changed_by, action, table_name, record_id, SUBSTR (new_value, 1, 55) AS new_value
  FROM audit_log ORDER BY audit_id DESC FETCH FIRST 12 ROWS ONLY;

-- ------------------------------------------------------------
-- EXPECTED OUTPUT (part A, the text after "->" must be exactly like this, the numbers can differ):
-- A1 -> ORA-20002: Access denied: the account of "officer_off" is inactive.
-- A2 -> ORA-20003: Access denied: role "Landowner" is not allowed to do TRANSFER_PARCEL.
-- A3 -> ORA-20001: Access denied: user "ghost" does not exist.
-- A4 -> ORA-20006: Parcel <n> already has an active registration.
-- A5 -> ORA-20004: Invalid area: the area must be greater than 0.
-- A6 -> ORA-20004: Invalid unit: unit 99 does not exist.
-- A7 -> ORA-20005: Missing data: land use 99 does not exist. A parcel needs a current land use.
-- A8 -> ORA-20007: Parcel <n> cannot be transferred: it has <n> open dispute(s).
-- A9 -> ORA-20008: Parcel 99999999 does not exist. A dispute must be linked to an existing parcel.
-- A10 -> ORA-20010: A closed dispute must have a resolution date.
-- PART B messages start with "OK:" except B4 (ORA-20007 ...) and B11 (ORA-20002 ...).
-- ------------------------------------------------------------
