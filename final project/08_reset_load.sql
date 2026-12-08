-- =====================================================================
-- Reset the load keeps tables, users, roles and history.
-- =====================================================================
DELETE FROM respondent;          -- also deletes respondent_skill (ON DELETE CASCADE)
DELETE FROM rejected_records;
DELETE FROM load_runs;
COMMIT;
