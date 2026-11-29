SET SERVEROUTPUT ON SIZE UNLIMITED

-- A. Backfill: ranger refused, admin allowed
BEGIN pkg_alerts.backfill_alerts('RANGER1'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/
BEGIN pkg_alerts.backfill_alerts('ADMIN1'); END;
/
SELECT (SELECT COUNT(*) FROM alerts) alerts,
       (SELECT COUNT(*) FROM notifications) notifications,
       (SELECT COUNT(*) FROM audit_log WHERE table_name='ALERTS') audit_alert_rows
  FROM dual;

-- B. Who sees what
BEGIN pkg_alerts.show_open_alerts('RESEARCHER1'); EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/
BEGIN pkg_alerts.show_open_alerts('RANGER1', 10); END;
/
BEGIN pkg_alerts.show_my_notifications('RANGER1', 3); END;
/

-- C. Resolve alerts (pick two ids from block B and replace 1 and 2 below if needed)
BEGIN pkg_alerts.confirm_alert('RANGER1', 1, 'Verified with park ranger'); END;
/
BEGIN pkg_alerts.confirm_alert('RANGER1', 1);  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM); END;
/
BEGIN pkg_alerts.add_followup('RANGER1', 1, 'Patrol sent to the location'); END;
/

-- D. Direct SQL, bypassing the package: the trigger must still block it
BEGIN
  UPDATE alerts SET alert_status = 'CONFIRMED',
         resolved_by = (SELECT user_id FROM app_users WHERE username = 'RESEARCHER1'),
         resolved_at = SYSTIMESTAMP
   WHERE alert_status = 'OPEN' AND ROWNUM = 1;
EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
/
ROLLBACK;

-- E. History written by the triggers
SELECT table_name, record_id, action, old_value, new_value, changed_by, changed_at
  FROM audit_log WHERE table_name = 'ALERTS' AND action = 'UPDATE' ORDER BY audit_id;
SELECT alert_status, COUNT(*) alerts FROM alerts GROUP BY alert_status;
SELECT alert_id, action_text FROM alert_actions ORDER BY action_id;

-- F. Automatic alert: a protected species creates one, an ordinary species does not.
--    Both inserts are rolled back, so no test data stays.
INSERT INTO sightings (gbif_id, species_id, observer_id, dataset_id, event_date, latitude, longitude)
SELECT 999000000001, sp.species_id, (SELECT MIN(observer_id) FROM observers),
       (SELECT MIN(dataset_id) FROM datasets), DATE '2026-11-01', -1.5, 29.5
  FROM species sp WHERE sp.scientific_name = 'Gorilla beringei';
INSERT INTO sightings (gbif_id, species_id, observer_id, dataset_id, event_date, latitude, longitude)
SELECT 999000000002, sp.species_id, (SELECT MIN(observer_id) FROM observers),
       (SELECT MIN(dataset_id) FROM datasets), DATE '2026-11-01', -1.6, 29.6
  FROM species sp WHERE sp.scientific_name = 'Pycnonotus barbatus';
SELECT s.gbif_id, (SELECT COUNT(*) FROM alerts a WHERE a.sighting_id = s.sighting_id) alerts_created,
       (SELECT ar.area_name FROM areas ar WHERE ar.area_id = s.area_id) area_filled
  FROM sightings s WHERE s.gbif_id IN (999000000001, 999000000002) ORDER BY 1;
ROLLBACK;