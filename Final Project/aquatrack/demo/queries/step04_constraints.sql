SET SERVEROUTPUT ON
SET LINESIZE 140
SET PAGESIZE 50
COLUMN table_name FORMAT A24
COLUMN constraint_name FORMAT A34
COLUMN constraint_type FORMAT A6

SELECT table_name,
       SUM(CASE WHEN constraint_type = 'P' THEN 1 ELSE 0 END) AS pk_cnt,
       SUM(CASE WHEN constraint_type = 'R' THEN 1 ELSE 0 END) AS fk_cnt,
       SUM(CASE WHEN constraint_type = 'U' THEN 1 ELSE 0 END) AS uq_cnt,
       SUM(CASE WHEN constraint_type = 'C' AND constraint_name LIKE 'CK_%' THEN 1 ELSE 0 END) AS ck_cnt
  FROM user_constraints
 WHERE table_name NOT LIKE 'BIN$%'
   AND table_name <> 'STG_WPDX_RAW'
 GROUP BY table_name
 ORDER BY table_name;

SELECT table_name, constraint_name, constraint_type
  FROM user_constraints
 WHERE constraint_type IN ('P', 'R')
   AND table_name IN ('WATER_POINT', 'MAINTENANCE_REQUEST', 'CLOSURE', 'ASSIGNMENT', 'ALERT', 'PREDICTION')
 ORDER BY table_name, constraint_type, constraint_name;
