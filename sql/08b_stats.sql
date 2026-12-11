-- 08b_stats.sql : refresh optimizer statistics after the data load
-- Without statistics Oracle plans joins on the large tables (scores, enrollments) badly,
-- which made the AI queries run past the 20 second limit.
-- Run once after the load scripts (03b to 03d) and again after any large load.

begin
    dbms_stats.gather_schema_stats(ownname => user, cascade => true);
end;
/

-- Check: every table should now show a row count and a recent date
select table_name, num_rows, last_analyzed
from user_tables
where table_name in ('STUDENTS', 'ENROLLMENTS', 'SCORES', 'ASSESSMENTS', 'COURSE_PRESENTATIONS', 'RISK_FLAGS')
order by table_name;
