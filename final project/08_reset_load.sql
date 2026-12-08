-- =====================================================================
-- Reset the load 
-- =====================================================================
DECLARE
    v_admin NUMBER;
BEGIN
    -- the data tables are protected: log in as admin first
    SELECT user_id INTO v_admin FROM app_users WHERE username = 'admin_user';
    pkg_access.check_access(v_admin, 'RUN_LOAD');

    -- switch off the sample-size trigger so the delete does not create alerts
    EXECUTE IMMEDIATE 'ALTER TRIGGER trg_resp_sample_size DISABLE';

    DELETE FROM respondent;          -- also deletes respondent_skill (ON DELETE CASCADE)
    DELETE FROM rejected_records;
    DELETE FROM load_runs;
    DELETE FROM alerts;
    UPDATE country  SET respondent_count = 0, rank_status = 'NOT_ENOUGH_DATA';
    UPDATE job_role SET respondent_count = 0, rank_status = 'NOT_ENOUGH_DATA';

    EXECUTE IMMEDIATE 'ALTER TRIGGER trg_resp_sample_size ENABLE';
    COMMIT;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        BEGIN EXECUTE IMMEDIATE 'ALTER TRIGGER trg_resp_sample_size ENABLE'; EXCEPTION WHEN OTHERS THEN NULL; END;
        RAISE;
END;
/

