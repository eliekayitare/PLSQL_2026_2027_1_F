-- Preserve the original physical line for structural validation in PL/SQL.
ALTER TABLE raw_flights ADD (source_line VARCHAR2(4000));

-- Read the 16 text fields and the original line from the same record.
CREATE TABLE ext_flights (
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
  operation_date VARCHAR2(4000),
  source_line VARCHAR2(4000)
) ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY flight_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    BADFILE flight_dir:'flight_loader_%p.bad'
    LOGFILE flight_dir:'flight_loader_%p.log'
    FIELDS TERMINATED BY ',' NOTRIM
    MISSING FIELD VALUES ARE NULL
    (
      schedule_date CHAR(4000),
      aircraft_registration CHAR(4000),
      flight_number CHAR(4000),
      suffix CHAR(4000),
      origin_airport CHAR(4000),
      destination_airport CHAR(4000),
      std_local CHAR(4000),
      sta_local CHAR(4000),
      service_type CHAR(4000),
      etd_atd CHAR(4000),
      eta_ata CHAR(4000),
      out_time CHAR(4000),
      off_time CHAR(4000),
      on_time CHAR(4000),
      in_time CHAR(4000),
      operation_date CHAR(4000),
      source_line POSITION(1) CHAR(4000) TERMINATED BY X'00'
    )
  ) LOCATION ('placeholder.csv')
) REJECT LIMIT 0;
