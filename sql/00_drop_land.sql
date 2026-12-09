-- 00_drop_land.sql | removes ONLY the 18 project tables of the Land project (not your other assignments)
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
BEGIN
  FOR t IN (SELECT column_value AS name FROM TABLE(sys.odcivarchar2list(
    'UNIT',
    'ROLE',
    'ROLE_PERMISSION',
    'APP_USER',
    'LOCATION',
    'LAND_USE',
    'ACQUISITION_TYPE',
    'DISPUTE_TYPE',
    'HOUSEHOLD',
    'PARCEL',
    'DISPUTE',
    'LOAD_RUN',
    'LOAD_REJECT',
    'AUDIT_LOG',
    'REGISTRATION',
    'TRANSFER',
    'ALERT',
    'PARCEL_RISK'
  ))) LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP TABLE ' || t.name || ' CASCADE CONSTRAINTS PURGE';
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;  -- ignore: table does not exist
    END;
  END LOOP;
END;
/

SELECT COUNT(*) AS project_tables_left FROM user_tables
WHERE table_name IN ('UNIT','ROLE','ROLE_PERMISSION','APP_USER','LOCATION','LAND_USE','ACQUISITION_TYPE','DISPUTE_TYPE','HOUSEHOLD','PARCEL','DISPUTE','LOAD_RUN','LOAD_REJECT','AUDIT_LOG','REGISTRATION','TRANSFER','ALERT','PARCEL_RISK');
-- expected: 0
