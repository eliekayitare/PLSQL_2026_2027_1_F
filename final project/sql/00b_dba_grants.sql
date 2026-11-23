-- 00b_dba_grants.sql | Run once as SYSTEM in XEPDB1 (setup, not graded work)
-- Gives the WILDLIFE user the extra rights the project needs.
-- 01_setup_schema.sql created the user and the GBIF_DIR directory; this adds the rest.

-- Check the space quota first (-1 means unlimited)
SELECT tablespace_name, max_bytes FROM dba_ts_quotas WHERE username = 'WILDLIFE';

ALTER USER wildlife QUOTA UNLIMITED ON USERS;   -- room for ~500k rows
GRANT CREATE JOB TO wildlife;                   -- scheduler job for prediction/warnings
GRANT CREATE MATERIALIZED VIEW TO wildlife;     -- optional: faster chart views

-- NOTE: GRANT EXECUTE ON SYS.UTL_HTTP failed with ORA-01031 (SYSTEM cannot grant it).
-- It is not needed: UTL_HTTP is already granted to PUBLIC.

-- Lets WILDLIFE call a local Ollama server on port 11434 (used in Step 8)
BEGIN
  DBMS_NETWORK_ACL_ADMIN.APPEND_HOST_ACE(
    host => 'localhost',
    lower_port => 11434, upper_port => 11434,
    ace => XS$ACE_TYPE(privilege_list => XS$NAME_LIST('connect'),
                       principal_name => 'WILDLIFE',
                       principal_type => XS_ACL.PTYPE_DB));
END;
/
