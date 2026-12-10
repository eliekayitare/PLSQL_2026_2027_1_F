-- SYNTHETIC TEST ONLY: run in a fresh isolated schema with scheduler DISABLED.
-- Copy flights_demo_01.csv and flights_demo_02.csv to FLIGHT_DIR first.
-- Do not create flights_demo_missing.csv; its absence tests pipeline recovery.
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET SERVEROUTPUT ON
DECLARE n NUMBER;
BEGIN
 SELECT COUNT(*) INTO n FROM file_log;
 IF n<>0 THEN raise_application_error(-20990,'Run tests on a fresh empty schema'); END IF;
 pkg_feed.register_file('flights_demo_01.csv','synthetic-message-01',TIMESTAMP '2026-08-17 14:00:00');
 COMMIT;
 BEGIN
   pkg_feed.register_file('flights_demo_01.csv','synthetic-message-01',TIMESTAMP '2026-08-17 14:00:00');
   raise_application_error(-20991,'Duplicate was incorrectly accepted');
 EXCEPTION WHEN OTHERS THEN
   IF SQLCODE<>-20001 THEN RAISE; END IF;
   DBMS_OUTPUT.PUT_LINE('PASS: duplicate refused: '||SQLERRM);
 END;
 pkg_feed.process_pending;
 SELECT COUNT(*) INTO n FROM clean_flights WHERE status='NOT_YET_OPERATED' AND delay_minutes IS NULL;
 IF n<>2 THEN raise_application_error(-20992,'Expected two pending flights with NULL delay'); END IF;
 SELECT COUNT(*) INTO n FROM clean_flights WHERE status='IN_PROGRESS';
 IF n<>1 THEN raise_application_error(-20992,'Expected one in-progress flight'); END IF;
 SELECT COUNT(*) INTO n FROM flight_rejects;
 IF n<>3 THEN raise_application_error(-20992,'Expected three rejects in file 1'); END IF;
 DBMS_OUTPUT.PUT_LINE('PASS: future, partial actuals and rejects');
 pkg_feed.register_file('flights_demo_missing.csv','synthetic-missing',TIMESTAMP '2026-08-17 14:05:00');
 pkg_feed.register_file('flights_demo_02.csv','synthetic-message-02',TIMESTAMP '2026-08-17 14:15:00');
 COMMIT;
 pkg_feed.process_pending;
 SELECT COUNT(*) INTO n FROM clean_flights;
 IF n<>5 THEN raise_application_error(-20992,'Expected five unique flights'); END IF;
 SELECT COUNT(*) INTO n FROM clean_flights WHERE flight_number=310 AND delay_minutes=20 AND status='DELAYED' AND TRUNC(sta_local)=DATE '2026-08-18';
 IF n<>1 THEN raise_application_error(-20992,'Overnight delay incorrect'); END IF;
 SELECT COUNT(*) INTO n FROM clean_flights WHERE flight_number=402 AND in_time IS NOT NULL AND delay_minutes=0 AND status='ON_TIME';
 IF n<>1 THEN raise_application_error(-20992,'Prior actuals not retained'); END IF;
 SELECT COUNT(*) INTO n FROM file_log WHERE status='LOADED' AND rows_read=7 AND rows_loaded=7;
 IF n<>2 THEN raise_application_error(-20992,'Expected both seven-row files loaded'); END IF;
 SELECT COUNT(*) INTO n FROM flight_rejects;
 IF n<>5 THEN raise_application_error(-20992,'Expected five total rejects'); END IF;
 SELECT COUNT(*) INTO n FROM pipeline_alerts;
 IF n<>1 THEN raise_application_error(-20992,'Expected failed-file alert'); END IF;
 SELECT COUNT(*) INTO n FROM delay_alerts;
 IF n<>2 THEN raise_application_error(-20992,'Expected two delay alerts'); END IF;
 SELECT COUNT(*) INTO n FROM audit_log WHERE field_name='STATUS' AND old_value='NOT_YET_OPERATED' AND new_value='DELAYED';
 IF n<>2 THEN raise_application_error(-20992,'Expected two audited transitions'); END IF;
 DBMS_OUTPUT.PUT_LINE('PASS: merge, overnight delay, failed-file isolation, alerts and audit');
 pkg_feed.set_delay_threshold(30);
 SELECT COUNT(*) INTO n FROM clean_flights WHERE status='DELAYED';
 IF n<>1 THEN raise_application_error(-20992,'Expected one delayed flight at 30 minutes'); END IF;
 ROLLBACK; -- restore 15-minute threshold and undo demonstration reclassification
 DBMS_OUTPUT.PUT_LINE('PASS: configurable rule (rolled back)');
END;
/
SELECT file_id,file_name,status,rows_read,rows_loaded,rows_cleaned,rows_rejected,rows_stale FROM file_log ORDER BY file_id;
SELECT flight_number,operation_date,status,delay_minutes FROM clean_flights ORDER BY flight_number;
SELECT reason,COUNT(*) reject_count FROM flight_rejects GROUP BY reason;
