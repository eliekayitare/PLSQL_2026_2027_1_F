SET DEFINE OFF
-- 50_admin_table.sql : table admin_table (tables an administrator may touch, with their key columns)
-- Names are stored in lower case. Every lookup in the packages compares names without regard to case.
BEGIN
  EXECUTE IMMEDIATE 'CREATE TABLE admin_table ('
    || 'table_name VARCHAR2(30 CHAR) NOT NULL, '
    || 'key_columns VARCHAR2(200 CHAR) NOT NULL, '
    || 'CONSTRAINT pk_admin_table PRIMARY KEY (table_name))';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -955 THEN RAISE; END IF;
END;
/
MERGE INTO admin_table t
USING (SELECT 'sector_alias' AS table_name, 'alias_id' AS key_columns FROM dual
       UNION ALL SELECT 'activity', 'activity_id' FROM dual
       UNION ALL SELECT 'sector_zone', 'sector_id,zone_code' FROM dual
       UNION ALL SELECT 'sector_zoning', 'sector_id' FROM dual
       UNION ALL SELECT 'zone_rule', 'rule_id' FROM dual
       UNION ALL SELECT 'station', 'station_id' FROM dual) s
ON (UPPER(t.table_name) = UPPER(s.table_name))
WHEN MATCHED THEN UPDATE SET t.key_columns = s.key_columns
WHEN NOT MATCHED THEN INSERT (table_name, key_columns) VALUES (s.table_name, s.key_columns);
COMMIT;
SELECT table_name, key_columns FROM admin_table ORDER BY table_name;