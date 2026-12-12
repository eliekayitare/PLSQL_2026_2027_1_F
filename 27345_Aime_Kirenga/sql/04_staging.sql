CREATE TABLE stg_air_readings (
  location_id   VARCHAR2(30),
  reading_time  VARCHAR2(30),
  pm10          VARCHAR2(30),
  pm2_5         VARCHAR2(30),
  co            VARCHAR2(30),
  no2           VARCHAR2(30),
  so2           VARCHAR2(30),
  o3            VARCHAR2(30),
  dust          VARCHAR2(30),
  uv_index      VARCHAR2(30),
  us_aqi        VARCHAR2(30)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY airq_data
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY 0x'0A'
    SKIP 33
    LOGFILE airq_data:'stg_air.log'
    BADFILE airq_data:'stg_air.bad'
    FIELDS TERMINATED BY ','
    MISSING FIELD VALUES ARE NULL
    ( location_id, reading_time, pm10, pm2_5, co, no2, so2, o3, dust, uv_index, us_aqi )
  )
  LOCATION ('air_quality.csv')
)
REJECT LIMIT UNLIMITED;


CREATE TABLE stg_locations (
  location_id    VARCHAR2(30),
  latitude       VARCHAR2(30),
  longitude      VARCHAR2(30),
  elevation      VARCHAR2(30),
  utc_offset     VARCHAR2(30),
  timezone_name  VARCHAR2(30),
  tz_abbr        VARCHAR2(30)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY airq_data
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY 0x'0A'
    LOAD WHEN (timezone_name = 'Africa/Kigali')
    NODISCARDFILE
    LOGFILE airq_data:'stg_loc.log'
    BADFILE airq_data:'stg_loc.bad'
    FIELDS TERMINATED BY ','
    MISSING FIELD VALUES ARE NULL
    ( location_id, latitude, longitude, elevation, utc_offset, timezone_name, tz_abbr )
  )
  LOCATION ('air_quality.csv')
)
REJECT LIMIT UNLIMITED;




SELECT COUNT(*) FROM stg_locations;


SELECT * FROM stg_air_readings FETCH FIRST 5 ROWS ONLY;