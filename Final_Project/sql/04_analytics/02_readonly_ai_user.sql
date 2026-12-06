-- ============================================================================
-- Step 12 Requirement: Read-Only AI / Reporting User (SELECT on Views ONLY)
-- Run as SYS / SYSTEM / PDB Admin (or skip if schema lacks CREATE USER privilege)
-- ============================================================================
ALTER SESSION SET "_ORACLE_SCRIPT" = TRUE;

BEGIN
    EXECUTE IMMEDIATE 'DROP USER fitclub_ai_reader CASCADE';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

CREATE USER fitclub_ai_reader IDENTIFIED BY "AiReadOnly2026!"
DEFAULT TABLESPACE users
QUOTA 0M ON users;

GRANT CREATE SESSION TO fitclub_ai_reader;

-- Grant strictly read-only SELECT access to the 4 analytical/AI views ONLY
GRANT SELECT ON vw_branch_class_performance   TO fitclub_ai_reader;
GRANT SELECT ON vw_member_retention_segments  TO fitclub_ai_reader;
GRANT SELECT ON vw_ai_no_show_features        TO fitclub_ai_reader;
GRANT SELECT ON vw_ai_daily_executive_brief   TO fitclub_ai_reader;
