-- Public API for file registration, processing and delay settings.
CREATE OR REPLACE PACKAGE pkg_feed AUTHID DEFINER AS
  PROCEDURE register_file(p_file_name VARCHAR2,p_message_id VARCHAR2,p_received_at TIMESTAMP);
  PROCEDURE process_pending;
  FUNCTION fn_delay_minutes(p_in DATE,p_sta DATE) RETURN NUMBER;
  PROCEDURE set_delay_threshold(p_minutes NUMBER);
END pkg_feed;
/
CREATE OR REPLACE PACKAGE BODY pkg_feed AS
  e_duplicate EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_duplicate,-1);
  e_bad_row EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bad_row,-20010);
  e_busy EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_busy,-54);
  PROCEDURE invalid(p_reason VARCHAR2) IS
  BEGIN raise_application_error(-20010,p_reason); END;

  -- Register incoming files and reject duplicate message IDs or filenames.
  PROCEDURE register_file(p_file_name VARCHAR2,p_message_id VARCHAR2,p_received_at TIMESTAMP) IS
  BEGIN
    IF p_file_name IS NULL OR LENGTH(p_file_name)>255 OR NOT REGEXP_LIKE(p_file_name,'^flights_[A-Za-z0-9_-]+\.csv$','c') THEN
      raise_application_error(-20002,'Invalid flight file name; use flights_*.csv');
    END IF;
    IF p_message_id IS NULL OR LENGTH(p_message_id)>512 OR p_received_at IS NULL THEN
      raise_application_error(-20003,'Message ID and received timestamp are required');
    END IF;
    INSERT INTO file_log(file_name,message_id,received_at) VALUES(p_file_name,p_message_id,p_received_at);
  EXCEPTION WHEN e_duplicate THEN
    raise_application_error(-20001,'File or email already registered');
  END;

  -- Calculate signed arrival delay; unknown actuals remain NULL.
  FUNCTION fn_delay_minutes(p_in DATE,p_sta DATE) RETURN NUMBER IS
  BEGIN
    IF p_in IS NULL OR p_sta IS NULL THEN RETURN NULL; END IF;
    RETURN ROUND((p_in-p_sta)*1440,2);
  END;
  FUNCTION threshold RETURN NUMBER IS n NUMBER;
  BEGIN SELECT number_value INTO n FROM settings WHERE setting_name='DELAY_THRESHOLD_MIN'; RETURN n; END;
  FUNCTION status_for(p_delay NUMBER,p_out DATE,p_off DATE,p_on DATE,p_limit NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_delay IS NOT NULL THEN
      IF p_delay>p_limit THEN RETURN 'DELAYED'; ELSE RETURN 'ON_TIME'; END IF;
    ELSIF p_out IS NOT NULL OR p_off IS NOT NULL OR p_on IS NOT NULL THEN RETURN 'IN_PROGRESS';
    ELSE RETURN 'NOT_YET_OPERATED'; END IF;
  END;
  FUNCTION parse_day(p_value VARCHAR2,p_format VARCHAR2,p_field VARCHAR2) RETURN DATE IS d DATE;
  BEGIN
    IF TRIM(p_value) IS NULL THEN invalid('Missing '||p_field); END IF;
    BEGIN d:=TO_DATE(TRIM(p_value),p_format,'NLS_DATE_LANGUAGE=English');
    EXCEPTION WHEN OTHERS THEN invalid('Invalid '||p_field||' (expected '||p_format||')'); END;
    RETURN d;
  END;
  FUNCTION minutes_of_day(p_value VARCHAR2,p_field VARCHAR2,p_required BOOLEAN DEFAULT FALSE) RETURN NUMBER IS
    v VARCHAR2(4000):=TRIM(p_value);
  BEGIN
    IF v IS NULL THEN
      IF p_required THEN invalid('Missing '||p_field); END IF; RETURN NULL;
    END IF;
    IF NOT REGEXP_LIKE(v,'^([01][0-9]|2[0-3]):[0-5][0-9]$','c') THEN invalid('Invalid '||p_field||' (expected HH24:MI)'); END IF;
    RETURN TO_NUMBER(SUBSTR(v,1,2))*60+TO_NUMBER(SUBSTR(v,4,2));
  END;
  FUNCTION near_time(p_value VARCHAR2,p_anchor DATE,p_field VARCHAR2) RETURN DATE IS
    m NUMBER; d DATE;
  BEGIN
    m:=minutes_of_day(p_value,p_field); IF m IS NULL THEN RETURN NULL; END IF;
    d:=TRUNC(p_anchor)+m/1440;
    IF d-p_anchor>0.5 THEN d:=d-1; ELSIF p_anchor-d>0.5 THEN d:=d+1; END IF;
    RETURN d;
  END;

  -- Dynamic SELECT LOCATION override: unlike ALTER TABLE, it does not commit the transaction.
  PROCEDURE load_file(p_file_id NUMBER,p_file_name VARCHAR2,p_read OUT NOCOPY NUMBER,p_loaded OUT NOCOPY NUMBER) IS
    TYPE t_text IS TABLE OF VARCHAR2(4000);
    a_schedule_date t_text;
    a_aircraft_registration t_text;
    a_flight_number t_text;
    a_suffix t_text;
    a_origin_airport t_text;
    a_destination_airport t_text;
    a_std_local t_text;
    a_sta_local t_text;
    a_service_type t_text;
    a_etd_atd t_text;
    a_eta_ata t_text;
    a_out_time t_text;
    a_off_time t_text;
    a_on_time t_text;
    a_in_time t_text;
    a_operation_date t_text;
    a_source_line t_text;
    c SYS_REFCURSOR; q VARCHAR2(32767); n NUMBER;
  BEGIN
    p_read:=0; p_loaded:=0;
    q:=' FROM ext_flights EXTERNAL MODIFY (LOCATION ('||DBMS_ASSERT.ENQUOTE_LITERAL(p_file_name)||'))';
    EXECUTE IMMEDIATE 'SELECT COUNT(*)'||q INTO n;
    IF n=0 THEN raise_application_error(-20004,'Empty flight file'); END IF;
    -- Remove surrounding CSV quotes; keep source_line unchanged.
    OPEN c FOR q'[SELECT TRIM(BOTH '"' FROM TRIM(schedule_date)),
      TRIM(BOTH '"' FROM TRIM(aircraft_registration)),
      TRIM(BOTH '"' FROM TRIM(flight_number)),
      TRIM(BOTH '"' FROM TRIM(suffix)),
      TRIM(BOTH '"' FROM TRIM(origin_airport)),
      TRIM(BOTH '"' FROM TRIM(destination_airport)),
      TRIM(BOTH '"' FROM TRIM(std_local)),
      TRIM(BOTH '"' FROM TRIM(sta_local)),
      TRIM(BOTH '"' FROM TRIM(service_type)),
      TRIM(BOTH '"' FROM TRIM(etd_atd)),
      TRIM(BOTH '"' FROM TRIM(eta_ata)),
      TRIM(BOTH '"' FROM TRIM(out_time)),
      TRIM(BOTH '"' FROM TRIM(off_time)),
      TRIM(BOTH '"' FROM TRIM(on_time)),
      TRIM(BOTH '"' FROM TRIM(in_time)),
      TRIM(BOTH '"' FROM TRIM(operation_date)), source_line ]'||q;
    LOOP
      FETCH c BULK COLLECT INTO a_schedule_date, a_aircraft_registration, a_flight_number, a_suffix, a_origin_airport, a_destination_airport, a_std_local, a_sta_local, a_service_type, a_etd_atd, a_eta_ata, a_out_time, a_off_time, a_on_time, a_in_time, a_operation_date, a_source_line LIMIT 200;
      EXIT WHEN a_schedule_date.COUNT=0;
      p_read:=p_read+a_schedule_date.COUNT;
      FORALL i IN 1..a_schedule_date.COUNT
        INSERT INTO raw_flights(file_id,schedule_date, aircraft_registration, flight_number, suffix, origin_airport, destination_airport, std_local, sta_local, service_type, etd_atd, eta_ata, out_time, off_time, on_time, in_time, operation_date, source_line)
        VALUES(p_file_id,a_schedule_date(i), a_aircraft_registration(i), a_flight_number(i), a_suffix(i), a_origin_airport(i), a_destination_airport(i), a_std_local(i), a_sta_local(i), a_service_type(i), a_etd_atd(i), a_eta_ata(i), a_out_time(i), a_off_time(i), a_on_time(i), a_in_time(i), a_operation_date(i), a_source_line(i));
      p_loaded:=p_loaded+SQL%ROWCOUNT;
    END LOOP;
    CLOSE c;
    IF n<>p_read THEN raise_application_error(-20005,'File changed during reading'); END IF;
  EXCEPTION WHEN OTHERS THEN
    IF c%ISOPEN THEN CLOSE c; END IF;
    RAISE;
  END;

  -- Validate and merge records using the documented schedule-date key.
  PROCEDURE clean_file(p_file_id NUMBER,p_received TIMESTAMP,p_clean OUT NOCOPY NUMBER,p_reject OUT NOCOPY NUMBER,p_stale OUT NOCOPY NUMBER) IS
    v clean_flights%ROWTYPE; old_f clean_flights%ROWTYPE;
    v_std NUMBER; v_sta NUMBER; v_limit NUMBER:=threshold; v_dummy NUMBER; v_exists BOOLEAN;
    TYPE seen_keys IS TABLE OF BOOLEAN INDEX BY VARCHAR2(100);
    seen seen_keys; k VARCHAR2(100); l_reason VARCHAR2(1000);
  BEGIN
    p_clean:=0; p_reject:=0; p_stale:=0;
    FOR r IN (SELECT * FROM raw_flights WHERE file_id=p_file_id ORDER BY raw_id) LOOP
      BEGIN
        -- Validate the full line before interpreting any field.
        IF r.source_line IS NULL OR TRIM(r.source_line) IS NULL THEN
          invalid('Blank CSV line');
        END IF;
        IF REGEXP_COUNT(r.source_line, ',') <> 15 THEN
          invalid('Expected 16 CSV fields; found '||(REGEXP_COUNT(r.source_line, ',')+1));
        END IF;
        IF NOT REGEXP_LIKE(r.source_line,
          '^([^",]*|[[:space:]]*"[^",]*"[[:space:]]*)(,([^",]*|[[:space:]]*"[^",]*"[[:space:]]*)){15}$', 'c') THEN
          invalid('Invalid CSV field quoting');
        END IF;
        v.schedule_date:=parse_day(r.schedule_date,'FXMMDDYYYY','schedule_date');
        v.operation_date:=parse_day(r.operation_date,'FXMM/DD/YYYY','operation_date');
        IF ABS(v.operation_date-v.schedule_date)>1 THEN invalid('Schedule and operation dates differ by more than one day'); END IF;
        IF TRIM(r.flight_number) IS NULL OR NOT REGEXP_LIKE(TRIM(r.flight_number),'^[0-9]{1,8}$') THEN invalid('Flight number must have 1 to 8 digits'); END IF;
        v.flight_number:=TO_NUMBER(TRIM(r.flight_number));
        IF v.flight_number=0 THEN invalid('Flight number must be positive'); END IF;
        IF TRIM(r.aircraft_registration) IS NULL OR NOT REGEXP_LIKE(TRIM(r.aircraft_registration),'^[A-Za-z0-9-]{1,20}$') THEN invalid('Invalid aircraft registration'); END IF;
        v.aircraft_registration:=UPPER(TRIM(r.aircraft_registration));
        IF TRIM(r.suffix) IS NOT NULL AND NOT REGEXP_LIKE(TRIM(r.suffix),'^[A-Za-z0-9]{1,10}$') THEN invalid('Invalid flight suffix'); END IF;
        v.suffix:=NVL(UPPER(TRIM(r.suffix)),'~');
        IF TRIM(r.origin_airport) IS NULL OR TRIM(r.destination_airport) IS NULL OR
           NOT REGEXP_LIKE(TRIM(r.origin_airport),'^[A-Za-z]{3}$') OR NOT REGEXP_LIKE(TRIM(r.destination_airport),'^[A-Za-z]{3}$') THEN invalid('Airport code must be three letters'); END IF;
        v.origin_airport:=UPPER(TRIM(r.origin_airport)); v.destination_airport:=UPPER(TRIM(r.destination_airport));
        IF v.origin_airport=v.destination_airport THEN invalid('Origin and destination must differ'); END IF;
        IF TRIM(r.service_type) IS NULL OR LENGTH(TRIM(r.service_type))<>1 THEN invalid('Invalid service type'); END IF;
        v.service_type:=UPPER(TRIM(r.service_type));
        SELECT COUNT(*) INTO v_dummy FROM service_types WHERE service_code=v.service_type;
        IF v_dummy=0 THEN invalid('Unknown service type: '||v.service_type); END IF;
        v_std:=minutes_of_day(r.std_local,'std_local',TRUE); v_sta:=minutes_of_day(r.sta_local,'sta_local',TRUE);
        v.std_local:=v.schedule_date+v_std/1440;
        v.sta_local:=v.schedule_date+v_sta/1440;
        IF v.operation_date>v.schedule_date OR v_sta<v_std THEN v.sta_local:=v.sta_local+1; END IF;
        v.etd_atd:=near_time(r.etd_atd,v.std_local,'etd_atd'); v.eta_ata:=near_time(r.eta_ata,v.sta_local,'eta_ata');
        v.out_time:=near_time(r.out_time,v.std_local,'out_time'); v.off_time:=near_time(r.off_time,v.std_local,'off_time');
        v.on_time:=near_time(r.on_time,v.sta_local,'on_time'); v.in_time:=near_time(r.in_time,v.sta_local,'in_time');
        k:=TO_CHAR(v.schedule_date,'YYYYMMDD')||'|'||v.flight_number||'|'||v.suffix||'|'||v.origin_airport||'|'||v.destination_airport;
        IF seen.EXISTS(k) THEN invalid('Duplicate business key in same file'); END IF;
        v_exists:=TRUE;
        BEGIN SELECT * INTO old_f FROM clean_flights WHERE schedule_date=v.schedule_date AND flight_number=v.flight_number
          AND suffix=v.suffix AND origin_airport=v.origin_airport AND destination_airport=v.destination_airport;
        EXCEPTION WHEN NO_DATA_FOUND THEN v_exists:=FALSE; END;
        IF v_exists THEN
          IF old_f.last_received_at>p_received OR (old_f.last_received_at=p_received AND old_f.last_file_id>p_file_id) THEN
            seen(k):=TRUE; p_stale:=p_stale+1; CONTINUE;
          END IF;
          -- A later snapshot may omit actual values; do not erase observed actuals.
          v.out_time:=NVL(v.out_time,old_f.out_time); v.off_time:=NVL(v.off_time,old_f.off_time);
          v.on_time:=NVL(v.on_time,old_f.on_time); v.in_time:=NVL(v.in_time,old_f.in_time);
        END IF;
        IF v.off_time<v.out_time THEN invalid('OFF precedes OUT at origin'); END IF;
        IF v.in_time<v.on_time THEN invalid('IN precedes ON at destination'); END IF;
        v.delay_minutes:=fn_delay_minutes(v.in_time,v.sta_local);
        v.status:=status_for(v.delay_minutes,v.out_time,v.off_time,v.on_time,v_limit);
        MERGE INTO clean_flights d USING (SELECT v.schedule_date schedule_date,v.flight_number flight_number,v.suffix suffix,
          v.origin_airport origin_airport,v.destination_airport destination_airport FROM dual) s
        ON (d.schedule_date=s.schedule_date AND d.flight_number=s.flight_number AND d.suffix=s.suffix AND d.origin_airport=s.origin_airport AND d.destination_airport=s.destination_airport)
        WHEN MATCHED THEN UPDATE SET d.operation_date=v.operation_date,d.aircraft_registration=v.aircraft_registration,
          d.std_local=v.std_local,d.sta_local=v.sta_local,d.service_type=v.service_type,d.etd_atd=v.etd_atd,d.eta_ata=v.eta_ata,
          d.out_time=v.out_time,d.off_time=v.off_time,d.on_time=v.on_time,d.in_time=v.in_time,d.delay_minutes=v.delay_minutes,
          d.status=v.status,d.last_file_id=p_file_id,d.last_received_at=p_received,d.updated_at=SYS_EXTRACT_UTC(SYSTIMESTAMP)
        WHEN NOT MATCHED THEN INSERT(schedule_date,operation_date,aircraft_registration,flight_number,suffix,origin_airport,destination_airport,
          std_local,sta_local,service_type,etd_atd,eta_ata,out_time,off_time,on_time,in_time,delay_minutes,status,last_file_id,last_received_at)
        VALUES(v.schedule_date,v.operation_date,v.aircraft_registration,v.flight_number,v.suffix,v.origin_airport,v.destination_airport,
          v.std_local,v.sta_local,v.service_type,v.etd_atd,v.eta_ata,v.out_time,v.off_time,v.on_time,v.in_time,v.delay_minutes,v.status,p_file_id,p_received);
        seen(k):=TRUE; p_clean:=p_clean+1;
      EXCEPTION WHEN e_bad_row THEN
        l_reason:=SUBSTR(SQLERRM,1,1000);
        INSERT INTO flight_rejects(raw_id,file_id,reason) VALUES(r.raw_id,p_file_id,l_reason);
        p_reject:=p_reject+1;
      END;
    END LOOP;
  END;

  PROCEDURE process_pending IS
    f file_log%ROWTYPE; l_lock NUMBER; l_read NUMBER; l_loaded NUMBER; l_clean NUMBER; l_reject NUMBER; l_stale NUMBER;
    l_error VARCHAR2(4000);
  BEGIN
    LOOP
      -- Serialize processors, including manual test calls. Each file has its own transaction.
      BEGIN SELECT lock_id INTO l_lock FROM pipeline_lock WHERE lock_id=1 FOR UPDATE NOWAIT;
      EXCEPTION WHEN e_busy THEN RETURN; END;
      BEGIN
        SELECT * INTO f FROM file_log WHERE file_id=(SELECT MIN(file_id) KEEP (DENSE_RANK FIRST ORDER BY received_at,file_id) FROM file_log WHERE status='PENDING');
      EXCEPTION WHEN NO_DATA_FOUND THEN ROLLBACK; RETURN; END;
      SAVEPOINT one_file;
      l_read:=0; l_loaded:=0; l_clean:=0; l_reject:=0; l_stale:=0;
      BEGIN
        load_file(f.file_id,f.file_name,l_read,l_loaded);
        clean_file(f.file_id,f.received_at,l_clean,l_reject,l_stale);
        UPDATE file_log SET status='LOADED',processed_at=SYS_EXTRACT_UTC(SYSTIMESTAMP),rows_read=l_read,rows_loaded=l_loaded,
          rows_cleaned=l_clean,rows_rejected=l_reject,rows_stale=l_stale,error_message=NULL WHERE file_id=f.file_id;
        COMMIT;
      EXCEPTION WHEN OTHERS THEN
        l_error:=SUBSTR(SQLERRM||CHR(10)||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000);
        ROLLBACK TO one_file;
        UPDATE file_log SET status='FAILED',processed_at=SYS_EXTRACT_UTC(SYSTIMESTAMP),rows_read=l_read,
          rows_loaded=0,rows_cleaned=0,rows_rejected=0,rows_stale=0,error_message=l_error WHERE file_id=f.file_id;
        COMMIT;
      END;
    END LOOP;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END;

  PROCEDURE set_delay_threshold(p_minutes NUMBER) IS l_lock NUMBER;
  BEGIN
    IF p_minutes IS NULL OR p_minutes<0 OR p_minutes>180 OR p_minutes<>TRUNC(p_minutes) THEN
      raise_application_error(-20006,'Delay threshold must be a whole number between 0 and 180'); END IF;
    SELECT lock_id INTO l_lock FROM pipeline_lock WHERE lock_id=1 FOR UPDATE;
    UPDATE settings SET number_value=p_minutes WHERE setting_name='DELAY_THRESHOLD_MIN';
    UPDATE clean_flights SET status=CASE WHEN delay_minutes>p_minutes THEN 'DELAYED' ELSE 'ON_TIME' END,
       updated_at=SYS_EXTRACT_UTC(SYSTIMESTAMP)
     WHERE in_time IS NOT NULL AND status<>CASE WHEN delay_minutes>p_minutes THEN 'DELAYED' ELSE 'ON_TIME' END;
  END;
END pkg_feed;
/
SHOW ERRORS PACKAGE pkg_feed
SHOW ERRORS PACKAGE BODY pkg_feed
