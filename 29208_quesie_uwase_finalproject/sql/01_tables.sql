-- Run as the dedicated FLIGHT_OWNER schema (Oracle 19c+).
CREATE TABLE settings (
 setting_name VARCHAR2(40) CONSTRAINT pk_settings PRIMARY KEY,
 number_value NUMBER NOT NULL,
 CONSTRAINT ck_settings_delay CHECK (number_value BETWEEN 0 AND 180 AND number_value=TRUNC(number_value))
);
INSERT INTO settings VALUES ('DELAY_THRESHOLD_MIN',15);
CREATE TABLE service_types (
 service_code CHAR(1) CONSTRAINT pk_service_types PRIMARY KEY,
 service_label VARCHAR2(80) NOT NULL, assumption VARCHAR2(300) NOT NULL
);
INSERT INTO service_types VALUES ('J','Passenger scheduled','Provisional interpretation; confirm with AIMS');
INSERT INTO service_types VALUES ('F','Cargo scheduled','Provisional interpretation; confirm with AIMS');
INSERT INTO service_types VALUES ('A','Cargo charter','Provisional interpretation; confirm with AIMS');
INSERT INTO service_types VALUES ('C','Passenger charter','Provisional interpretation; confirm with AIMS');
INSERT INTO service_types VALUES ('P','Positioning / non-revenue','Provisional interpretation; confirm with AIMS');
CREATE TABLE file_log (
 file_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_file_log PRIMARY KEY,
 file_name VARCHAR2(255) NOT NULL CONSTRAINT uq_file_name UNIQUE,
 message_id VARCHAR2(512) NOT NULL CONSTRAINT uq_message_id UNIQUE,
 received_at TIMESTAMP NOT NULL, registered_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
 processed_at TIMESTAMP, status VARCHAR2(10) DEFAULT 'PENDING' NOT NULL,
 rows_read NUMBER DEFAULT 0 NOT NULL, rows_loaded NUMBER DEFAULT 0 NOT NULL,
 rows_cleaned NUMBER DEFAULT 0 NOT NULL, rows_rejected NUMBER DEFAULT 0 NOT NULL,
 rows_stale NUMBER DEFAULT 0 NOT NULL, error_message VARCHAR2(4000),
 CONSTRAINT ck_file_status CHECK (status IN ('PENDING','LOADED','FAILED')),
 CONSTRAINT ck_file_counts CHECK (rows_read>=0 AND rows_loaded>=0 AND rows_cleaned>=0 AND rows_rejected>=0 AND rows_stale>=0)
);
CREATE INDEX ix_file_pending ON file_log(status,received_at,file_id);
CREATE TABLE raw_flights (
 raw_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_raw_flights PRIMARY KEY,
 file_id NUMBER NOT NULL CONSTRAINT fk_raw_file REFERENCES file_log(file_id),
 loaded_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
 schedule_date VARCHAR2(4000),
  aircraft_registration VARCHAR2(4000),
  flight_number VARCHAR2(4000),
  suffix VARCHAR2(4000),
  origin_airport VARCHAR2(4000),
  destination_airport VARCHAR2(4000),
  std_local VARCHAR2(4000),
  sta_local VARCHAR2(4000),
  service_type VARCHAR2(4000),
  etd_atd VARCHAR2(4000),
  eta_ata VARCHAR2(4000),
  out_time VARCHAR2(4000),
  off_time VARCHAR2(4000),
  on_time VARCHAR2(4000),
  in_time VARCHAR2(4000),
  operation_date VARCHAR2(4000)
);
CREATE INDEX ix_raw_file ON raw_flights(file_id,raw_id);
CREATE TABLE clean_flights (
 flight_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_clean_flights PRIMARY KEY,
 schedule_date DATE NOT NULL, operation_date DATE NOT NULL,
 aircraft_registration VARCHAR2(20) NOT NULL, flight_number NUMBER(8) NOT NULL,
 suffix VARCHAR2(10) DEFAULT '~' NOT NULL, origin_airport CHAR(3) NOT NULL, destination_airport CHAR(3) NOT NULL,
 std_local DATE NOT NULL, sta_local DATE NOT NULL,
 service_type CHAR(1) NOT NULL CONSTRAINT fk_clean_service REFERENCES service_types(service_code),
 etd_atd DATE, eta_ata DATE, out_time DATE, off_time DATE, on_time DATE, in_time DATE,
 delay_minutes NUMBER(10,2), status VARCHAR2(20) NOT NULL,
 last_file_id NUMBER NOT NULL CONSTRAINT fk_clean_file REFERENCES file_log(file_id),
 last_received_at TIMESTAMP NOT NULL,
 updated_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
 CONSTRAINT uq_flight_business UNIQUE(operation_date,flight_number,suffix,origin_airport,destination_airport),
 CONSTRAINT ck_flight_number CHECK (flight_number>0),
 CONSTRAINT ck_flight_route CHECK (origin_airport<>destination_airport),
 CONSTRAINT ck_clean_status CHECK (status IN ('ON_TIME','DELAYED','NOT_YET_OPERATED','IN_PROGRESS')),
 CONSTRAINT ck_clean_delay CHECK ((in_time IS NULL AND delay_minutes IS NULL) OR (in_time IS NOT NULL AND delay_minutes IS NOT NULL))
);
CREATE INDEX ix_clean_aircraft ON clean_flights(aircraft_registration,operation_date);
CREATE TABLE flight_rejects (
 reject_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_flight_rejects PRIMARY KEY,
 raw_id NUMBER NOT NULL CONSTRAINT fk_reject_raw REFERENCES raw_flights(raw_id),
 file_id NUMBER NOT NULL CONSTRAINT fk_reject_file REFERENCES file_log(file_id),
 reason VARCHAR2(1000) NOT NULL, rejected_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
 CONSTRAINT uq_reject_raw UNIQUE(raw_id)
);
CREATE TABLE delay_alerts (
 alert_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_delay_alerts PRIMARY KEY,
 flight_id NUMBER NOT NULL CONSTRAINT fk_delay_flight REFERENCES clean_flights(flight_id),
 file_id NUMBER NOT NULL CONSTRAINT fk_delay_file REFERENCES file_log(file_id),
 delay_minutes NUMBER NOT NULL, created_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL
);
CREATE TABLE audit_log (
 audit_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_audit_log PRIMARY KEY,
 flight_id NUMBER NOT NULL CONSTRAINT fk_audit_flight REFERENCES clean_flights(flight_id),
 file_id NUMBER NOT NULL CONSTRAINT fk_audit_file REFERENCES file_log(file_id),
 field_name VARCHAR2(40) NOT NULL, old_value VARCHAR2(100), new_value VARCHAR2(100),
 changed_by VARCHAR2(128) NOT NULL, changed_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL
);
CREATE TABLE pipeline_alerts (
 alert_id NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_pipeline_alerts PRIMARY KEY,
 file_id NUMBER NOT NULL CONSTRAINT fk_pipeline_file REFERENCES file_log(file_id),
 message VARCHAR2(4000) NOT NULL, created_at TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL
);
CREATE TABLE pipeline_lock (lock_id NUMBER CONSTRAINT pk_pipeline_lock PRIMARY KEY, CONSTRAINT ck_pipeline_lock CHECK(lock_id=1));
INSERT INTO pipeline_lock VALUES(1);
COMMIT;
