-- ============================================================================
-- Step 4: Verify All 12 Tables and Explicit Constraint Counts (pk_, fk_, ck_)
-- ============================================================================
SELECT table_name,
       SUM(CASE WHEN constraint_type = 'P' THEN 1 ELSE 0 END) AS pk_count,
       SUM(CASE WHEN constraint_type = 'R' THEN 1 ELSE 0 END) AS fk_count,
       SUM(CASE WHEN constraint_type = 'C' AND constraint_name LIKE 'CK_%' THEN 1 ELSE 0 END) AS ck_count
FROM user_constraints
WHERE table_name IN (
    'CLUB_BRANCHES','MEMBERSHIP_PLANS','SYSTEM_USERS','MEMBERS','TRAINERS',
    'CLASS_TYPES','CLASS_SCHEDULES','CLASS_BOOKINGS','EQUIPMENT_ALERTS',
    'LOAD_RUNS','LOAD_REJECTS','AUDIT_LOGS'
)
GROUP BY table_name
ORDER BY table_name;
