
-- Empty the staging tables first, so the script can be re-run
TRUNCATE TABLE stg_members;
TRUNCATE TABLE stg_livestock;
TRUNCATE TABLE stg_milk;
TRUNCATE TABLE stg_sas;

LOAD stg_members "C:\Users\MARARA Ishimwe\Documents\Assignment1\PLSQL_2026_2027_1_F\Agritrack_Rwanda\data\csv\ahs2024_members.csv"
LOAD stg_livestock "C:\Users\MARARA Ishimwe\Documents\Assignment1\PLSQL_2026_2027_1_F\Agritrack_Rwanda\data\csv\ahs2024_livestock.csv"
LOAD stg_milk "C:\Users\MARARA Ishimwe\Documents\Assignment1\PLSQL_2026_2027_1_F\Agritrack_Rwanda\data\csv\ahs2024_milk.csv"
LOAD stg_sas "C:\Users\MARARA Ishimwe\Documents\Assignment1\PLSQL_2026_2027_1_F\Agritrack_Rwanda\data\csv\sas2024_production.csv"

COMMIT;

-- Check - expected: STG_MEMBERS 16292, STG_LIVESTOCK 9947, STG_MILK 12209, STG_SAS 39330
SELECT 'STG_MEMBERS' AS table_name, COUNT(*) AS row_count FROM stg_members   UNION ALL
SELECT 'STG_LIVESTOCK', COUNT(*) FROM stg_livestock UNION ALL
SELECT 'STG_MILK',      COUNT(*) FROM stg_milk      UNION ALL
SELECT 'STG_SAS',       COUNT(*) FROM stg_sas;