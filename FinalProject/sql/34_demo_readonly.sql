-- demo: the chatbot user can only read the six views
-- run it connected as ai_reader (password AiReader2026), for example in sqlplus: sqlplus ai_reader/AiReader2026@localhost:1521/XEPDB1

-- who am i
select user from dual;

-- allowed: reading a view
select country, coverage_pct from vaxgap.v_coverage_history where vaccine = 'DTP3' and country = 'Rwanda' and year = 2025;

-- refused: reading a real table (ORA-00942, the table does not exist for this user)
select count(*) from vaxgap.children;

-- refused: changing data (ORA-00942 or ORA-01031, no privilege)
delete from vaxgap.children;
update vaxgap.thresholds set value = 1;
