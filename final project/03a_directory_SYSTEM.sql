-- =====================================================================
-- TechWorth | Step 2A, part 1 of 2
-- =====================================================================
-- A DIRECTORY is an Oracle name that points to a folder on the database
-- computer. The external table will read the CSV file through it.
CREATE OR REPLACE DIRECTORY techworth_dir AS 'D:\tina\sem6\plsql\Assignments\PLSQL_2026_2027_1_F\final project';

-- Let the techworth user read from that folder.
GRANT READ ON DIRECTORY techworth_dir TO techworth;
