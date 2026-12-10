-- =====================================================================
-- 10_ai_user.sql  Land Parcel Tracker - read-only user for "Ask your system"
-- The AI connects as land_ai and can read only the v_ai_* views.
-- No password is stored in this file.
-- =====================================================================

-- ---------------------------------------------------------------------
-- PART A - done once by the DBA, not by land_db (land_db may not create users).
-- In Command Prompt:  sqlplus / as sysdba   then type:
--   ALTER SESSION SET CONTAINER = XEPDB1;
--   CREATE USER land_ai IDENTIFIED BY "<your password>";
--   GRANT CREATE SESSION TO land_ai;
-- The password is never written in this file.
-- ---------------------------------------------------------------------
-- ---------------------------------------------------------------------
-- PART B - run as land_db
-- Gives SELECT on every v_ai_* view, and nothing else.
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  FOR v IN (SELECT view_name FROM user_views
             WHERE view_name LIKE 'V\_AI\_%' ESCAPE '\'
             ORDER BY view_name) LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO land_ai';
    DBMS_OUTPUT.PUT_LINE('Granted SELECT on ' || v.view_name || ' to land_ai');
  END LOOP;
END;
/

SELECT grantee, table_name, privilege
FROM user_tab_privs_made
WHERE grantee = 'LAND_AI'
ORDER BY table_name;
-- expected: 7 rows, all SELECT, all V_AI_*

-- ---------------------------------------------------------------------
-- PART C - proof, run as land_ai (new connection land_ai_connection)
-- ---------------------------------------------------------------------
-- SELECT * FROM session_privs;                                   -- only CREATE SESSION
-- SELECT COUNT(*) FROM land_db.v_ai_parcel_summary;              -- works
-- SELECT COUNT(*) FROM land_db.parcel;                           -- ORA-00942: refused
-- DELETE FROM land_db.v_ai_parcel_summary;                       -- ORA-01031: refused
