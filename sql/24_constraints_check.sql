-- =====================================================================
--  24_constraints_check.sql   (run as FOOTREF)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  Demo step "prove the tables and constraints exist".
--  Staging tables (STG_*) are left out: they are raw text copies of
--  the CSV files, with no keys on purpose.
-- =====================================================================


-- 1. One line per table: how many PK, FK and CHECK constraints
--    (CHECK counts only our own ck_ rules, not Oracle's NOT NULL checks)
SELECT table_name,
       COUNT(CASE WHEN constraint_type = 'P' THEN 1 END)                         AS pk,
       COUNT(CASE WHEN constraint_type = 'R' THEN 1 END)                         AS fk,
       COUNT(CASE WHEN constraint_type = 'C' AND constraint_name LIKE 'CK\_%' ESCAPE '\'
                  THEN 1 END)                                                    AS chk,
       COUNT(CASE WHEN constraint_type = 'U' THEN 1 END)                         AS uq
FROM   user_constraints
WHERE  table_name NOT LIKE 'STG\_%' ESCAPE '\'
AND    table_name NOT LIKE 'BIN$%'
GROUP  BY table_name
ORDER  BY table_name;


-- 2. The constraint names themselves, per table (pk_ / fk_ / ck_ / uq_)
SELECT table_name,
       LISTAGG(CASE WHEN constraint_type = 'P' THEN constraint_name END, ', ')
           WITHIN GROUP (ORDER BY constraint_name)                               AS primary_key,
       LISTAGG(CASE WHEN constraint_type = 'R' THEN constraint_name END, ', ')
           WITHIN GROUP (ORDER BY constraint_name)                               AS foreign_keys,
       LISTAGG(CASE WHEN constraint_type = 'C' AND constraint_name LIKE 'CK\_%' ESCAPE '\'
                    THEN constraint_name END, ', ')
           WITHIN GROUP (ORDER BY constraint_name)                               AS checks
FROM   user_constraints
WHERE  table_name NOT LIKE 'STG\_%' ESCAPE '\'
AND    table_name NOT LIKE 'BIN$%'
GROUP  BY table_name
ORDER  BY table_name;


-- 3. One foreign key explained: which column points to which table
SELECT c.constraint_name, c.table_name, cc.column_name,
       p.table_name AS points_to_table
FROM   user_constraints  c
JOIN   user_cons_columns cc ON cc.constraint_name = c.constraint_name
JOIN   user_constraints  p  ON p.constraint_name  = c.r_constraint_name
WHERE  c.constraint_type = 'R'
AND    c.table_name = 'REFEREE_CARD_LOG'
ORDER  BY c.constraint_name;
